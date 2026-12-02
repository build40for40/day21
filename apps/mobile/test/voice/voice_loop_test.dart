import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:day21/call/mission_session.dart';
import 'package:day21/voice/audio_io.dart';
import 'package:day21/voice/sounds.dart';
import 'package:day21/voice/speech_to_text.dart';
import 'package:day21/voice/text_to_speech.dart';
import 'package:day21/voice/voice_loop.dart';

import '../support/fake_api.dart';
import '../support/fixtures.dart';

class FakeAudio implements AudioIO {
  final played = <int>[];
  final mic = StreamController<Float32List>.broadcast();
  var micOpened = false;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<Stream<Float32List>> startCapture({
    required int sampleRate,
    required bool echoCancel,
  }) async {
    micOpened = true;
    return mic.stream;
  }

  @override
  Future<void> stopCapture() async {}

  @override
  Future<void> play(AudioChunk chunk) async => played.add(chunk.samples.length);

  @override
  Future<void> stopPlayback() async {}

  @override
  Future<void> dispose() async {}
}

/// Takes a while over each sentence, like a real speaker.
class SlowAudio extends FakeAudio {
  @override
  Future<void> play(AudioChunk chunk) async {
    await Future<void>.delayed(const Duration(milliseconds: 30));
    played.add(chunk.samples.length);
  }
}

class FakeEars implements SpeechToText {
  final _events = StreamController<SpeechEvent>.broadcast();

  void say(String text) {
    _events.add(const SpeechStarted());
    _events.add(FinalTranscript(text));
  }

  @override
  int get sampleRate => 16000;

  @override
  Future<void> init() async {}

  @override
  Stream<SpeechEvent> get events => _events.stream;

  @override
  void accept(Float32List samples) {}

  @override
  void reset() {}

  @override
  Future<void> dispose() => _events.close();
}

class FakeMouth implements TextToSpeech {
  final spoken = <String>[];

  @override
  Future<void> init() async {}

  @override
  Future<AudioChunk> synthesize(String text) async {
    spoken.add(text);
    return AudioChunk(Float32List(160), 16000);
  }

  @override
  Future<void> dispose() async {}
}

/// Each sound is as many samples as its name has letters, to tell them apart.
class FakeSounds extends SoundBank {
  @override
  Future<AudioChunk?> load(String id) async =>
      AudioChunk(Float32List(id.length), 24000);
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  test(
    'speaks the handler sentence by sentence and sends what she says',
    () async {
      final worker = FakeWorker(
        turns: const [
          ScriptedTurn('Agent. Shoes on?'),
          ScriptedTurn('Good. Out the door.'),
        ],
      );
      final session = MissionSession(
        api: worker.api,
        handlerId: 'mum',
        stage: 'check_in',
        mission: maya(),
      );
      final audio = FakeAudio();
      final ears = FakeEars();
      final mouth = FakeMouth();
      final loop = VoiceLoop(
        audio: audio,
        speechToText: ears,
        textToSpeech: mouth,
        session: session,
        settings: const VoiceLoopSettings(echoTail: Duration.zero),
      );
      await loop.start();
      await session.start();
      await settle();
      expect(mouth.spoken, ['Agent.', 'Shoes on?']);
      expect(loop.state.status, VoiceStatus.listening);

      ears.say('yes they are on');
      await settle();
      expect(worker.requests.last['messages'], [
        {'role': 'handler', 'text': 'Agent. Shoes on?'},
        {'role': 'agent', 'text': 'yes they are on'},
      ]);
      expect(mouth.spoken.last, 'Out the door.');
      await loop.dispose();
      await session.dispose();
    },
  );

  test(
    'finishSpeaking waits for every sentence of a long line to play',
    () async {
      final worker = FakeWorker(
        turns: const [ScriptedTurn('One. Two. Three. Four. Mum out.')],
      );
      final session = MissionSession(
        api: worker.api,
        handlerId: 'mum',
        stage: 'capture',
      );
      final audio = SlowAudio();
      final loop = VoiceLoop(
        audio: audio,
        speechToText: FakeEars(),
        textToSpeech: FakeMouth(),
        session: session,
        settings: const VoiceLoopSettings(echoTail: Duration.zero),
      );
      await loop.start();
      await session.start();
      await settle();
      expect(audio.played.length, lessThan(5));
      await loop.finishSpeaking();
      expect(audio.played, hasLength(5));
      await loop.finishSpeaking();
      await loop.dispose();
      await session.dispose();
    },
  );

  test(
    'plays the ritual before the handler, and each sound cue where it falls',
    () async {
      final worker = FakeWorker(
        turns: const [
          ScriptedTurn('Hold the line. [[scrambler]] Agent, this is Mum.'),
        ],
      );
      final session = MissionSession(
        api: worker.api,
        handlerId: 'mum',
        stage: 'capture',
      );
      final audio = FakeAudio();
      final mouth = FakeMouth();
      final loop = VoiceLoop(
        audio: audio,
        speechToText: FakeEars(),
        textToSpeech: mouth,
        session: session,
        settings: const VoiceLoopSettings(echoTail: Duration.zero),
        sounds: FakeSounds(),
      );
      await loop.start();
      loop.announce('[[click]]');
      await session.start();
      await settle();
      await loop.finishSpeaking();
      expect(mouth.spoken, ['Hold the line.', 'Agent, this is Mum.']);
      expect(audio.played, ['click'.length, 160, 'scrambler'.length, 160]);
      await loop.dispose();
      await session.dispose();
    },
  );

  test('knows a stop word', () {
    expect(isStopCommand('Hold on!'), isTrue);
    expect(isStopCommand('okay wait'), isTrue);
    expect(isStopCommand("I'm at the pump"), isFalse);
  });
}
