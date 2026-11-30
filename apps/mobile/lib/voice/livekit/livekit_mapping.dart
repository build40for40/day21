import 'package:livekit_client/livekit_client.dart' as lk;

import '../../api/api_client.dart';
import '../voice_service.dart';

/// The agent sets this attribute on itself when the handler files the mission.
const missionAttribute = 'day21.mission';
const missionAccomplished = 'accomplished';

AssistantActivity assistantFrom(lk.AgentState? state) => switch (state) {
  lk.AgentState.listening => AssistantActivity.listening,
  lk.AgentState.thinking => AssistantActivity.thinking,
  lk.AgentState.speaking => AssistantActivity.speaking,
  _ => AssistantActivity.idle,
};

/// The transcript as call lines, oldest first. LiveKit updates a message in
/// place while it's being spoken, so the last line may still be growing.
List<CallLine> linesFrom(Iterable<lk.ReceivedMessage> messages) => [
  for (final message in messages)
    if (message.content.text.trim().isNotEmpty)
      message.content is lk.AgentTranscript
          ? CallLine.handler(message.content.text.trim())
          : CallLine.agent(message.content.text.trim()),
];

VoiceConnection connectionFrom({
  required lk.ConnectionState room,
  required bool agentConnected,
  required bool agentFailed,
  required bool sessionFailed,
  required bool wasConnected,
  required bool hungUp,
}) {
  if (hungUp) return VoiceConnection.ended;
  if (sessionFailed || agentFailed) return VoiceConnection.failed;
  return switch (room) {
    lk.ConnectionState.reconnecting => VoiceConnection.reconnecting,
    lk.ConnectionState.connected =>
      agentConnected ? VoiceConnection.connected : VoiceConnection.connecting,
    lk.ConnectionState.connecting => VoiceConnection.connecting,
    lk.ConnectionState.disconnected =>
      wasConnected ? VoiceConnection.failed : VoiceConnection.connecting,
  };
}
