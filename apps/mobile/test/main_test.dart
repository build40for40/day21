import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:day21/escalation/escalation.dart';
import 'package:day21/escalation/alerts.dart';
import 'package:day21/main.dart';
import 'package:day21/mission/mission.dart';
import 'package:day21/mission/uk_time.dart';
import 'package:day21/services.dart';

import 'support/fake_api.dart';
import 'support/fakes.dart';
import 'support/fixtures.dart';

/// Pumps through a few frames of async work without waiting for the
/// countdown's periodic timer to stop (it never does).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<MissionController> launch(
  WidgetTester tester, {
  FakeWorker? worker,
  FakeEscalation? escalation,
  DateTime Function()? clock,
  String? handlerId = 'mum',
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = await fakeController(
    worker: worker,
    escalation: escalation,
    clock: clock,
    handlerId: handlerId,
  );
  await tester.pumpWidget(Day21App(controller: controller));
  await settle(tester);
  return controller;
}

/// Opens the fixture mission without the briefing call.
Future<void> open(WidgetTester tester, MissionController controller) async {
  final mission = maya();
  await controller.accept(
    FiledMission(
      title: mission.title,
      goal: mission.goal,
      deadline: mission.deadline,
      checkIns: mission.checkIns,
    ),
  );
  await settle(tester);
}

Future<void> reply(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('call-reply')), text);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await settle(tester);
  await settle(tester);
}

