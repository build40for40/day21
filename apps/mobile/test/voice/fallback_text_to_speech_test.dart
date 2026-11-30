import 'dart:async';
import 'dart:typed_data';

import 'package:day21/voice/audio_io.dart';
import 'package:day21/voice/fallback_text_to_speech.dart';
import 'package:day21/voice/text_to_speech.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeTts implements TextToSpeech {
  FakeTts(this.sampleRate);

  final int sampleRate;
  final spoken = <String>[];
  var inits = 0;
  var disposed = false;
  Object? initError;

  /// What each call does instead of answering straight away.
  Future<void> Function(String text)? before;

  @override
  Future<void> init() async {
    inits++;
    if (initError case final error?) throw error;
  }

  @override
  Future<AudioChunk> synthesize(String text) async {
    await before?.call(text);
    spoken.add(text);
    return AudioChunk(Float32List(1), sampleRate);
  }

  @override
  Future<void> dispose() async => disposed = true;
}

const _cloudRate = 24000;
const _phoneRate = 16000;

void main() {
  late FakeTts cloud;
  late FakeTts phone;
  late FallbackTextToSpeech speech;

  setUp(() {
    cloud = FakeTts(_cloudRate);
    phone = FakeTts(_phoneRate);
    speech = FallbackTextToSpeech(
      primary: cloud,
      fallback: phone,
      timeout: const Duration(milliseconds: 20),
    );
  });

  test('speaks with the handler\'s voice while it works', () async {
    await speech.init();
    final chunk = await speech.synthesize('Hello.');

    expect(chunk.sampleRate, _cloudRate);
    expect(cloud.inits, 1);
    expect(phone.inits, 1);
    expect(phone.spoken, isEmpty);
  });

  test('drops to the phone\'s voice for a line that errors', () async {
    cloud.before = (text) async {
      if (text == 'Two.') throw StateError('503');
    };

    final rates = [
      for (final line in ['One.', 'Two.', 'Three.'])
        (await speech.synthesize(line)).sampleRate,
    ];

    expect(rates, [_cloudRate, _phoneRate, _cloudRate]);
    expect(phone.spoken, ['Two.']);
    expect(speech.usingFallback, isFalse);
  });

  test('drops to the phone\'s voice for a line that takes too long', () async {
    cloud.before = (_) => Completer<void>().future;

    final chunk = await speech.synthesize('Hello.');

    expect(chunk.sampleRate, _phoneRate);
    expect(phone.spoken, ['Hello.']);
  });

  test('stops asking after three misses in a row', () async {
    var asked = 0;
    cloud.before = (_) async {
      asked++;
      throw StateError('down');
    };

    for (var i = 0; i < 5; i++) {
      expect((await speech.synthesize('Line $i.')).sampleRate, _phoneRate);
    }

    expect(asked, 3);
    expect(speech.usingFallback, isTrue);
    expect(phone.spoken, hasLength(5));
  });

  test('a good line in between resets the count', () async {
    var fail = true;
    cloud.before = (_) async {
      if (fail) throw StateError('blip');
    };

    await speech.synthesize('One.');
    await speech.synthesize('Two.');
    fail = false;
    await speech.synthesize('Three.');
    fail = true;
    await speech.synthesize('Four.');
    await speech.synthesize('Five.');

    expect(speech.usingFallback, isFalse);
  });

  test(
    'uses the phone\'s voice from the start if the handler\'s won\'t load',
    () async {
      cloud.initError = StateError('no engine');

      await speech.init();
      final chunk = await speech.synthesize('Hello.');

      expect(chunk.sampleRate, _phoneRate);
      expect(cloud.spoken, isEmpty);
    },
  );

  test('disposes both voices', () async {
    await speech.dispose();

    expect(cloud.disposed, isTrue);
    expect(phone.disposed, isTrue);
  });
}
