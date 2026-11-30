import 'package:flutter_test/flutter_test.dart';
import 'package:day21/api/api_client.dart';
import 'package:day21/call/mission_session.dart';

import '../support/fake_api.dart';
import '../support/fixtures.dart';

MissionSession session(FakeWorker worker, {String stage = 'check_in'}) =>
    MissionSession(
      api: worker.api,
      handlerId: 'mum',
      stage: stage,
      mission: stage == 'capture' ? null : maya(),
      recentTitles: const ['COPPER FINCH'],
      purpose: 'Time to leave.',
      clock: () => DateTime.utc(2026, 11, 30, 15, 31),
    );

void main() {
  test('the handler speaks first, then waits for her', () async {
    final worker = FakeWorker(
      turns: const [ScriptedTurn('Agent. Intel is six hours old. Shoes on?')],
    );
    final call = session(worker);
    await call.start();
    expect(call.state.phase, CallPhase.waiting);
    expect(call.state.lines.single.fromHandler, isTrue);
    expect(
      call.state.lines.single.text,
      'Agent. Intel is six hours old. Shoes on?',
    );
    expect(worker.requests.single['messages'], isEmpty);
    expect(worker.requests.single['stage'], 'check_in');
    expect(worker.requests.single['purpose'], 'Time to leave.');
  });

  test('sends what she says with the call so far', () async {
    final worker = FakeWorker(
      turns: const [
        ScriptedTurn('Shoes on?'),
        ScriptedTurn('Good. Keys, door, car.'),
      ],
    );
    final call = session(worker);
    await call.start();
    await call.send('yes, shoes on');
    expect(worker.requests.last['messages'], [
      {'role': 'handler', 'text': 'Shoes on?'},
      {'role': 'agent', 'text': 'yes, shoes on'},
    ]);
    expect(call.state.lines.last.text, 'Good. Keys, door, car.');
    expect(call.lastHandlerLine, 'Good. Keys, door, car.');
  });

  test('ends complete with the mission when capture files it', () async {
    final worker = FakeWorker(
      turns: const [ScriptedTurn("Mum. What's the job?"), filedTurn],
    );
    final call = session(worker, stage: 'capture');
    await call.start();
    expect(worker.requests.single['recent_titles'], ['COPPER FINCH']);
    expect(worker.requests.single.containsKey('mission'), isFalse);
    await call.send('Pick up Maya at four');
    expect(call.state.phase, CallPhase.complete);
    expect((call.state.result as TurnMission).mission.title, 'SILVER KITE');
    expect(call.state.canSpeak, isFalse);
    await call.send('hello?');
    expect(worker.requests, hasLength(2));
  });

  test(
    'a check-in that hears it is done carries on as the final call',
    () async {
      final worker = FakeWorker(
        turns: [
          const ScriptedTurn('Status?'),
          ScriptedTurn('Noted.', event: endCallEvent('done')),
          ScriptedTurn(
            'Silver Kite, closed.',
            event: closeEvent('success', 'Tidy.'),
          ),
        ],
      );
      final call = session(worker);
      await call.start();
      await call.send("Got her, she's in the car");
      expect((call.state.result as TurnEndCall).outcome, 'done');
      await call.closeOut();
      expect(worker.requests.last['stage'], 'final');
      expect(worker.requests.last['known_outcome'], 'success');
      expect((call.state.result as TurnClose).debrief, 'Tidy.');
      expect(call.lastHandlerLine, 'Silver Kite, closed.');
    },
  );

  test('asks the handler to check in when she goes quiet', () async {
    final worker = FakeWorker(
      turns: const [ScriptedTurn('Status?'), ScriptedTurn('Still with me?')],
    );
    final call = session(worker);
    await call.start();
    await call.checkIn();
    expect(worker.requests.last['silent'], isTrue);
  });

  test('a failed turn can be retried', () async {
    final worker = FakeWorker(
      turns: const [ScriptedTurn('', status: 429), ScriptedTurn('Back.')],
    );
    final call = session(worker);
    await call.start();
    expect(call.state.phase, CallPhase.failed);
    expect(call.state.error?.code, 'rate_limited');
    await call.send('hello?');
    expect(call.state.phase, CallPhase.waiting);
  });
}
