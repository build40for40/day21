import 'dart:async';

import '../api/api_client.dart';
import '../handlers/handlers.dart';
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

  /// The handler filed the mission as done.
  complete,

  /// The last turn failed. They can try again.
  failed,
}

class CallState {
  const CallState({
    this.phase = CallPhase.ringing,
    this.lines = const [],
    this.reply = '',
    this.error,
  });

  final CallPhase phase;

  /// Everything said so far, oldest first, not counting [reply].
  final List<CallLine> lines;

  /// The handler's line as it streams in.
  final String reply;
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
    error: error,
  );
}

/// One live call with the handler, modelled on Sous's cooking session: what
/// they say goes to the Worker with the mission and the call so far, and the
/// handler's reply streams back for the voice loop to speak.
class MissionSession {
  MissionSession({
    required this._api,
    required this.mission,
    required this.rung,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ApiClient _api;
  final Mission mission;

  /// Why the handler is calling: `brief`, `final_call`, `call_back` and so on.
  final String rung;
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
    var complete = false;
    var reply = '';

    void finish(CallState next) {
      if (generation != _generation) return;
      _turn = null;
      _emit(next);
      if (!done.isCompleted) done.complete();
    }

    _turn = _api
        .turn(
          handlerId: handlerById(mission.handlerId).id,
          rung: rung,
          mission: mission,
          lines: lines,
          now: _clock(),
          silent: silent,
        )
        .listen(
          (event) {
            if (generation != _generation) return;
            switch (event) {
              case TurnText(:final delta):
                reply += delta;
                _emit(_state.copyWith(phase: CallPhase.replying, reply: reply));
              case TurnComplete():
                complete = true;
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
                phase: complete ? CallPhase.complete : CallPhase.waiting,
                lines: [...lines, if (said.isNotEmpty) CallLine.handler(said)],
                reply: said,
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
