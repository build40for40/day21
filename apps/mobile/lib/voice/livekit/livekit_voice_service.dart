import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../api/api_client.dart';
import '../voice_service.dart';
import '../worker_voice_service.dart' show doneWords;
import 'livekit_mapping.dart';

/// The call as a live LiveKit room: the phone streams its mic over WebRTC,
/// and the voice agent the Worker sent into the room hears it, thinks and
/// speaks back. Which models the agent uses is the server's business, so
/// they can change without a new build of the app.
///
/// The handler ends a stage with its tool, as on the original call. The
/// agent passes each use of it here, the Worker checks it, and the result
/// lands in [VoiceSnapshot.result].
class LiveKitVoiceService implements VoiceService {
  LiveKitVoiceService({
    required this._api,
    required this.setup,
    this.stack,
    DateTime Function()? clock,
    this.agentTimeout = const Duration(seconds: 20),
  }) : _clock = clock ?? DateTime.now,
       _stage = setup.stage,
       _knownSuccess = setup.knownSuccess;

  final ApiClient _api;
  final CallSetup setup;

  /// Asks the Worker for particular models. Null leaves it to the Worker.
  final String? stack;
  final DateTime Function() _clock;
  final Duration agentTimeout;

  final _states = StreamController<VoiceSnapshot>.broadcast();
  final _levels = StreamController<VoiceLevels>.broadcast();
  final _events = StreamController<VoiceEvent>.broadcast();
  late var _state = VoiceSnapshot(handsFree: !setup.typed);

  lk.Room? _room;
  lk.Session? _session;
  lk.EventsListener<lk.RoomEvent>? _listener;
  Timer? _agentTimer;

  String _stage;
  bool _knownSuccess;

  /// What was said before [closeOut] moved the call to a new room.
  var _earlier = const <CallLine>[];
  TurnEvent? _result;
  var _muted = false;
  var _hungUp = false;
  var _wasConnected = false;
  var _agentLate = false;
  var _disposed = false;

  @override
  String get provider => 'livekit';

