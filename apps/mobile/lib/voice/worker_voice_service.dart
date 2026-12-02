import 'dart:async';

import '../api/api_client.dart';
import '../call/mission_session.dart';
import '../handlers/handlers.dart';
import 'sounds.dart';
import 'voice.dart';
import 'voice_loop.dart';
import 'voice_service.dart';

const doneWords = "It's done.";

/// The original call: they type, each turn goes to the Worker for Claude's
/// reply, and the reply is spoken a sentence at a time in the handler's
/// voice. Without [voice], or on a typed call, it's text only.
class WorkerVoiceService implements VoiceService {
  WorkerVoiceService({
    required ApiClient api,
    required this.setup,
    this.voice,
    DateTime Function()? clock,
  }) : _session = MissionSession(
         api: api,
         handlerId: setup.handlerId,
         stage: setup.stage,
         mission: setup.mission,
         recentTitles: setup.recentTitles,
         firstCall: setup.firstCall,
         userCalled: setup.userCalled,
         purpose: setup.purpose,
         knownSuccess: setup.knownSuccess,
         clock: clock,
       );

  final CallSetup setup;
  final Voice? voice;
  final MissionSession _session;

  final _states = StreamController<VoiceSnapshot>.broadcast();
  final _events = StreamController<VoiceEvent>.broadcast();
  var _state = const VoiceSnapshot();
  StreamSubscription<CallState>? _calls;
  StreamSubscription<VoiceState>? _voiceStates;
  VoiceLoop? _loop;
  var _muted = false;
  var _ended = false;
  TurnEvent? _lastResult;

  @override
  String get provider => 'worker';

  @override
  String get stage => _session.stage;

  @override
  VoiceSnapshot get state => _state;

  @override
  Stream<VoiceSnapshot> get states => _states.stream;

  @override
  Stream<VoiceLevels> get levels => const Stream.empty();

  @override
  Stream<VoiceEvent> get events => _events.stream;

  @override
  String? get lastAssistantLine {
    final line = _session.lastHandlerLine;
    return line == null ? null : stripCues(line);
  }

  @override
  Future<void> connect() async {
    _calls = _session.states.listen((_) => _publish());
    final voice = this.voice;
    if (!setup.typed && voice != null) {
      final handler = handlerById(setup.handlerId);
      final loop = _loop = voice.loopFor(_session, handler);
      _voiceStates = loop.states.listen((_) => _publish());
      _publish();
      await loop.start();
      final ritual =
          handler.ritual?.forCall(setup.stage, firstCall: setup.firstCall) ??
          '';
      if (loop.running && ritual.isNotEmpty) {
        loop.announce(ritual);
        _session.ritual = ritual;
      }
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
    if (loop == null || !loop.listens || muted == _muted) return;
    _muted = muted;
    await (muted ? loop.stop() : loop.start());
    _publish();
  }

  @override
  Future<void> sendText(String text) async {
    unawaited(_loop?.silence());
    if (_session.state.busy) _session.interrupt();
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
    unawaited(_loop?.silence());
    await _session.send(doneWords);
    return _session.state.phase != CallPhase.failed;
  }

  @override
  Future<bool> closeOut() async {
    await _session.closeOut();
    return _session.state.result is TurnClose;
  }

  @override
  Future<void> finishSpeaking() async {
    final loop = _loop;
    if (loop == null) {
      // A typed call: leave the last line up long enough to read.
      final words = (_session.lastHandlerLine ?? '').split(' ').length;
      await Future<void>.delayed(
        Duration(milliseconds: (words * 300).clamp(1500, 9000)),
      );
      return;
    }
    // Give the loop a beat to take the last line, then let every sentence
    // of it play out, however long the read-back is.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await loop.finishSpeaking().timeout(
      const Duration(minutes: 3),
      onTimeout: () {},
    );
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
    final handsFree = loop?.listens ?? false;
    final voiceTrouble = voice.status == VoiceStatus.failed;
    final micTrouble = handsFree && voiceTrouble;
    final starting =
        voice.status == VoiceStatus.starting ||
        (call.phase == CallPhase.ringing && !handsFree);

    final AssistantActivity assistant;
    if (loop != null && !voiceTrouble && !_muted) {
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

    final result = call.phase == CallPhase.complete ? call.result : null;
    if (result != null && !identical(result, _lastResult)) {
      if (!_events.isClosed) _events.add(ToolCalled(_toolName(result)));
    }
    _lastResult = result;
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
      lines: [
        for (final line in call.lines)
          line.fromHandler ? CallLine.handler(stripCues(line.text)) : line,
      ],
      reply: call.busy ? stripCues(call.reply) : '',
      partial: voice.partial,
      result: result,
      error: failed ? (call.error?.friendly ?? 'Line trouble') : null,
    );
    if (!_states.isClosed) _states.add(_state);
  }
}

String _toolName(TurnEvent result) => switch (result) {
  TurnMission() => 'file_mission',
  TurnEndCall() => 'end_call',
  TurnClose() => 'close_mission',
  _ => 'unknown',
};
