import 'voice_service.dart';

/// Times one call from what the screen can see, the same way for every
/// provider, so two providers can be compared on the same phone.
class CallMetrics {
  CallMetrics({required this.provider, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final String provider;
  final DateTime Function() _clock;

  DateTime? _startedAt;
  DateTime? _userStoppedAt;
  DateTime? _bargedInAt;
  var _last = const VoiceSnapshot();

  /// From opening the line to it being up.
  Duration? connect;

  /// From opening the line to the handler's first word.
  Duration? firstAudio;

  /// Each gap between them going quiet and the handler starting to speak.
  final responses = <Duration>[];

  /// Each gap between them talking over the handler and the handler stopping.
  final interruptions = <Duration>[];
  var errors = 0;
  var reconnections = 0;

  void start() => _startedAt = _clock();

  void record(VoiceSnapshot next) {
    final now = _clock();
    final started = _startedAt;
    final wasSpeaking = _last.assistant == AssistantActivity.speaking;
    final speaking = next.assistant == AssistantActivity.speaking;

    if (started != null) {
      if (connect == null && next.connection == VoiceConnection.connected) {
        connect = now.difference(started);
      }
      if (firstAudio == null && speaking) firstAudio = now.difference(started);
    }
    if (next.connection != _last.connection) {
      if (next.connection == VoiceConnection.reconnecting) reconnections++;
      if (next.connection == VoiceConnection.failed) errors++;
    }

    if (next.userSpeaking && !_last.userSpeaking) {
      _userStoppedAt = null;
      if (wasSpeaking) _bargedInAt = now;
    }
    if (!next.userSpeaking && _last.userSpeaking) _userStoppedAt = now;

    if (speaking && !wasSpeaking) {
      final stopped = _userStoppedAt;
      if (stopped != null) responses.add(now.difference(stopped));
      _userStoppedAt = null;
    }
    if (!speaking && wasSpeaking) {
      final barged = _bargedInAt;
      if (barged != null) interruptions.add(now.difference(barged));
      _bargedInAt = null;
    }
    _last = next;
  }

  Map<String, Object?> summary() {
    final started = _startedAt;
    return {
      'provider': provider,
      'seconds': started == null ? 0 : _clock().difference(started).inSeconds,
      'connect_ms': connect?.inMilliseconds,
      'first_audio_ms': firstAudio?.inMilliseconds,
      'response_ms': _spread(responses),
      'interruption_ms': _spread(interruptions),
      'errors': errors,
      'reconnections': reconnections,
    };
  }
}

Map<String, int> _spread(List<Duration> samples) => {
  'count': samples.length,
  'p50': percentile(samples, 0.5),
  'p95': percentile(samples, 0.95),
};

/// Nearest rank, in milliseconds, so it's always a gap that was measured.
int percentile(List<Duration> samples, double p) {
  if (samples.isEmpty) return 0;
  final sorted = [for (final s in samples) s.inMilliseconds]..sort();
  final rank = (p * sorted.length).ceil().clamp(1, sorted.length);
  return sorted[rank - 1];
}
