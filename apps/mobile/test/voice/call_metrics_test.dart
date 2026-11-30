import 'package:day21/voice/call_metrics.dart';
import 'package:day21/voice/voice_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  var now = DateTime.utc(2026, 11, 30, 15);
  void tick(int ms) => now = now.add(Duration(milliseconds: ms));

  const connected = VoiceSnapshot(connection: VoiceConnection.connected);
  const speaking = VoiceSnapshot(
    connection: VoiceConnection.connected,
    assistant: AssistantActivity.speaking,
  );
  const userTalking = VoiceSnapshot(
    connection: VoiceConnection.connected,
    assistant: AssistantActivity.listening,
    userSpeaking: true,
  );
  const thinking = VoiceSnapshot(
    connection: VoiceConnection.connected,
    assistant: AssistantActivity.thinking,
  );

  test('times the connection, the replies and being talked over', () {
    final metrics = CallMetrics(provider: 'livekit', clock: () => now)..start();
    metrics.record(const VoiceSnapshot(connection: VoiceConnection.connecting));
    tick(800);
    metrics.record(connected);
    tick(400);
    metrics.record(speaking);
    tick(2000);
    metrics.record(connected);

    tick(1000);
    metrics.record(userTalking);
    tick(1500);
    metrics.record(thinking);
    tick(450);
    metrics.record(speaking);

    tick(700);
    metrics.record(
      const VoiceSnapshot(
        connection: VoiceConnection.connected,
        assistant: AssistantActivity.speaking,
        userSpeaking: true,
      ),
    );
    tick(120);
    metrics.record(userTalking);

    expect(metrics.connect, const Duration(milliseconds: 800));
    expect(metrics.firstAudio, const Duration(milliseconds: 1200));
    expect(metrics.responses, [const Duration(milliseconds: 450)]);
    expect(metrics.interruptions, [const Duration(milliseconds: 120)]);
    expect(metrics.summary(), containsPair('provider', 'livekit'));
    expect(metrics.summary()['response_ms'], {
      'count': 1,
      'p50': 450,
      'p95': 450,
    });
  });

  test('counts dropped lines and failures once each', () {
    final metrics = CallMetrics(provider: 'livekit', clock: () => now)..start();
    metrics.record(connected);
    for (final connection in [
      VoiceConnection.reconnecting,
      VoiceConnection.reconnecting,
      VoiceConnection.connected,
      VoiceConnection.failed,
    ]) {
      metrics.record(VoiceSnapshot(connection: connection));
    }
    expect(metrics.reconnections, 1);
    expect(metrics.errors, 1);
  });

  test('percentiles are gaps that were really measured', () {
    final samples = [
      for (final ms in [900, 100, 300, 200, 400]) Duration(milliseconds: ms),
    ];
    expect(percentile(samples, 0.5), 300);
    expect(percentile(samples, 0.95), 900);
    expect(percentile(const [], 0.5), 0);
  });
}
