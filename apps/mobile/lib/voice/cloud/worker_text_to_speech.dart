import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../audio_io.dart';
import '../text_to_speech.dart';

/// A handler's own voice, rendered by the Worker's `/speech` route one
/// sentence at a time. The Worker picks the voice from [handler] and holds
/// the speech key, so nothing secret is on the phone.
class WorkerTextToSpeech implements TextToSpeech {
  WorkerTextToSpeech({
    required this.base,
    required this.handler,
    required this.installId,
    http.Client? client,
    this.timeout = const Duration(seconds: 8),
  }) : _http = client ?? http.Client(),
       _ownsClient = client == null;

  /// The Worker's cap on one request.
  static const maxChars = 300;

  final Uri base;

  /// A handler id from `assets/handler_voices.json`, such as `spy`.
  final String handler;
  final String Function() installId;
  final Duration timeout;
  final http.Client _http;
  final bool _ownsClient;

  @override
  Future<void> init() async {}

  @override
  Future<AudioChunk> synthesize(String text) async {
    if (text.length > maxChars) throw const WorkerSpeechException('too_long');
    final http.Response response;
    try {
      response = await _http
          .post(
            Uri.parse('$base/speech'),
            headers: {
              'Content-Type': 'application/json',
              'X-Install-Id': installId(),
            },
            body: jsonEncode({'handler': handler, 'text': text}),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const WorkerSpeechException('network');
    } on http.ClientException {
      throw const WorkerSpeechException('network');
    }
    if (response.statusCode != 200) {
      throw WorkerSpeechException(
        _errorCode(response.body) ?? 'http_${response.statusCode}',
        status: response.statusCode,
      );
    }
    final chunk = decodePcm16(
      response.bodyBytes,
      int.tryParse(response.headers['x-sample-rate'] ?? '') ?? 24000,
    );
    if (chunk.samples.isEmpty) throw const WorkerSpeechException('empty');
    return chunk;
  }

  @override
  Future<void> dispose() async {
    if (_ownsClient) _http.close();
  }
}

/// Why the Worker couldn't speak: `speech_offline`, `rate_limited`,
/// `daily_cap`, `speech_unreachable`, `network` and so on.
class WorkerSpeechException implements Exception {
  const WorkerSpeechException(this.code, {this.status});

  final String code;
  final int? status;

  @override
  String toString() => 'WorkerSpeechException($code, $status)';
}

String? _errorCode(String body) {
  try {
    final decoded = jsonDecode(body);
    return decoded is Map<String, Object?> ? decoded['error'] as String? : null;
  } on Object {
    return null;
  }
}

/// Raw 16-bit signed little-endian mono PCM as floats. A trailing odd byte
/// is dropped.
AudioChunk decodePcm16(Uint8List bytes, int sampleRate) {
  final data = ByteData.sublistView(bytes);
  final samples = Float32List(bytes.length ~/ 2);
  for (var i = 0; i < samples.length; i++) {
    samples[i] = data.getInt16(i * 2, Endian.little) / 32768;
  }
  return AudioChunk(samples, sampleRate);
}
