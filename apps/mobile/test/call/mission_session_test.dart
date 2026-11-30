import 'package:flutter_test/flutter_test.dart';
import 'package:day21/call/mission_session.dart';

import '../support/fake_api.dart';
import '../support/fixtures.dart';

MissionSession session(FakeWorker worker) => MissionSession(
  api: worker.api,
  mission: maya(),
  rung: 'final_call',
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
    expect(worker.requests.single['rung'], 'final_call');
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

  test('ends complete when the handler files the mission', () async {
    final worker = FakeWorker(
      turns: const [
        ScriptedTurn('Status?'),
        ScriptedTurn('Touchdown. Filed.', complete: true),
      ],
    );
    final call = session(worker);
    await call.start();
    await call.send("Got her, she's in the car");
    expect(call.state.phase, CallPhase.complete);
    expect(call.state.canSpeak, isFalse);
    await call.send('hello?');
    expect(worker.requests, hasLength(2));
  });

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
