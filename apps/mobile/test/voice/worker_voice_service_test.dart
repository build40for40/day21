import 'package:day21/api/api_client.dart';
import 'package:day21/handlers/handlers.dart';
import 'package:day21/voice/voice.dart';
import 'package:day21/voice/voice_service.dart';
import 'package:day21/voice/worker_voice_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_api.dart';
import '../support/fixtures.dart';
import 'voice_loop_test.dart' show FakeAudio, FakeMouth, FakeSounds;

WorkerVoiceService service(FakeWorker worker, {String stage = 'check_in'}) =>
    WorkerVoiceService(
      api: worker.api,
      setup: CallSetup(
        handlerId: 'mum',
        stage: stage,
        mission: stage == 'capture' ? null : maya(),
        purpose: 'Time to leave.',
      ),
      clock: () => DateTime.utc(2026, 11, 30, 15, 31),
    );

void main() {
  test(
    'without a voice it runs as text, and the handler speaks first',
    () async {
      final worker = FakeWorker(
        turns: const [ScriptedTurn('Agent. Shoes on?')],
      );
      final call = service(worker);
      final seen = <VoiceSnapshot>[];
      call.states.listen(seen.add);
      await call.connect();
      await pumpEventQueue();

      expect(call.provider, 'worker');
      expect(call.stage, 'check_in');
      expect(worker.requests.single['purpose'], 'Time to leave.');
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

  test('on a spoken call it secures the line first, tells the handler, keeps cues off the screen and leaves the mic closed', () async {
    final worker = FakeWorker(
      turns: const [ScriptedTurn('Back in an hour. Mum out. [[click]]')],
    );
    final audio = FakeAudio();
    final call = WorkerVoiceService(
      api: worker.api,
      setup: CallSetup(handlerId: 'mum', stage: 'check_in', mission: maya()),
      voice: Voice(
        audio: audio,
        textToSpeechFor: (_) => FakeMouth(),
        sounds: FakeSounds(),
      ),
      clock: () => DateTime.utc(2026, 11, 30, 15, 31),
    );
    await call.connect();
    await pumpEventQueue();

    expect(mum.ritual!.open, contains(worker.requests.single['ritual']));
    expect(audio.played.first, 160);
    expect(audio.played, contains('scrambler'.length));
    expect(call.state.lines.single.text, 'Back in an hour. Mum out.');
    expect(call.lastAssistantLine, 'Back in an hour. Mum out.');
    expect(audio.micOpened, isFalse);
    expect(call.state.handsFree, isFalse);
    expect(call.state.canType, isTrue);
    await call.dispose();
  });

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

  test("the handler's tool ends the call with a result and an event", () async {
    final call = service(
      FakeWorker(turns: const [filedTurn]),
      stage: 'capture',
    );
    final events = <VoiceEvent>[];
    call.events.listen(events.add);
    await call.connect();
    await pumpEventQueue();
    expect(call.state.result, isA<TurnMission>());
    expect(events.whereType<ToolCalled>().single.name, 'file_mission');
    await call.dispose();
  });

  test(
    'a check-in that hears it is done carries on as the final stage',
    () async {
      final call = service(
        FakeWorker(
          turns: [
            const ScriptedTurn('Shoes on?'),
            ScriptedTurn('Noted.', event: endCallEvent('done')),
            const ScriptedTurn(
              'Outstanding, Agent.',
              event: {
                'type': 'close',
                'outcome': 'success',
                'debrief': 'Early.',
              },
            ),
          ],
        ),
      );
      await call.connect();
      expect(await call.reportDone(), isTrue);
      expect((call.state.result as TurnEndCall).outcome, 'done');
      expect(await call.closeOut(), isTrue);
      expect(call.stage, 'final');
      expect((call.state.result as TurnClose).success, isTrue);
      await call.dispose();
    },
  );

  test('says so when HQ fails, and leaves closing to the caller', () async {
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
