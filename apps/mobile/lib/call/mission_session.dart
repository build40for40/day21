import 'dart:async';

import '../api/api_client.dart';
import '../mission/mission.dart';

enum CallPhase {
  /// Nothing sent yet.
  ringing,

  /// Waiting on the handler's first words.
  thinking,

  /// The handler's line is streaming in.
  replying,

  /// Their turn.
  waiting,

  /// The handler ended the call with its tool: see [CallState.result].
  complete,

  /// The last turn failed. They can try again.
  failed,
}

class CallState {
  const CallState({
    this.phase = CallPhase.ringing,
    this.lines = const [],
    this.reply = '',
    this.result,
    this.error,
  });

  final CallPhase phase;

  /// Everything said so far, oldest first, not counting [reply].
  final List<CallLine> lines;

  /// The handler's line as it streams in.
  final String reply;

  /// How the call ended, once [phase] is [CallPhase.complete]: a
  /// [TurnMission], [TurnEndCall] or [TurnClose].
  final TurnEvent? result;
  final ApiException? error;

  bool get busy => phase == CallPhase.thinking || phase == CallPhase.replying;

  /// Whether a new line from them can go to the handler now.
  bool get canSpeak => !busy && phase != CallPhase.complete;

  CallState copyWith({
    CallPhase? phase,
    List<CallLine>? lines,
    String? reply,
    ApiException? error,
  }) => CallState(
    phase: phase ?? this.phase,
    lines: lines ?? this.lines,
    reply: reply ?? this.reply,
    result: result,
    error: error,
  );
}

/// One live call with the handler, modelled on Sous's cooking session: what
/// they say goes to the Worker with the stage, the mission and the call so
/// far, and the handler's reply streams back for the voice loop to speak.
/// The call ends when the handler uses its stage's tool.
class MissionSession {
  MissionSession({
    required this._api,
    required this.handlerId,
    required this.stage,
    this.mission,
    this.recentTitles = const [],
    this.firstCall = false,
    this.userCalled = false,
    this.purpose = '',
    this.knownSuccess = false,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ApiClient _api;
  final String handlerId;

  /// `capture`, `check_in` or `final`. A check-in that ends with the
  /// mission done moves on to `final` through [closeOut].
  String stage;

  /// The open mission. Null while it's being captured.
  final Mission? mission;

  /// Capture: titles of their last few missions, so this one is fresh.
  final List<String> recentTitles;

  /// Capture: they have never briefed a mission before.
  final bool firstCall;

  /// They rang the handler, rather than answering a booked call.
  final bool userCalled;

  /// Why the handler booked this check-in.
  final String purpose;

  /// Final: they've already said it's done.
  bool knownSuccess;

  /// What the app played as the line connected, for the handler to carry on
  /// from. Empty when nothing played.
  String ritual = '';
  final DateTime Function() _clock;

  final _states = StreamController<CallState>.broadcast();
  var _state = const CallState();
  StreamSubscription<TurnEvent>? _turn;
  Completer<void>? _pending;
  var _generation = 0;

  CallState get state => _state;
  Stream<CallState> get states => _states.stream;

  /// The handler speaks first.
  Future<void> start() => _run(null);

  /// Sends what they said. Ignored while the handler is still talking.
  Future<void> send(String text) async {
    final words = text.trim();
    if (words.isEmpty || !_state.canSpeak) return;
    await _run(words);
  }

  /// The check-in heard it's done: the same call carries on as the final
  /// stage, where the handler gives the closing script.
  Future<void> closeOut() async {
    if (_state.busy) return;
    stage = 'final';
    knownSuccess = true;
    await _run(null);
  }

  /// They've gone quiet: the handler checks they're still there.
  Future<void> checkIn() async {
    if (!_state.canSpeak) return;
    await _run(null, silent: true);
  }

  /// Drops the reply that's streaming, keeping what was said of it.
  void interrupt() {
    if (!_state.busy) return;
    _generation++;
    unawaited(_turn?.cancel());
    _turn = null;
    _settle();
    final said = _state.reply.trim();
    _emit(
      _state.copyWith(
        phase: CallPhase.waiting,
        reply: '',
        lines: [..._state.lines, if (said.isNotEmpty) CallLine.handler(said)],
      ),
    );
  }

  Future<void> _run(String? text, {bool silent = false}) async {
    final generation = ++_generation;
    final lines = [..._state.lines, if (text != null) CallLine.agent(text)];
    _emit(CallState(phase: CallPhase.thinking, lines: lines));
    _settle();
    final done = _pending = Completer<void>();
    TurnEvent? result;
    var reply = '';

    void finish(CallState next) {
      if (generation != _generation) return;
      _turn = null;
      _emit(next);
      if (!done.isCompleted) done.complete();
    }

    _turn = _api
        .turn(
          handlerId: handlerId,
          stage: stage,
          mission: mission,
          recentTitles: recentTitles,
          firstCall: firstCall,
          userCalled: userCalled,
          purpose: purpose,
          knownSuccess: knownSuccess,
          lines: lines,
          now: _clock(),
          silent: silent,
          ritual: ritual,
        )
        .listen(
          (event) {
            if (generation != _generation) return;
            switch (event) {
              case TurnText(:final delta):
                reply += delta;
                _emit(_state.copyWith(phase: CallPhase.replying, reply: reply));
              case TurnMission() || TurnEndCall() || TurnClose():
                result = event;
              case TurnDone():
                break;
            }
          },
          onError: (Object e) {
            final error = e is ApiException ? e : const ApiException('network');
            final said = reply.trim();
            finish(
              CallState(
                phase: CallPhase.failed,
                lines: [...lines, if (said.isNotEmpty) CallLine.handler(said)],
                error: error,
              ),
            );
          },
          onDone: () {
            final said = reply.trim();
            finish(
              CallState(
                phase: result != null ? CallPhase.complete : CallPhase.waiting,
                lines: [...lines, if (said.isNotEmpty) CallLine.handler(said)],
                reply: said,
                result: result,
              ),
            );
          },
          cancelOnError: true,
        );
    return done.future;
  }

  /// The handler's last line, for the debrief.
  String? get lastHandlerLine {
    for (final line in _state.lines.reversed) {
      if (line.fromHandler) return line.text;
    }
    return null;
  }

  void _settle() {
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  Future<void> dispose() async {
    _generation++;
    await _turn?.cancel();
    _settle();
    await _states.close();
  }

  void _emit(CallState state) {
    _state = state;
    if (!_states.isClosed) _states.add(state);
  }
}
