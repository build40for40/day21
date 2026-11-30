import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
  String? handlerId = 'spy',
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = await fakeController(
    worker: worker,
    escalation: escalation,
    handlerId: handlerId,
  );
  await tester.pumpWidget(Day21App(controller: controller));
  await settle(tester);
  return controller;
}

Future<void> briefAndAccept(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('brief')), 'pick up Maya at 4');
  await tester.tap(find.text('Brief Juniper'));
  await settle(tester);
  expect(find.text('SILVER KITE'), findsOneWidget);
  await tester.tap(find.text('Accept mission'));
  await settle(tester);
}

void main() {
  setUpAll(initUkTime);

  testWidgets('starts by choosing a handler', (tester) async {
    await launch(tester, handlerId: null);
    expect(find.text('Choose your handler'), findsOneWidget);
    for (final name in ['Juniper', 'Hale', 'ORLA', 'Gaffer Moss']) {
      expect(find.text(name), findsOneWidget);
    }
    await tester.tap(find.text('Gaffer Moss'));
    await settle(tester);
    expect(find.text('Gaffer Moss is listening'), findsOneWidget);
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
    expect(find.text('Call Juniper'), findsOneWidget);
    expect(find.text('Mission complete'), findsOneWidget);
    expect(find.text('Stand down'), findsOneWidget);
    expect(escalation.scheduled, isNotEmpty);
  });

  testWidgets('shows why a brief failed', (tester) async {
    await launch(tester, worker: FakeWorker(briefStatus: 422));
    await tester.enterText(find.byKey(const Key('brief')), 'hmm');
    await tester.tap(find.text('Brief Juniper'));
    await settle(tester);
    expect(find.text('Say what and when.'), findsOneWidget);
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
          ScriptedTurn('Clean op. Juniper out.', complete: true),
        ],
      ),
      escalation: escalation,
    );
    await briefAndAccept(tester);
    await tester.tap(find.text('Call Juniper'));
    await settle(tester);
    expect(find.text('SECURE LINE'), findsOneWidget);
    expect(find.text('Agent. Intel is fresh. Shoes on?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('done')));
    await settle(tester);
    expect(find.text('MISSION REPORT'), findsOneWidget);
    expect(find.text('"Clean op. Juniper out."'), findsOneWidget);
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
    await tester.tap(find.text('Call Juniper'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('hang-up')));
    await settle(tester);
    expect(escalation.scheduled.last.payload.rung, 'call_back');
    expect(find.text('Call Juniper'), findsOneWidget);
  });
}
