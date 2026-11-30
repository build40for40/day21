import 'dart:async';

import 'package:flutter/foundation.dart';

import 'audio_io.dart';
import 'text_to_speech.dart';

/// Speaks with [primary] and drops to [fallback] whenever it errors or takes
/// longer than [timeout], so the call never goes silent. After
/// [maxFailures] misses in a row it stops asking [primary] at all.
class FallbackTextToSpeech implements TextToSpeech {
  FallbackTextToSpeech({
    required this.primary,
    required this.fallback,
    this.timeout = const Duration(milliseconds: 2500),
    this.maxFailures = 3,
  });

  final TextToSpeech primary;
  final TextToSpeech fallback;
  final Duration timeout;
  final int maxFailures;

  var _failures = 0;

  /// Whether [primary] has been given up on.
  bool get usingFallback => _failures >= maxFailures;

  @override
  Future<void> init() async {
    try {
      await primary.init();
    } on Object catch (e) {
      debugPrint('Handler voice unavailable, using the fallback: $e');
      _failures = maxFailures;
    }
    await fallback.init();
  }

  @override
  Future<AudioChunk> synthesize(String text) async {
    if (!usingFallback) {
      try {
        final chunk = await primary.synthesize(text).timeout(timeout);
        _failures = 0;
        return chunk;
      } on Object catch (e) {
        _failures++;
        debugPrint('Handler voice missed a line ($_failures): $e');
      }
    }
    return fallback.synthesize(text);
  }

  @override
  Future<void> dispose() async {
    await primary.dispose();
    await fallback.dispose();
  }
}
