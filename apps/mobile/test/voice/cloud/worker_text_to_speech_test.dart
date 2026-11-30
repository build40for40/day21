import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:day21/voice/cloud/worker_text_to_speech.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _base = Uri.parse('https://build40for40.com/day21/api/v1');

WorkerTextToSpeech _speech(
  MockClientHandler handler, {
  Duration timeout = const Duration(seconds: 8),
}) => WorkerTextToSpeech(
  base: _base,
  handler: 'spy',
  installId: () => 'fake-install-0001',
  client: MockClient(handler),
  timeout: timeout,
);

Uint8List _pcm(List<int> samples) {
  final data = ByteData(samples.length * 2);
  for (final (i, sample) in samples.indexed) {
    data.setInt16(i * 2, sample, Endian.little);
  }
  return data.buffer.asUint8List();
}

void main() {
  test(
    'asks the Worker for the handler and turns its PCM into audio',
    () async {
      late http.Request sent;
      final speech = _speech((request) async {
        sent = request;
        return http.Response.bytes(
          _pcm([0, 16384, -32768, 32767]),
          200,
          headers: {'x-sample-rate': '22050'},
        );
      });

      final chunk = await speech.synthesize("Agent. It's time.");

      expect(sent.method, 'POST');
      expect(sent.url.path, '/day21/api/v1/speech');
      expect(sent.headers['X-Install-Id'], 'fake-install-0001');
      expect(jsonDecode(sent.body), {
        'handler': 'spy',
        'text': "Agent. It's time.",
      });
      expect(chunk.sampleRate, 22050);
      expect(chunk.samples, [0, 0.5, -1, closeTo(1, 0.0001)]);
    },
  );

  test('assumes 24 kHz without the header and drops a stray byte', () async {
    final speech = _speech(
      (_) async => http.Response.bytes([
        ..._pcm([8192]),
        7,
      ], 200),
    );

    final chunk = await speech.synthesize('Hello.');

    expect(chunk.sampleRate, 24000);
    expect(chunk.samples, [0.25]);
  });

  test('throws the Worker\'s error code so the caller can fall back', () async {
    final offline = _speech(
      (_) async => http.Response('{"error":"speech_offline"}', 503),
    );
    await expectLater(
      offline.synthesize('Hello.'),
      throwsA(
        isA<WorkerSpeechException>()
            .having((e) => e.code, 'code', 'speech_offline')
            .having((e) => e.status, 'status', 503),
      ),
    );

    final garbled = _speech((_) async => http.Response('<html>', 502));
    await expectLater(
      garbled.synthesize('Hello.'),
      throwsA(
        isA<WorkerSpeechException>().having((e) => e.code, 'code', 'http_502'),
      ),
    );
  });

  test('throws on no audio, no network and a slow Worker', () async {
    final empty = _speech((_) async => http.Response.bytes([], 200));
    await expectLater(
      empty.synthesize('Hello.'),
      throwsA(
        isA<WorkerSpeechException>().having((e) => e.code, 'code', 'empty'),
      ),
    );

    final down = _speech((_) async => throw http.ClientException('offline'));
    await expectLater(
      down.synthesize('Hello.'),
      throwsA(
        isA<WorkerSpeechException>().having((e) => e.code, 'code', 'network'),
      ),
    );

    final slow = _speech(
      (_) => Completer<http.Response>().future,
      timeout: const Duration(milliseconds: 10),
    );
    await expectLater(
      slow.synthesize('Hello.'),
      throwsA(
        isA<WorkerSpeechException>().having((e) => e.code, 'code', 'network'),
      ),
    );
  });

  test('never sends a line longer than the Worker allows', () async {
    var calls = 0;
    final speech = _speech((_) async {
      calls++;
      return http.Response.bytes(_pcm([1]), 200);
    });

    await expectLater(
      speech.synthesize('a' * (WorkerTextToSpeech.maxChars + 1)),
      throwsA(
        isA<WorkerSpeechException>().having((e) => e.code, 'code', 'too_long'),
      ),
    );
    expect(calls, 0);
  });
}
