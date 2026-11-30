import 'package:day21/voice/livekit/livekit_mapping.dart';
import 'package:day21/voice/voice_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

lk.ReceivedMessage message(String id, lk.ReceivedMessageContent content) =>
    lk.ReceivedMessage(
      id: id,
      timestamp: DateTime.utc(2026, 11, 30, 15),
      content: content,
    );

VoiceConnection connection({
  lk.ConnectionState room = lk.ConnectionState.connected,
  bool agentConnected = true,
  bool agentFailed = false,
  bool sessionFailed = false,
  bool wasConnected = false,
  bool hungUp = false,
}) => connectionFrom(
  room: room,
  agentConnected: agentConnected,
  agentFailed: agentFailed,
  sessionFailed: sessionFailed,
  wasConnected: wasConnected,
  hungUp: hungUp,
);

void main() {
  test(
    'the transcript becomes call lines, spoken or typed, without sound cues',
    () {
      final lines = linesFrom([
        message('1', const lk.AgentTranscript(' Agent. Shoes on? ')),
        message('2', const lk.UserTranscript('yes')),
        message('3', const lk.UserInput('On my way')),
        message('4', const lk.AgentTranscript('  ')),
        message('5', const lk.AgentTranscript('Securing line. [[scrambler]] ')),
        message('6', const lk.AgentTranscript('[[click]]')),
        message('7', const lk.AgentTranscript('Mum out. [[cli')),
      ]);
      expect(lines.map((l) => (l.fromHandler, l.text)), [
        (true, 'Agent. Shoes on?'),
        (false, 'yes'),
        (false, 'On my way'),
        (true, 'Securing line.'),
        (true, 'Mum out.'),
      ]);
    },
  );

  test('the agent state becomes what the handler is doing', () {
    expect(assistantFrom(lk.AgentState.speaking), AssistantActivity.speaking);
    expect(assistantFrom(lk.AgentState.thinking), AssistantActivity.thinking);
    expect(assistantFrom(lk.AgentState.listening), AssistantActivity.listening);
    expect(assistantFrom(lk.AgentState.initializing), AssistantActivity.idle);
    expect(assistantFrom(null), AssistantActivity.idle);
  });

  test('the line is only up once the handler has joined', () {
    expect(connection(agentConnected: false), VoiceConnection.connecting);
    expect(connection(), VoiceConnection.connected);
    expect(
      connection(room: lk.ConnectionState.reconnecting),
      VoiceConnection.reconnecting,
    );
  });

  test('a lost line fails, and hanging up ends it', () {
    expect(
      connection(agentConnected: false, agentFailed: true),
      VoiceConnection.failed,
    );
    expect(connection(sessionFailed: true), VoiceConnection.failed);
    expect(
      connection(
        room: lk.ConnectionState.disconnected,
        agentConnected: false,
        wasConnected: true,
      ),
      VoiceConnection.failed,
    );
    expect(
      connection(room: lk.ConnectionState.disconnected, hungUp: true),
      VoiceConnection.ended,
    );
  });
}
