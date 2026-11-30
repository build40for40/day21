import '../api/api_client.dart';
import '../mission/mission.dart';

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
    this.result,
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

  /// How the call ended, once the handler has used its stage's tool: a
  /// [TurnMission], [TurnEndCall] or [TurnClose].
  final TurnEvent? result;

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
    TurnEvent? result,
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
    result: result ?? this.result,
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

/// The handler used its stage's tool, such as `file_mission`.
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

/// What a call is about, whichever provider carries it.
class CallSetup {
  const CallSetup({
    required this.handlerId,
    required this.stage,
    this.mission,
    this.recentTitles = const [],
    this.firstCall = false,
    this.userCalled = false,
    this.purpose = '',
    this.knownSuccess = false,
    this.typed = false,
  });

  final String handlerId;

  /// `capture`, `check_in` or `final`.
  final String stage;

  /// The open mission. Null while it's being captured.
  final Mission? mission;

  /// Capture: titles of their last few missions, so this one is fresh.
  final List<String> recentTitles;

  /// Capture: they have never briefed a mission before.
  final bool firstCall;

  /// They rang the handler, rather than answering a booked call.
  final bool userCalled;

  /// Why the handler booked this check-in.
  final String purpose;

  /// Final: they've already said it's done.
  final bool knownSuccess;

  /// The call is typed instead of spoken.
  final bool typed;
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

  /// The stage the call is at now. A check-in that hears it's done moves
  /// on to `final` through [closeOut].
  String get stage;

  /// Tells the handler it's done. False if the handler couldn't be reached,
  /// so the caller closes the mission itself.
  Future<bool> reportDone();

  /// The check-in heard it's done: carries on as the final stage, where the
  /// handler gives the closing script. False if that call couldn't start.
  Future<bool> closeOut();

  /// Completes once the handler's last words have been heard or read.
  Future<void> finishSpeaking();

  /// The handler's last full line, for the debrief.
  String? get lastAssistantLine;

  Future<void> dispose();
}
