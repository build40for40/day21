import 'package:day21/voice/voice_service.dart';
import 'package:day21/voice/worker_voice_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_api.dart';
import '../support/fixtures.dart';

WorkerVoiceService service(FakeWorker worker) => WorkerVoiceService(
  api: worker.api,
  mission: maya(),
  rung: 'final_call',
  clock: () => DateTime.utc(2026, 11, 30, 15, 31),
);

void main() {
  test(
    'without a voice it runs as text, and the handler speaks first',
    () async {
      final call = service(
        FakeWorker(turns: const [ScriptedTurn('Agent. Shoes on?')]),
      );
      final seen = <VoiceSnapshot>[];
      call.states.listen(seen.add);
      await call.connect();
      await pumpEventQueue();

      expect(call.provider, 'worker');
      expect(call.state.connection, VoiceConnection.connected);
      expect(call.state.handsFree, isFalse);
      expect(call.state.canType, isTrue);
      expect(call.state.lines.single.text, 'Agent. Shoes on?');
      expect(call.lastAssistantLine, 'Agent. Shoes on?');
      expect(
        seen.map((s) => s.assistant),
        containsAllInOrder([
          AssistantActivity.thinking,
          AssistantActivity.speaking,
          AssistantActivity.listening,
        ]),
      );
      await call.dispose();
    },
  );

  test('typed words go to the handler', () async {
    final worker = FakeWorker(
      turns: const [ScriptedTurn('Shoes on?'), ScriptedTurn('Good. Keys.')],
    );
    final call = service(worker);
    await call.connect();
    await call.sendText('yes');
    expect(call.state.lines.map((l) => l.text), [
      'Shoes on?',
      'yes',
      'Good. Keys.',
    ]);
    await call.dispose();
  });

  test(
    'reporting it done files the mission and raises the tool event',
    () async {
      final call = service(
        FakeWorker(
          turns: const [
            ScriptedTurn('Shoes on?'),
            ScriptedTurn('Outstanding, Agent.', complete: true),
          ],
        ),
      );
      final events = <VoiceEvent>[];
      call.events.listen(events.add);
      await call.connect();
      expect(await call.reportDone(), isTrue);
      await pumpEventQueue();
      expect(call.state.complete, isTrue);
      expect(
        events.whereType<ToolCalled>().single.name,
        'mission_accomplished',
      );
      await call.dispose();
    },
  );

  test('says so when HQ fails, and leaves filing to the caller', () async {
    final call = service(
      FakeWorker(
        turns: const [ScriptedTurn('Shoes on?'), ScriptedTurn('', status: 429)],
      ),
    );
    await call.connect();
    expect(await call.reportDone(), isFalse);
    expect(call.state.connection, VoiceConnection.failed);
    expect(call.state.error, isNotNull);
    await call.dispose();
  });
}