void main() {
  setUpAll(initUkTime);

  testWidgets('first launch goes straight to ready with Mum', (tester) async {
    await launch(tester, handlerId: null);
    expect(find.text('Choose your handler'), findsNothing);
    expect(find.text('Mum is standing by'), findsOneWidget);
    expect(find.text('Swap handler'), findsNothing);
  });

  testWidgets('the briefing call files a mission and books its alarms', (
    tester,
  ) async {
    final escalation = FakeEscalation();
    final worker = FakeWorker(
      turns: const [ScriptedTurn("Mum. What's the job, Agent?"), filedTurn],
    );
    await launch(tester, worker: worker, escalation: escalation);
    await tester.tap(find.byKey(const Key('brief')));
    await settle(tester);
    expect(find.text('SECURE LINE'), findsOneWidget);
    expect(find.textContaining('Briefing'), findsOneWidget);
    expect(find.text("Mum. What's the job, Agent?"), findsOneWidget);
    expect(find.byKey(const Key('done')), findsNothing);
    expect(worker.requests.single['stage'], 'capture');
    expect(worker.requests.single['first_call'], isTrue);

    await reply(tester, 'Pick up Maya from nursery at four');
    expect(find.text('Mum · SILVER KITE'), findsOneWidget);
    expect(find.text('4h 00m'), findsOneWidget);
    expect(find.text('Pick up Maya from Little Acorns'), findsOneWidget);
    expect(
      find.text('Check the car is back from the neighbour.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('intel')), findsOneWidget);
    expect(find.text('Maya waits alone at the gate.'), findsOneWidget);
    expect(find.text('Call Mum'), findsOneWidget);
    expect(find.text('Mission complete'), findsOneWidget);
    expect(escalation.scheduled, hasLength(4));
  });

  testWidgets('says so when notifications are off, and asks again', (
    tester,
  ) async {
    final escalation = FakeEscalation()
      ..ready = const AlertReadiness(notifications: false);
    final controller = await launch(tester, escalation: escalation);
    await open(tester, controller);
    expect(find.textContaining("Mum can't reach you"), findsOneWidget);
    final asked = escalation.permissionsAsked;
    escalation.ready = const AlertReadiness();
    await tester.tap(find.text('Turn on notifications'));
    await settle(tester);
    expect(escalation.permissionsAsked, asked + 1);
    expect(find.byKey(const Key('alerts-card')), findsNothing);
  });

  testWidgets("asks to let the handler's calls through Do Not Disturb", (
    tester,
  ) async {
    final escalation = FakeEscalation()
      ..ready = const AlertReadiness(throughDnd: false);
    final controller = await launch(tester, escalation: escalation);
    await open(tester, controller);
    await tester.tap(find.text('Let Mum through'));
    await settle(tester);
    expect(escalation.dndAsked, 1);
    escalation
      ..scheduled.clear()
      ..ready = const AlertReadiness();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.byKey(const Key('alerts-card')), findsNothing);
    expect(escalation.scheduled, isNotEmpty);
  });

  testWidgets('a tapped alarm opens a check-in, which leaves its note', (
    tester,
  ) async {
    final escalation = FakeEscalation();
    final worker = FakeWorker(
      turns: [
        const ScriptedTurn('Agent, Mum. Is the car back?'),
        ScriptedTurn(
          'Two it is. Mum out.',
          event: endCallEvent('continuing', note: 'Car is back at two.'),
        ),
      ],
    );
    final controller = await launch(
      tester,
      worker: worker,
      escalation: escalation,
    );
    await open(tester, controller);
    escalation.tap(
      AlertPayload(controller.mission!.id, 'check_in', checkIn: 0),
    );
    await settle(tester);
    expect(find.textContaining('Check-in · SILVER KITE'), findsOneWidget);
    expect(worker.requests.single['stage'], 'check_in');
    expect(worker.requests.single['trigger'], 'scheduled');
    expect(
      worker.requests.single['purpose'],
      'Check the car is back from the neighbour.',
    );

    await reply(tester, 'Not till two');
    expect(find.text('12:00  Car is back at two.'), findsOneWidget);
    expect(controller.mission?.isOpen, isTrue);
  });

  testWidgets('saying it is done on a check-in runs the closing script', (
    tester,
  ) async {
    final escalation = FakeEscalation();
    final worker = FakeWorker(
      turns: [
        const ScriptedTurn('Agent, Mum. Status?'),
        ScriptedTurn('Noted.', event: endCallEvent('done')),
        ScriptedTurn(
          'Silver Kite is closed. Tidy work.',
          event: closeEvent('success', 'One small human, collected.'),
        ),
      ],
    );
    final controller = await launch(
      tester,
      worker: worker,
      escalation: escalation,
    );
    await open(tester, controller);
    await tester.tap(find.byKey(const Key('call')));
    await settle(tester);
    expect(worker.requests.single['trigger'], 'user');

    await tester.tap(find.byKey(const Key('done')));
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }
    expect(worker.requests.last['stage'], 'final');
    expect(worker.requests.last['known_outcome'], 'success');
    expect(find.text('MISSION REPORT'), findsOneWidget);
    expect(find.text('Status: accomplished'), findsOneWidget);
    expect(find.text('"One small human, collected."'), findsOneWidget);
    expect(escalation.cancelled, greaterThan(0));

    await tester.tap(find.text('Brief the next one'));
    await settle(tester);
    expect(find.text('Mum is standing by'), findsOneWidget);
    expect(find.text('SILVER KITE'), findsOneWidget);
  });

  testWidgets('past the deadline the call is the debrief, win or lose', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 11, 30, 12);
    final worker = FakeWorker(
      turns: [
        const ScriptedTurn("Agent. Time's up. Is it done?"),
        ScriptedTurn(
          'The clock took this one.',
          event: closeEvent('failure', 'The clock won. Ready when you are.'),
        ),
      ],
    );
    final controller = await launch(tester, worker: worker, clock: () => now);
    await open(tester, controller);
    expect(find.text('Call Mum'), findsOneWidget);
    now = DateTime.utc(2026, 11, 30, 16, 5);
    await settle(tester);
    expect(find.text("Time's up"), findsOneWidget);
    expect(find.text('DEADLINE PASSED'), findsOneWidget);

    await tester.tap(find.text('Debrief with Mum'));
    await settle(tester);
    expect(worker.requests.single['stage'], 'final');
    await reply(tester, 'No, never went');
    expect(find.text('Status: not completed'), findsOneWidget);
    expect(find.text('"The clock won. Ready when you are."'), findsOneWidget);
  });

  testWidgets('standing down cancels the alarms and goes back to ready', (
    tester,
  ) async {
    final escalation = FakeEscalation();
    final controller = await launch(tester, escalation: escalation);
    await open(tester, controller);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Stand down'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Stand down'));
    await settle(tester);
    expect(escalation.scheduled, isEmpty);
    expect(find.text("What's the one thing you can't miss?"), findsOneWidget);
  });

  testWidgets('hanging up a check-in leaves the mission live', (tester) async {
    final controller = await launch(
      tester,
      worker: FakeWorker(turns: const [ScriptedTurn('Agent. Status?')]),
    );
    await open(tester, controller);
    await tester.tap(find.byKey(const Key('call')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('hang-up')));
    await settle(tester);
    expect(find.text('Call Mum'), findsOneWidget);
    expect(controller.mission?.isOpen, isTrue);
  });

  testWidgets('the test panel moves the clock, and the alarms with it', (
    tester,
  ) async {
    final escalation = FakeEscalation();
    final controller = await launch(tester, escalation: escalation);
    await open(tester, controller);
    await tester.tap(find.byKey(const Key('test-panel')));
    await settle(tester);
    expect(
      find.text(
        'The phone is holding 4. Lock it or leave the app to see one arrive.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('jump-next')));
    await settle(tester);
    expect(controller.now, DateTime.utc(2026, 11, 30, 12, 59, 50));
    expect(escalation.skew, const Duration(minutes: 59, seconds: 50));

    await tester.tap(find.byKey(const Key('jump-final')));
    await settle(tester);
    expect(controller.now, DateTime.utc(2026, 11, 30, 15, 57, 50));
    expect([for (final a in escalation.scheduled) a.id], [100, 101]);

    await tester.tap(find.byKey(const Key('clock-reset')));
    await settle(tester);
    expect(controller.clockSkew, Duration.zero);
    expect(escalation.scheduled, hasLength(4));
  });

  testWidgets('the test panel switches the voice stack for the next call', (
    tester,
  ) async {
    final controller = await launch(tester);
    await tester.tap(find.byKey(const Key('test-panel')));
    await settle(tester);
    expect(
      find.text('Voice for the next call. Build default: Phone + Worker.'),
      findsOneWidget,
    );
    final worker = find.byKey(const Key('call-stack-worker'));
    await tester.ensureVisible(worker);
    expect(tester.widget<ChoiceChip>(worker).selected, isTrue);

    await tester.tap(find.byKey(const Key('call-stack-gemini-live')));
    await settle(tester);
    expect(controller.callStack, CallStack.geminiLive);
    expect(tester.widget<ChoiceChip>(worker).selected, isFalse);

    await tester.tap(find.byKey(const Key('call-stack-reset')));
    await settle(tester);
    expect(controller.callStack, isNull);
    expect(tester.widget<ChoiceChip>(worker).selected, isTrue);
  });
}
