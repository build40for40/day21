import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:day21/escalation/escalation.dart';
import 'package:day21/main.dart';
import 'package:day21/mission/uk_time.dart';
import 'package:day21/services.dart';

import 'support/fake_api.dart';
import 'support/fakes.dart';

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

Future<void> briefAndAccept(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('brief')), 'pick up Maya at 4');
  await tester.tap(find.text('Brief Mum'));
  await settle(tester);
  expect(find.text('SILVER KITE'), findsOneWidget);
  await tester.tap(find.text('Accept mission'));
  await settle(tester);
}

void main() {
  setUpAll(initUkTime);

  testWidgets('first launch goes straight to the briefing with Mum', (
    tester,
  ) async {
    await launch(tester, handlerId: null);
    expect(find.text('Choose your handler'), findsNothing);
    expect(find.text('Mum is listening'), findsOneWidget);
    expect(find.text('Swap handler'), findsNothing);
  });

  testWidgets('a brief becomes a dossier, then a live mission', (tester) async {
    final escalation = FakeEscalation();
    await launch(
      tester,
      worker: FakeWorker(dossier: fakeDossierJson),
      escalation: escalation,
    );
    expect(find.text('What needs doing in the next 24 hours?'), findsOneWidget);
    await briefAndAccept(tester);

    expect(find.byKey(const Key('countdown')), findsOneWidget);
    expect(find.text('3h 30m'), findsOneWidget);
    expect(find.text('Call Mum'), findsOneWidget);
    expect(find.text('Mission complete'), findsOneWidget);
    expect(find.text('Stand down'), findsOneWidget);
    expect(escalation.scheduled, isNotEmpty);
    expect(find.byKey(const Key('intel')), findsOneWidget);
    expect(find.text('Maya waits alone at the gate.'), findsOneWidget);
  });

  testWidgets('shows why a brief failed', (tester) async {
    await launch(tester, worker: FakeWorker(briefStatus: 422));
    await tester.enterText(find.byKey(const Key('brief')), 'hmm');
    await tester.tap(find.text('Brief Mum'));
    await settle(tester);
    expect(find.text('Say what and when.'), findsOneWidget);
  });

  testWidgets('says so when notifications are off, and asks again', (
    tester,
  ) async {
    final escalation = FakeEscalation()
      ..ready = const AlertReadiness(notifications: false);
    await launch(tester, escalation: escalation);
    await briefAndAccept(tester);
    expect(find.textContaining("Mum can't reach you"), findsOneWidget);
    final asked = escalation.permissionsAsked;
    escalation.ready = const AlertReadiness();
    await tester.tap(find.text('Turn on notifications'));
    await settle(tester);
    expect(escalation.permissionsAsked, asked + 1);
    expect(find.byKey(const Key('alerts-card')), findsNothing);
  });

  testWidgets('asks to let the final call through Do Not Disturb', (
    tester,
  ) async {
    final escalation = FakeEscalation()
      ..ready = const AlertReadiness(throughDnd: false);
    await launch(tester, escalation: escalation);
    await briefAndAccept(tester);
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

  testWidgets('a mission past its deadline says so and can still be closed', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 11, 30, 12);
    await launch(tester, clock: () => now);
    await briefAndAccept(tester);
    expect(find.text('Call Mum'), findsOneWidget);
    now = DateTime.utc(2026, 11, 30, 16, 5);
    await settle(tester);
    expect(find.text("Time's up"), findsOneWidget);
    expect(find.text('Deadline passed'), findsWidgets);
    expect(find.text('Call Mum'), findsNothing);
    expect(find.text('When can you slot this in?'), findsNothing);
    expect(find.text('Mission complete'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Stand down'), findsOneWidget);
  });

  testWidgets('standing down cancels the ladder and goes back to the brief', (
    tester,
  ) async {
    final escalation = FakeEscalation();
    await launch(
      tester,
      worker: FakeWorker(dossier: fakeDossierJson),
      escalation: escalation,
    );
    await briefAndAccept(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Stand down'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Stand down'));
    await settle(tester);
    expect(escalation.scheduled, isEmpty);
    expect(find.text('What needs doing in the next 24 hours?'), findsOneWidget);
  });

  testWidgets('the call stays on until it is done, then shows the report', (
    tester,
  ) async {
    final escalation = FakeEscalation();
    await launch(
      tester,
      worker: FakeWorker(
        dossier: fakeDossierJson,
        turns: const [
          ScriptedTurn('Agent. Intel is fresh. Shoes on?'),
          ScriptedTurn('Clean op. Mum out.', complete: true),
        ],
      ),
      escalation: escalation,
    );
    await briefAndAccept(tester);
    await tester.tap(find.text('Call Mum'));
    await settle(tester);
    expect(find.text('SECURE LINE'), findsOneWidget);
    expect(find.text('Agent. Intel is fresh. Shoes on?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('done')));
    await settle(tester);
    expect(find.text('MISSION REPORT'), findsOneWidget);
    expect(find.text('"Clean op. Mum out."'), findsOneWidget);
    expect(escalation.cancelled, greaterThan(0));

    await tester.tap(find.text('Brief the next one'));
    await settle(tester);
    expect(find.text('What needs doing in the next 24 hours?'), findsOneWidget);
  });

  testWidgets('hanging up early books a call back', (tester) async {
    final escalation = FakeEscalation();
    await launch(
      tester,
      worker: FakeWorker(
        dossier: fakeDossierJson,
        turns: const [ScriptedTurn('Agent. Shoes on?')],
      ),
      escalation: escalation,
    );
    await briefAndAccept(tester);
    await tester.tap(find.text('Call Mum'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('hang-up')));
    await settle(tester);
    expect(escalation.scheduled.last.payload.rung, 'call_back');
    expect(find.text('Call Mum'), findsOneWidget);
  });
}
