import '../api/api_client.dart';

enum VoiceConnection {
  idle,
  connecting,
  connected,

  /// The line dropped and is being picked back up.
  reconnecting,

  /// The line couldn't be opened or was lost. [VoiceSnapshot.error] says why.
  failed,
  ended,
}

enum AssistantActivity {
  idle,

  /// Waiting for them.
  listening,

  /// Their words are with the handler, who hasn't started speaking.
  thinking,
  speaking,
}

/// Everything a call screen needs to draw one moment of a call, whichever
/// provider is carrying it.
class VoiceSnapshot {
  const VoiceSnapshot({
    this.connection = VoiceConnection.idle,
    this.assistant = AssistantActivity.idle,
    this.userSpeaking = false,
    this.handsFree = false,
    this.micTrouble = false,
    this.muted = false,
    this.lines = const [],
    this.reply = '',
    this.partial = '',
    this.complete = false,
    this.error,
  });

  final VoiceConnection connection;
  final AssistantActivity assistant;
  final bool userSpeaking;

  /// Whether the call is spoken. False means it runs as text.
  final bool handsFree;

  /// The mic couldn't be opened, so they type instead.
  final bool micTrouble;
  final bool muted;

  /// Everything said so far, oldest first, not counting [reply].
  final List<CallLine> lines;

  /// The handler's line as it streams in.
  final String reply;

  /// What they're saying right now, from providers that report it.
  final String partial;

  /// The handler filed the mission as done.
  final bool complete;

  /// Something to show them, in the app's voice.
  final String? error;

  bool get canType => !handsFree || micTrouble;

  VoiceSnapshot copyWith({
    VoiceConnection? connection,
    AssistantActivity? assistant,
    bool? userSpeaking,
    bool? handsFree,
    bool? micTrouble,
    bool? muted,
    List<CallLine>? lines,
    String? reply,
    String? partial,
    bool? complete,
    String? error,
  }) => VoiceSnapshot(
    connection: connection ?? this.connection,
    assistant: assistant ?? this.assistant,
    userSpeaking: userSpeaking ?? this.userSpeaking,
    handsFree: handsFree ?? this.handsFree,
    micTrouble: micTrouble ?? this.micTrouble,
    muted: muted ?? this.muted,
    lines: lines ?? this.lines,
    reply: reply ?? this.reply,
    partial: partial ?? this.partial,
    complete: complete ?? this.complete,
    error: error ?? this.error,
  );
}

/// How loud each side is right now, from 0 to 1, for visualisers.
class VoiceLevels {
  const VoiceLevels({this.user = 0, this.assistant = 0});

  final double user;
  final double assistant;
}

sealed class VoiceEvent {
  const VoiceEvent();
}

/// The handler called a tool, such as `mission_accomplished`.
class ToolCalled extends VoiceEvent {
  const ToolCalled(this.name);

  final String name;
}

/// The handler was cut off mid sentence.
class AssistantInterrupted extends VoiceEvent {
  const AssistantInterrupted();
}

class VoiceReconnected extends VoiceEvent {
  const VoiceReconnected();
}

class VoiceFailed extends VoiceEvent {
  const VoiceFailed(this.message);

  final String message;
}

/// One live call with the handler. The call screen talks only to this, so the
/// provider behind it (the Worker's turn by turn pipeline, LiveKit, or
/// whatever comes next) can change without the screen knowing.
abstract interface class VoiceService {
  /// A short name for logs and benchmarks, such as `worker` or `livekit`.
  String get provider;

  VoiceSnapshot get state;

  /// Every change to [state], starting after the current one.
  Stream<VoiceSnapshot> get states;

  Stream<VoiceLevels> get levels;

  Stream<VoiceEvent> get events;

  /// Opens the line. The handler speaks first. Failures land in [state].
  Future<void> connect();

  Future<void> disconnect();

  Future<void> setMuted(bool muted);

  /// Sends typed words in place of speech.
  Future<void> sendText(String text);

  /// Stops the handler mid sentence.
  Future<void> interrupt();

  /// Tells the handler it's done and waits for it to file the mission.
  /// False if the handler couldn't be reached, so the caller files it.
  Future<bool> reportDone();

  /// The handler's last full line, for the debrief.
  String? get lastAssistantLine;

  Future<void> dispose();
}
