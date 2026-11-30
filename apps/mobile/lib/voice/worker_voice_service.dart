import 'dart:async';

import '../api/api_client.dart';
import '../call/mission_session.dart';
import '../handlers/handlers.dart';
import '../mission/mission.dart';
import 'voice.dart';
import 'voice_loop.dart';
import 'voice_service.dart';

const doneWords = "It's done. Mission complete!";

/// The original call: speech is recognised on the phone, each turn goes to
/// the Worker for Claude's reply, and the reply is spoken a sentence at a
/// time. Without [voice], or before its models are downloaded, it's text.
class WorkerVoiceService implements VoiceService {
  WorkerVoiceService({
    required ApiClient api,
    required Mission mission,
    required String rung,
    this.voice,
    DateTime Function()? clock,
  }) : _mission = mission,
       _session = MissionSession(
         api: api,
         mission: mission,
         rung: rung,
         clock: clock,
       );

  final Voice? voice;
  final Mission _mission;
  final MissionSession _session;

  final _states = StreamController<VoiceSnapshot>.broadcast();
  final _events = StreamController<VoiceEvent>.broadcast();
  var _state = const VoiceSnapshot();
  StreamSubscription<CallState>? _calls;
  StreamSubscription<VoiceState>? _voiceStates;
  VoiceLoop? _loop;
  var _muted = false;
  var _ended = false;
  var _wasComplete = false;

  @override
  String get provider => 'worker';

  @override
  VoiceSnapshot get state => _state;

  @override
  Stream<VoiceSnapshot> get states => _states.stream;

  @override
  Stream<VoiceLevels> get levels => const Stream.empty();

  @override
  Stream<VoiceEvent> get events => _events.stream;

  @override
  String? get lastAssistantLine => _session.lastHandlerLine;

  @override
  Future<void> connect() async {
    _calls = _session.states.listen((_) => _publish());
    final voice = this.voice;
    if (voice != null && await voice.isReady()) {
      final loop = _loop = voice.loopFor(
        _session,
        handlerById(_mission.handlerId),
      );
      _voiceStates = loop.states.listen((_) => _publish());
      _publish();
      await loop.start();
    }
    await _session.start();
  }

  @override
  Future<void> disconnect() async {
    _ended = true;
    await _loop?.stop();
    _publish();
  }

  @override
  Future<void> setMuted(bool muted) async {
    final loop = _loop;
    if (loop == null || muted == _muted) return;
    _muted = muted;
    await (muted ? loop.stop() : loop.start());
    _publish();
  }

  @override
  Future<void> sendText(String text) async {
    unawaited(_loop?.silence());
    await _session.send(text);
  }

  @override
  Future<void> interrupt() async {
    final speaking = _state.assistant == AssistantActivity.speaking;
    await _loop?.silence();
    _session.interrupt();
    if (speaking && !_events.isClosed) {
      _events.add(const AssistantInterrupted());
    }
  }

  @override
  Future<bool> reportDone() async {
    if (_session.state.busy) _session.interrupt();
    await _session.send(doneWords);
    return _session.state.phase == CallPhase.complete;
  }

  @override
  Future<void> dispose() async {
    await _calls?.cancel();
    await _voiceStates?.cancel();
    await _loop?.dispose();
    await _session.dispose();
    await _states.close();
    await _events.close();
  }

  void _publish() {
    final call = _session.state;
    final loop = _loop;
    final voice = loop?.state ?? const VoiceState();
    final handsFree = loop != null;
    final micTrouble = voice.status == VoiceStatus.failed;
    final starting =
        voice.status == VoiceStatus.starting ||
        (call.phase == CallPhase.ringing && !handsFree);

    final AssistantActivity assistant;
    if (handsFree && !micTrouble && !_muted) {
      assistant = switch (voice.status) {
        VoiceStatus.thinking => AssistantActivity.thinking,
        VoiceStatus.speaking => AssistantActivity.speaking,
        VoiceStatus.listening ||
        VoiceStatus.hearing => AssistantActivity.listening,
        _ => AssistantActivity.idle,
      };
    } else {
      assistant = switch (call.phase) {
        CallPhase.ringing || CallPhase.thinking => AssistantActivity.thinking,
        CallPhase.replying => AssistantActivity.speaking,
        _ => AssistantActivity.listening,
      };
    }

    final complete = call.phase == CallPhase.complete;
    if (complete && !_wasComplete && !_events.isClosed) {
      _events.add(const ToolCalled('mission_accomplished'));
    }
    _wasComplete = complete;
    final failed = call.phase == CallPhase.failed;
    if (failed && _state.connection != VoiceConnection.failed) {
      if (!_events.isClosed) {
        _events.add(VoiceFailed(call.error?.code ?? 'turn_failed'));
      }
    }

    _state = VoiceSnapshot(
      connection: _ended
          ? VoiceConnection.ended
          : failed
          ? VoiceConnection.failed
          : starting
          ? VoiceConnection.connecting
          : VoiceConnection.connected,
      assistant: assistant,
      userSpeaking: voice.status == VoiceStatus.hearing,
      handsFree: handsFree,
      micTrouble: micTrouble,
      muted: _muted,
      lines: call.lines,
      reply: call.busy ? call.reply : '',
      partial: voice.partial,
      complete: complete,
      error: failed ? (call.error?.friendly ?? 'Line trouble') : null,
    );
    if (!_states.isClosed) _states.add(_state);
  }
}