  @override
  String get stage => _stage;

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
    for (final participant
        in _room?.remoteParticipants.values ?? const <lk.RemoteParticipant>[]) {
      if (participant.kind == lk.ParticipantKind.AGENT) return participant;
    }
    return null;
  }

  @override
  Future<void> connect() async {
    try {
      await lk.AudioManager.instance.setSpeakerOutputPreferred(true);
    } on Object catch (e) {
      debugPrint('Speaker routing: $e');
    }
    await _open();
  }

  /// Joins a fresh room for the current stage.
  Future<void> _open() async {
    final room = _room = lk.Room(
      roomOptions: const lk.RoomOptions(
        defaultAudioCaptureOptions: lk.AudioCaptureOptions(
          echoCancellation: true,
          noiseSuppression: true,
          autoGainControl: true,
        ),
      ),
    );
    final session = _session = lk.Session.fromFixedTokenSource(
      _Tickets(() async {
        final ticket = await _api.startCall(
          handlerId: setup.handlerId,
          stage: _stage,
          now: _clock(),
          mission: setup.mission,
          recentTitles: setup.recentTitles,
          firstCall: setup.firstCall,
          userCalled: setup.userCalled,
          purpose: setup.purpose,
          knownSuccess: _knownSuccess,
          stack: stack,
        );
        return lk.TokenSourceResponse(
          serverUrl: ticket.serverUrl,
          participantToken: ticket.participantToken,
        );
      }),
      options: lk.SessionOptions(
        room: room,
        agentConnectTimeout: agentTimeout,
        preConnectAudio: !setup.typed,
      ),
    );
    _wasConnected = false;
    _agentLate = false;
    session.addListener(_publish);
    room.registerRpcMethod(toolRpc, _onTool);
    _listener = room.createListener()
      ..on<lk.ParticipantAttributesChanged>((_) => _publish())
      ..on<lk.SpeakingChangedEvent>((_) => _publish())
      ..on<lk.RoomReconnectedEvent>((_) => _emit(const VoiceReconnected()))
      ..on<lk.ActiveSpeakersChangedEvent>((_) {
        if (_levels.isClosed) return;
        _levels.add(
          VoiceLevels(
            user: room.localParticipant?.audioLevel ?? 0,
            assistant: _agent?.audioLevel ?? 0,
          ),
        );
      });
    _publish();
    await session.start();
    if (_disposed || !identical(session, _session)) return;
    if (setup.typed || _muted) {
      await room.localParticipant?.setMicrophoneEnabled(false);
    }
    _agentTimer = Timer(agentTimeout, () {
      if (session.agent.isConnected) return;
      _agentLate = true;
      _publish();
    });
    _publish();
  }

  Future<void> _close() async {
    _agentTimer?.cancel();
    final session = _session;
    final room = _room;
    final listener = _listener;
    _session = null;
    _room = null;
    _listener = null;
    session?.removeListener(_publish);
    await listener?.dispose();
    await session?.end();
    await session?.dispose();
    await room?.dispose();
  }

  /// The handler used its stage's tool. The Worker checks the input, and a
  /// refusal goes back to the agent so the handler can put it right.
  Future<String> _onTool(lk.RpcInvocationData data) async {
    final TurnEvent event;
    try {
      final call = jsonDecode(data.payload) as Map<String, Object?>;
      event = await _api.resolveTool(
        stage: _stage,
        now: _clock(),
        deadline: setup.mission?.deadline,
        input: call['input'],
      );
    } on ApiException catch (e) {
      throw lk.RpcError(
        code: e.code == 'tool_invalid' ? toolInvalidCode : toolFailedCode,
        message: e.message ?? "The app couldn't take that.",
      );
    } on FormatException {
      throw lk.RpcError(
        code: toolFailedCode,
        message: "The app couldn't read that.",
      );
    }
    _result = event;
    _emit(
      ToolCalled(switch (event) {
        TurnMission() => 'file_mission',
        TurnEndCall() => 'end_call',
        TurnClose() => 'close_mission',
        _ => 'unknown',
      }),
    );
    _publish();
    return 'ok';
  }

  @override
  Future<void> disconnect() async {
    _hungUp = true;
    await _close();
    _publish();
  }

  @override
  Future<void> setMuted(bool muted) async {
    _muted = muted;
    await _room?.localParticipant?.setMicrophoneEnabled(!muted);
    _publish();
  }

  @override
  Future<void> sendText(String text) async {
    await _session?.sendText(text);
  }

  @override
  Future<void> interrupt() async {
    final agent = _agent;
    if (agent == null) return;
    try {
      await _room?.localParticipant?.performRpc(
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
    if (_state.connection != VoiceConnection.connected) return false;
    await sendText(doneWords);
    return true;
  }

  @override
  Future<bool> closeOut() async {
    _earlier = _state.lines;
    await _close();
    _result = null;
    _stage = 'final';
    _knownSuccess = true;
    final up = states
        .firstWhere(
          (s) =>
              s.connection == VoiceConnection.connected ||
              s.connection == VoiceConnection.failed,
        )
        .timeout(agentTimeout * 2, onTimeout: () => _state);
    await _open();
    return (await up).connection == VoiceConnection.connected;
  }

  @override
  Future<void> finishSpeaking() async {
    bool speaking(VoiceSnapshot s) =>
        s.assistant == AssistantActivity.speaking &&
        s.connection == VoiceConnection.connected;
    // A read-back starts a moment after the tool call that carries it.
    if (!speaking(_state)) {
      await states
          .firstWhere(speaking)
          .timeout(const Duration(seconds: 3), onTimeout: () => _state);
    }
    if (!speaking(_state)) return;
    await states
        .firstWhere((s) => !speaking(s))
        .timeout(const Duration(minutes: 3), onTimeout: () => _state);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _close();
    await _states.close();
    await _levels.close();
    await _events.close();
  }

  void _publish() {
    if (_disposed) return;
    final session = _session;
    final agent = session?.agent;
    final failure = session?.error;
    final sessionFailed = failure?.kind == lk.SessionErrorKind.connection;
    final agentConnected = agent?.isConnected ?? false;
    final agentFailed = agent?.error != null || _agentLate;
    if (agentConnected) {
      _wasConnected = true;
      _agentLate = false;
    }

    final connection = connectionFrom(
      room: session?.connectionState ?? lk.ConnectionState.connecting,
      agentConnected: agentConnected,
      agentFailed: agentFailed && !agentConnected,
      sessionFailed: sessionFailed,
      wasConnected: _wasConnected,
      hungUp: _hungUp,
    );
    final live = connection == VoiceConnection.connected;
    final local = _room?.localParticipant;
    final assistant = live
        ? assistantFrom(agent?.agentState)
        : AssistantActivity.idle;
    final micOn = !setup.typed && !_muted;
    final userSpeaking = live && micOn && (local?.isSpeaking ?? false);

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
      handsFree: !setup.typed,
      micTrouble: live && micOn && !(local?.isMicrophoneEnabled() ?? false),
      muted: _muted,
      lines: [..._earlier, if (session != null) ...linesFrom(session.messages)],
      result: _result,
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
