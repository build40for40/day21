import 'package:livekit_client/livekit_client.dart' as lk;

import '../../api/api_client.dart';
import '../sounds.dart';
import '../voice_service.dart';

/// The agent calls this on the phone with `{name, input}` each time the
/// handler uses its stage's tool.
const toolRpc = 'day21.tool';

/// Tells the agent the tool's input needs fixing, so the handler tries again.
const toolInvalidCode = 2422;

/// Tells the agent the phone couldn't take the tool call just now.
const toolFailedCode = 2500;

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
    if (message.content is lk.AgentTranscript)
      ?_handlerLine(message.content.text)
    else if (message.content.text.trim().isNotEmpty)
      CallLine.agent(message.content.text.trim()),
];

CallLine? _handlerLine(String text) {
  final shown = stripCues(text);
  return shown.isEmpty ? null : CallLine.handler(shown);
}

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
