import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../api/api_client.dart';
import '../../mission/mission.dart';
import '../voice_service.dart';
import '../worker_voice_service.dart' show doneWords;
import 'livekit_mapping.dart';

/// The call as a live LiveKit room: the phone streams its mic over WebRTC,
/// and the voice agent the Worker sent into the room hears it, thinks and
/// speaks back. Which models the agent uses is the server's business, so
/// they can change without a new build of the app.
class LiveKitVoiceService implements VoiceService {
  LiveKitVoiceService({
    required this._api,
    required this._mission,
    required this._rung,
    this.stack,
    DateTime Function()? clock,
    this.agentTimeout = const Duration(seconds: 20),
    this.doneTimeout = const Duration(seconds: 12),
  }) : _clock = clock ?? DateTime.now;

  final ApiClient _api;
  final Mission _mission;
  final String _rung;

  /// Asks the Worker for particular models. Null leaves it to the Worker.
  final String? stack;
  final DateTime Function() _clock;
  final Duration agentTimeout;
  final Duration doneTimeout;

  late final lk.Room _room = lk.Room(
    roomOptions: const lk.RoomOptions(
      defaultAudioCaptureOptions: lk.AudioCaptureOptions(
        echoCancellation: true,
        noiseSuppression: true,
        autoGainControl: true,
      ),
    ),
  );
  late final lk.Session _session = lk.Session.fromFixedTokenSource(
    _Tickets(() async {
      final ticket = await _api.startCall(
        handlerId: _mission.handlerId,
        rung: _rung,
        mission: _mission,
        now: _clock(),
        stack: stack,
      );
      return lk.TokenSourceResponse(
        serverUrl: ticket.serverUrl,
        participantToken: ticket.participantToken,
      );
    }),
    options: lk.SessionOptions(room: _room, agentConnectTimeout: agentTimeout),
  );

  final _states = StreamController<VoiceSnapshot>.broadcast();
  final _levels = StreamController<VoiceLevels>.broadcast();
  final _events = StreamController<VoiceEvent>.broadcast();
  var _state = const VoiceSnapshot(handsFree: true);
  lk.EventsListener<lk.RoomEvent>? _listener;
  Timer? _agentTimer;
  var _muted = false;
  var _hungUp = false;
  var _wasConnected = false;
  var _agentLate = false;
  var _complete = false;
  var _disposed = false;

  @override
  String get provider => 'livekit';

  @override
  VoiceSnapshot get state => _state;

  @override
  Stream<VoiceSnapshot> get states => _states.stream;

  @override
  Stream<VoiceLevels> get levels => _levels.stream;

  @override
  Stream<VoiceEvent> get events => _events.stream;

  @override
  String? get lastAssistantLine {
    for (final line in _state.lines.reversed) {
      if (line.fromHandler) return line.text;
    }
    return null;
  }

  lk.RemoteParticipant? get _agent {
    for (final participant in _room.remoteParticipants.values) {
      if (participant.kind == lk.ParticipantKind.AGENT) return participant;
    }
    return null;
  }

  @override
  Future<void> connect() async {
    _session.addListener(_publish);
    _listener = _room.createListener()
      ..on<lk.ParticipantAttributesChanged>((_) => _publish())
      ..on<lk.SpeakingChangedEvent>((_) => _publish())
      ..on<lk.RoomReconnectedEvent>((_) => _emit(const VoiceReconnected()))
      ..on<lk.ActiveSpeakersChangedEvent>((_) {
        if (_levels.isClosed) return;
        _levels.add(
          VoiceLevels(
            user: _room.localParticipant?.audioLevel ?? 0,
            assistant: _agent?.audioLevel ?? 0,
          ),
        );
      });
    _publish();
    try {
      await lk.AudioManager.instance.setSpeakerOutputPreferred(true);
    } on Object catch (e) {
      debugPrint('Speaker routing: $e');
    }
    await _session.start();
    if (_disposed) return;
    _agentTimer = Timer(agentTimeout, () {
      if (_session.agent.isConnected) return;
      _agentLate = true;
      _publish();
    });
    _publish();
  }

