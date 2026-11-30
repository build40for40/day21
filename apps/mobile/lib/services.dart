import 'dart:math';

import 'package:flutter/material.dart';

import 'api/api_client.dart';
import 'config.dart';
import 'escalation/escalation.dart';
import 'handlers/handler.dart';
import 'handlers/handlers.dart';
import 'mission/mission.dart';
import 'mission/mission_store.dart';
import 'voice/livekit/livekit_voice_service.dart';
import 'voice/voice.dart';
import 'voice/voice_service.dart';
import 'voice/worker_voice_service.dart';

/// Builds a call in place of the real ones, for tests.
typedef CallFactory = VoiceService Function(
  CallSetup setup,
  DateTime Function() clock,
);

/// The voice stacks the test panel switches the call between: the original
/// call through the Worker, or a LiveKit room asking for [id].
enum CallStack {
  worker('worker', 'Phone + Worker'),
  claudeElevenLabs('claude-elevenlabs', 'Claude + ElevenLabs'),
  geminiLive('gemini-live', 'Gemini Live'),
  openaiRealtime('openai-realtime', 'OpenAI Realtime');

  const CallStack(this.id, this.label);

  final String id;
  final String label;

  static CallStack? byId(String? id) {
    for (final stack in values) {
      if (stack.id == id) return stack;
    }
    return null;
  }

  /// What the build picks with nothing chosen, from `DAY21_VOICE` and
  /// `DAY21_VOICE_STACK`. Null is a LiveKit call that leaves the stack to
  /// the Worker.
  static CallStack? get buildDefault {
    if (voiceProvider != 'livekit') return worker;
    final named = byId(voiceStack);
    return named == worker ? null : named;
  }
}

/// Everything the screens need, swapped for fakes in tests.
class Services {
  Services({
    required this.store,
    required this.api,
    required this.escalation,
    this.voice,
    this.callFactory,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final MissionStore store;
  final ApiClient api;
  final Escalation escalation;

  /// Null where on-device speech isn't available: the call runs as text.
  final Voice? voice;

  /// Replaces every real call when set.
  final CallFactory? callFactory;
  final DateTime Function() clock;

  /// The call for [setup] on [stack], timed by [clock], which is the app's
  /// own. A null [stack] is the build's own pick.
  VoiceService callFor(
    CallSetup setup,
    DateTime Function() clock, {
    CallStack? stack,
  }) {
    if (callFactory case final factory?) return factory(setup, clock);
    final liveKit = stack == null
        ? voiceProvider == 'livekit'
        : stack != CallStack.worker;
    if (!liveKit) {
      return WorkerVoiceService(
        api: api,
        setup: setup,
        voice: voice,
        clock: clock,
      );
    }
    return LiveKitVoiceService(
      api: api,
      setup: setup,
      clock: clock,
      stack: stack?.id ?? (voiceStack.isEmpty ? null : voiceStack),
    );
  }
}

/// The app's state and every move they can make: pick a handler, brief
/// them on a call, take their check-ins, and close the mission out.
class MissionController extends ChangeNotifier {
  MissionController(this.services);

  final Services services;
  final _random = Random();

  /// For snack bars that outlive the screen that raised them.
  final messengerKey = GlobalKey<ScaffoldMessengerState>();

  /// For opening the call from a notification tap.
  final navigatorKey = GlobalKey<NavigatorState>();

  /// The mission just finished, until they close its report.
  Mission? debrief;

  /// Test panel: calls are typed instead of spoken.
  bool typedCalls = false;

  /// Test panel: the voice stack for the next call. Null is the build's own
  /// pick.
  CallStack? get callStack => CallStack.byId(_store.callStack);

  void say(String text) =>
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(text)));

  void dismissDebrief() {
    debrief = null;
    notifyListeners();
  }

  MissionStore get _store => services.store;

  /// The app's clock: the phone's, moved ahead by whatever the test panel
  /// has added.
  DateTime get now => services.clock().add(clockSkew);

  Duration get clockSkew => _store.clockSkew;

  /// With one handler there's nothing to pick: everyone gets Mum. An id
  /// saved by an older build falls back to the first handler too.
  Handler? get handler => _store.handlerId == null && handlers.length > 1
      ? null
      : handlerById(_store.handlerId);
  Mission? get mission => _store.current;
  List<Mission> get history => _store.history;

  /// Titles of their last few missions, so the next one gets a fresh one.
  List<String> get recentTitles => [for (final m in history.take(10)) m.title];

  Future<void> chooseHandler(Handler handler) async {
    await _store.chooseHandler(handler.id);
    notifyListeners();
  }

