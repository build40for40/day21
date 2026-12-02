import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import '../call/mission_session.dart';
import 'audio_io.dart';
import 'sentences.dart';
import 'sounds.dart';
import 'speakable.dart';
import 'speech_to_text.dart';
import 'text_to_speech.dart';

typedef StartTimer = Timer Function(Duration, void Function());

/// How long the handler waits through silence before checking they're still
/// there: twenty seconds, then forty five, then every ninety. On a live
/// call the handler never just hangs up.
const defaultQuietGaps = [
  Duration(seconds: 20),
  Duration(seconds: 45),
  Duration(seconds: 90),
];

/// How the loop handles them talking while the handler is talking.
enum DuplexMode {
  /// What the mic hears while the handler speaks is mostly the handler, so
  /// only stop words ("hold on", "wait") count until the handler finishes.
  half,

  /// Any speech cuts the handler off. Needs echo cancellation that really
  /// works, or the handler keeps interrupting itself.
  full,
}

enum VoiceStatus {
  off,

  /// Loading engines and opening the mic.
  starting,

  /// Waiting for them.
  listening,

  /// They're talking.
  hearing,

  /// Their words are with the handler, who hasn't started speaking.
  thinking,
  speaking,

  /// The loop couldn't start. [VoiceState.error] says why.
  failed,
}

class VoiceState {
  const VoiceState({
    this.status = VoiceStatus.off,
    this.partial = '',
    this.heard,
    this.error,
  });

  final VoiceStatus status;

  /// What they're saying right now, from engines that report it.
  final String partial;

  /// The last thing they said that went to the handler.
  final String? heard;
  final Object? error;
}

class VoiceException implements Exception {
  const VoiceException(this.message);

  final String message;

  @override
  String toString() => 'VoiceException: $message';
}

class VoiceLoopSettings {
  const VoiceLoopSettings({
    this.duplex = DuplexMode.half,
    this.echoCancel = true,
    this.echoTail = const Duration(milliseconds: 400),
    this.quietGaps = defaultQuietGaps,
  });

  final DuplexMode duplex;

  /// Captures through the platform's voice-processing path.
  final bool echoCancel;

  /// How long after the handler stops that the mic may still hear it.
  final Duration echoTail;

  /// See [defaultQuietGaps].
  final List<Duration> quietGaps;
}

/// The spoken call, adapted from Sous's voice loop. Unlike Sous there's no
/// wake word: it's a phone call, so everything they say goes to the handler,
/// the handler's reply is spoken sentence by sentence while it streams, stop
/// words cut the handler off, and silence makes the handler check in. Works
/// with any [AudioIO], [SpeechToText] and [TextToSpeech]. Without a
/// [SpeechToText] it only speaks: the mic stays closed and they type.
class VoiceLoop {
  VoiceLoop({
    required this._audio,
    this._speechToText,
    required this._textToSpeech,
    required this._session,
    this.settings = const VoiceLoopSettings(),
    this._sounds,
    DateTime Function()? clock,
    StartTimer? startTimer,
  }) : _clock = clock ?? DateTime.now,
       _startTimer = startTimer ?? Timer.new;

  final AudioIO _audio;
  final SoundBank? _sounds;
  final SpeechToText? _speechToText;
  final TextToSpeech _textToSpeech;
  final MissionSession _session;
  final DateTime Function() _clock;
  final StartTimer _startTimer;
  final VoiceLoopSettings settings;

  final _states = StreamController<VoiceState>.broadcast();
  var _state = const VoiceState();

  StreamSubscription<Float32List>? _mic;
  StreamSubscription<SpeechEvent>? _speech;
  StreamSubscription<CallState>? _replies;
  var _running = false;

  final _splitter = SentenceSplitter();
  var _consumed = 0;
  var _muted = false;

  final _queue = Queue<Future<AudioChunk?>>();
  Future<Object?> _synthesis = Future.value();
  var _speakGeneration = 0;
  var _pumping = false;
  var _playing = false;
  DateTime? _playedUntil;
  Completer<void>? _drained;

  var _hearing = false;
  var _overlapsHandler = false;
  String? _pending;

  var _quiet = 0;
  Timer? _quietTimer;

  VoiceState get state => _state;

  /// Every change to [state], starting after the current one.
  Stream<VoiceState> get states => _states.stream;

  bool get running => _running;

  /// Whether the mic is open on this call, rather than speaking only.
  bool get listens => _speechToText != null;