  @override
  Future<void> disconnect() async {
    _hungUp = true;
    _agentTimer?.cancel();
    await _session.end();
    _publish();
  }

  @override
  Future<void> setMuted(bool muted) async {
    _muted = muted;
    await _room.localParticipant?.setMicrophoneEnabled(!muted);
    _publish();
  }

  @override
  Future<void> sendText(String text) async {
    await _session.sendText(text);
  }

  @override
  Future<void> interrupt() async {
    final agent = _agent;
    if (agent == null) return;
    try {
      await _room.localParticipant?.performRpc(
        lk.PerformRpcParams(
          destinationIdentity: agent.identity,
          method: 'interrupt',
          payload: '',
        ),
      );
    } on Object catch (e) {
      debugPrint('Interrupt: $e');
    }
  }

  @override
  Future<bool> reportDone() async {
    if (_complete) return true;
    if (_state.connection != VoiceConnection.connected) return false;
    await sendText(doneWords);
    try {
      await states.firstWhere((s) => s.complete).timeout(doneTimeout);
      return true;
    } on TimeoutException {
      return false;
    } on StateError {
      return false;
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _agentTimer?.cancel();
    _session.removeListener(_publish);
    await _listener?.dispose();
    await _session.end();
    await _session.dispose();
    await _room.dispose();
    await _states.close();
    await _levels.close();
    await _events.close();
  }

  void _publish() {
    if (_disposed) return;
    final agent = _session.agent;
    final failure = _session.error;
    final sessionFailed = failure?.kind == lk.SessionErrorKind.connection;
    final agentFailed = agent.error != null || _agentLate;
    if (agent.isConnected) {
      _wasConnected = true;
      _agentLate = false;
    }

    final connection = connectionFrom(
      room: _session.connectionState,
      agentConnected: agent.isConnected,
      agentFailed: agentFailed && !agent.isConnected,
      sessionFailed: sessionFailed,
      wasConnected: _wasConnected,
      hungUp: _hungUp,
    );
    final live = connection == VoiceConnection.connected;
    final assistant = live
        ? assistantFrom(agent.agentState)
        : AssistantActivity.idle;
    final userSpeaking =
        live && !_muted && (_room.localParticipant?.isSpeaking ?? false);

    if (!_complete &&
        _agent?.attributes[missionAttribute] == missionAccomplished) {
      _complete = true;
      _emit(const ToolCalled('mission_accomplished'));
    }
    if (_state.assistant == AssistantActivity.speaking &&
        assistant != AssistantActivity.speaking &&
        userSpeaking) {
      _emit(const AssistantInterrupted());
    }

    String? error;
    if (connection == VoiceConnection.failed) {
      final cause = failure?.cause;
      error = cause is ApiException
          ? cause.friendly
          : sessionFailed
          ? "Can't reach HQ. Check your signal and try again."
          : _wasConnected
          ? 'The line dropped. Hang up and call back.'
          : "The handler didn't pick up. Hang up and try again.";
      if (_state.connection != VoiceConnection.failed) {
        _emit(VoiceFailed(error));
      }
    }

    _state = VoiceSnapshot(
      connection: connection,
      assistant: assistant,
      userSpeaking: userSpeaking,
      handsFree: true,
      micTrouble:
          live &&
          !_muted &&
          !(_room.localParticipant?.isMicrophoneEnabled() ?? false),
      muted: _muted,
      lines: linesFrom(_session.messages),
      complete: _complete,
      error: error,
    );
    if (!_states.isClosed) _states.add(_state);
  }

  void _emit(VoiceEvent event) {
    if (!_events.isClosed) _events.add(event);
  }
}

class _Tickets implements lk.TokenSourceFixed {
  _Tickets(this._fetch);

  final Future<lk.TokenSourceResponse> Function() _fetch;

  @override
  Future<lk.TokenSourceResponse> fetch() => _fetch();
}