  /// The briefing call ended: opens the mission and books every alarm.
  Future<Mission> accept(FiledMission filed) async {
    final mission = Mission(
      id: '${now.millisecondsSinceEpoch}-${_random.nextInt(1 << 20)}',
      handlerId: handler!.id,
      title: filed.title,
      goal: filed.goal,
      deadline: filed.deadline,
      briefedAt: now,
      stakes: filed.stakes,
      intel: filed.intel,
      checkIns: filed.checkIns,
    );
    await _store.open(mission);
    await services.escalation.requestPermissions();
    await reschedule();
    notifyListeners();
    return mission;
  }

  /// Books the open mission's alarms again, after the plan, the clock or
  /// what the phone allows has changed.
  Future<void> reschedule() async {
    final open = mission;
    if (open == null) return;
    await services.escalation.schedule(
      open,
      handlerById(open.handlerId),
      now: now,
      skew: clockSkew,
    );
  }

  /// A check-in ended with the mission still live: keeps the handler's
  /// note for its next call, and books the extra call if one was agreed.
  Future<void> logCall({String note = '', DateTime? nextCheckIn}) async {
    final open = mission;
    if (open == null) return;
    final name = handlerById(open.handlerId).name;
    final checkIns = [
      ...open.checkIns,
      if (nextCheckIn != null)
        CheckIn(
          at: nextCheckIn,
          line: '$name, ringing back as agreed. Pick up, $agentName.',
          purpose: 'The call back agreed on the last call.',
        ),
    ]..sort((a, b) => a.at.compareTo(b.at));
    await _store.update(
      open.copyWith(
        checkIns: checkIns,
        notes: [
          ...open.notes,
          if (note.isNotEmpty) CallNote(at: now, text: note),
        ],
      ),
    );
    if (nextCheckIn != null) await reschedule();
    notifyListeners();
  }

  /// The final call closed the mission. Cancels every alarm and files the
  /// debrief.
  Future<Mission?> close({required bool success, String? debriefLine}) async {
    final open = mission;
    if (open == null) return null;
    await services.escalation.cancelAll();
    final line = debriefLine != null && debriefLine.isNotEmpty
        ? debriefLine
        : success
        ? debriefLineFor(open, now)
        : 'Compromised. It happens to the best of us, $agentName. '
              "There's always a rescue mission.";
    final closed = open.copyWith(
      status: success ? MissionStatus.success : MissionStatus.failure,
      endedAt: now,
      debriefLine: line,
    );
    await _store.close(closed);
    debrief = closed;
    notifyListeners();
    return closed;
  }

  /// The handler's line for the report when the call didn't give one.
  /// Finishing before the closing call earns the pilot episode pride
  /// lines, the first [earlyDebriefLines] of the pool.
  static String debriefLineFor(Mission mission, DateTime at) {
    final pool = handlerById(mission.handlerId).lines[LineRung.debrief];
    final early = at.isBefore(mission.finalCallAt);
    final split = earlyDebriefLines.clamp(0, pool.length);
    var choices = early ? pool.sublist(0, split) : pool.sublist(split);
    if (choices.isEmpty) choices = pool;
    if (choices.isEmpty) return '';
    return choices[mission.id.hashCode.abs() % choices.length];
  }

  /// How many of the debrief lines at the top of a pool are for finishing
  /// early.
  static const earlyDebriefLines = 3;

  /// Stand down: no shame, nothing more fires, brief the next one.
  Future<String?> standDown({String? line}) async {
    final open = mission;
    if (open == null) return null;
    await services.escalation.cancelAll();
    final said =
        line ??
        LinePicker(
          handlerById(open.handlerId).lines,
          open.id,
        ).next(LineRung.standDown);
    await _store.close(
      open.copyWith(
        status: MissionStatus.stoodDown,
        endedAt: now,
        debriefLine: said,
      ),
    );
    notifyListeners();
    return said;
  }

  /// Test panel: moves the app's clock to [skew] ahead of the phone's and
  /// books the alarms again to match.
  Future<void> setClockSkew(Duration skew) async {
    await _store.setClockSkew(skew.isNegative ? Duration.zero : skew);
    await reschedule();
    notifyListeners();
  }

  /// Test panel: jumps the clock so that [moment] is [lead] away.
  Future<void> jumpTo(DateTime moment, {Duration lead = Duration.zero}) =>
      setClockSkew(moment.subtract(lead).difference(services.clock()));

  /// Test panel: opens [mission] without a briefing call.
  Future<void> openScenario(FiledMission filed) async {
    if (mission != null) await standDown();
    debrief = null;
    await accept(filed);
  }

  Future<void> setCallStack(CallStack? stack) async {
    await _store.setCallStack(stack?.id);
    notifyListeners();
  }

  /// The call for [setup] on the chosen stack, on the app's clock.
  VoiceService callFor(CallSetup setup) =>
      services.callFor(setup, () => now, stack: callStack);

  void setTypedCalls(bool typed) {
    typedCalls = typed;
    notifyListeners();
  }
}