  /// Opens the mic and starts listening, when it has ears. Speaks whatever
  /// the handler has already said of the current reply.
  Future<void> start() async {
    if (_running || _state.status == VoiceStatus.starting) return;
    _emit(const VoiceState(status: VoiceStatus.starting));
    try {
      final ears = _speechToText;
      if (ears != null && !await _audio.requestPermission()) {
        throw const VoiceException('Microphone permission was refused');
      }
      await ears?.init();
      await _textToSpeech.init();
      final mic = ears == null
          ? null
          : await _audio.startCapture(
              sampleRate: ears.sampleRate,
              echoCancel: settings.echoCancel,
            );
      _running = true;
      _consumed = 0;
      _muted = false;
      _splitter.clear();
      _speech = ears?.events.listen(_onSpeech);
      _replies = _session.states.listen(_onSession);
      _mic = mic?.listen(_onAudio);
      _onSession(_session.state);
    } on Object catch (e) {
      _running = false;
      await _teardown();
      _emit(VoiceState(status: VoiceStatus.failed, error: e));
    }
  }

  /// Closes the mic and goes quiet. The session carries on.
  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    _quietTimer?.cancel();
    _quietTimer = null;
    await _stopSpeaking();
    await _teardown();
    _emit(const VoiceState());
  }

  /// Completes once everything the handler has been given to say has been
  /// played, or straight away if nothing is waiting.
  Future<void> finishSpeaking() {
    if (!_running || !(_handlerSpeaking || _pumping)) return Future.value();
    return (_drained ??= Completer<void>()).future;
  }

  void _settleDrained() {
    final drained = _drained;
    _drained = null;
    if (drained != null && !drained.isCompleted) drained.complete();
  }

  /// Stops the handler mid sentence. The rest of this reply isn't spoken.
  Future<void> silence() async {
    _muted = true;
    _splitter.clear();
    await _stopSpeaking();
    _update();
  }

  Future<void> dispose() async {
    await stop();
    await _states.close();
  }

  Future<void> _teardown() async {
    await _mic?.cancel();
    await _speech?.cancel();
    await _replies?.cancel();
    _mic = _speech = _replies = null;
    _hearing = false;
    _pending = null;
    final ears = _speechToText;
    if (ears == null) return;
    await _audio.stopCapture();
    ears.reset();
  }

  void _onAudio(Float32List samples) => _speechToText?.accept(samples);

  bool get _handlerAudible {
    if (_playing) return true;
    final until = _playedUntil;
    return until != null && _clock().isBefore(until.add(settings.echoTail));
  }

  bool get _handlerSpeaking => _playing || _queue.isNotEmpty;

  void _onSpeech(SpeechEvent event) {
    if (!_running) return;
    switch (event) {
      case SpeechStarted():
        _hearing = true;
        _quietTimer?.cancel();
        _quietTimer = null;
        _overlapsHandler = _handlerAudible;
        if (settings.duplex == DuplexMode.full && _handlerSpeaking) {
          unawaited(silence());
        }
      case PartialTranscript(:final text):
        _emit(_copy(partial: text));
      case FinalTranscript(:final text):
        final overlaps = _overlapsHandler;
        _hearing = false;
        _overlapsHandler = false;
        _emit(_copy(partial: ''));
        _onUtterance(text.trim(), overlapsHandler: overlaps);
    }
    _update();
  }

  /// Stop words cut the handler off. In half duplex, anything else said
  /// over the handler is taken to be the handler's own voice and dropped.
  /// Everything else goes to the handler once it has finished its reply.
  void _onUtterance(String text, {required bool overlapsHandler}) {
    if (text.isEmpty) {
      _scheduleQuietCheck();
      return;
    }
    if ((_handlerSpeaking || _session.state.busy) && isStopCommand(text)) {
      unawaited(silence());
      _session.interrupt();
      return;
    }
    if (overlapsHandler && settings.duplex == DuplexMode.half) return;
    _quiet = 0;
    if (_handlerSpeaking) unawaited(silence());
    _pending = _pending == null ? text : '$_pending $text';
    _sendPending();
  }

  void _sendPending() {
    final text = _pending;
    if (text == null || !_session.state.canSpeak) return;
    _pending = null;
    _emit(_copy(heard: text));
    unawaited(_session.send(text).catchError((Object e) => _report(e)));
  }

  /// After a quiet spell, has the handler check they're still there.
  void _scheduleQuietCheck() {
    if (!_running ||
        !listens ||
        _quietTimer != null ||
        _hearing ||
        _handlerSpeaking ||
        _session.state.phase != CallPhase.waiting) {
      return;
    }
    final gaps = settings.quietGaps;
    _quietTimer = _startTimer(gaps[math.min(_quiet, gaps.length - 1)], () {
      _quietTimer = null;
      if (!_running || _session.state.phase != CallPhase.waiting) return;
      if (_hearing || _handlerSpeaking) {
        _scheduleQuietCheck();
        return;
      }
      _quiet++;
      unawaited(_session.checkIn().catchError((Object e) => _report(e)));
    });
  }

  void _onSession(CallState s) {
    if (!_running) return;
    final reply = s.reply;
    if (s.phase == CallPhase.thinking && reply.isEmpty) {
      _consumed = 0;
      _muted = false;
      _splitter.clear();
      _quietTimer?.cancel();
      _quietTimer = null;
    }
    if (reply.length < _consumed) _consumed = reply.length;
    if (!_muted && reply.length > _consumed) {
      _splitter.add(reply.substring(_consumed)).forEach(_speak);
    }
    _consumed = reply.length;
    if (!_muted && !s.busy) {
      final rest = _splitter.flush();
      if (rest != null) _speak(rest);
    }
    if (s.canSpeak) _sendPending();
    if (!_handlerSpeaking) _scheduleQuietCheck();
    _update();
  }

  /// Plays [line] before the handler's first words, such as the ritual that
  /// secures the line. Its cues play as sounds.
  void announce(String line) {
    if (_running) _speak(line);
  }

  void _speak(String sentence) {
    final parts = splitCues(sentence);
    if (parts.isEmpty) return;
    final generation = _speakGeneration;
    for (final part in parts) {
      final audio = _synthesis.then((_) async {
        if (generation != _speakGeneration) return null;
        try {
          switch (part) {
            case Words(:final text):
              final words = speakable(text);
              return words.isEmpty
                  ? null
                  : await _textToSpeech.synthesize(words);
            case Sound(:final id):
              return await _sounds?.load(id);
          }
        } on Object catch (e) {
          _report(e);
          return null;
        }
      });
      _synthesis = audio;
      _queue.add(audio);
    }
    if (!_pumping) unawaited(_pump());
    _update();
  }

  Future<void> _pump() async {
    _pumping = true;
    final generation = _speakGeneration;
    while (_queue.isNotEmpty && generation == _speakGeneration) {
      final chunk = await _queue.first;
      if (generation != _speakGeneration) return;
      _queue.removeFirst();
      if (chunk == null || chunk.samples.isEmpty) continue;
      _playing = true;
      if (_hearing) _overlapsHandler = true;
      _update();
      try {
        await _audio.play(chunk);
      } on Object catch (e) {
        _report(e);
      }
      if (generation != _speakGeneration) return;
      _playing = false;
      _playedUntil = _clock();
    }
    _pumping = false;
    if (_queue.isEmpty) _settleDrained();
    if (_running && _queue.isEmpty) _scheduleQuietCheck();
    _update();
  }

  Future<void> _stopSpeaking() async {
    _speakGeneration++;
    _queue.clear();
    _pumping = false;
    final wasPlaying = _playing;
    _playing = false;
    if (wasPlaying) _playedUntil = _clock();
    _settleDrained();
    await _audio.stopPlayback();
  }

  void _update() {
    if (!_running) return;
    final status = _hearing && !(_overlapsHandler && _handlerSpeaking)
        ? VoiceStatus.hearing
        : _handlerSpeaking
        ? VoiceStatus.speaking
        : _session.state.busy || _pending != null
        ? VoiceStatus.thinking
        : VoiceStatus.listening;
    if (status != _state.status) _emit(_copy(status: status));
  }

  void _report(Object error) => _emit(_copy(error: error));

  VoiceState _copy({
    VoiceStatus? status,
    String? partial,
    String? heard,
    Object? error,
  }) => VoiceState(
    status: status ?? _state.status,
    partial: partial ?? _state.partial,
    heard: heard ?? _state.heard,
    error: error ?? _state.error,
  );

  void _emit(VoiceState state) {
    _state = state;
    if (!_states.isClosed) _states.add(state);
  }
}

/// Whether [text] is them asking the handler to stop talking.
bool isStopCommand(String text) {
  final words = text
      .toLowerCase()
      .replaceAll(RegExp(r"[^a-z' ]"), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && !_fillers.contains(w))
      .join(' ');
  return _stopPhrases.contains(words);
}

const _fillers = {'please', 'ok', 'okay', 'oh', 'um', 'uh', 'hey'};

const _stopPhrases = {
  'hold',
  'hold it',
  'stop',
  'stop stop',
  'stop it',
  'stop talking',
  'wait',
  'wait wait',
  'hang on',
  'hold on',
  'pause',
  'shh',
  'shush',
  'quiet',
  'be quiet',
  'enough',
};
