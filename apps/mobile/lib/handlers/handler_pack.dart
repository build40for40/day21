import 'package:flutter/painting.dart';

/// How a handler sounds through the phone's text to speech.
class HandlerVoice {
  const HandlerVoice({
    this.language = 'en-GB',
    this.rate = 0.5,
    this.pitch = 1.0,
  });

  final String language;

  /// flutter_tts's scale, where 0.5 is each platform's normal pace.
  final double rate;

  /// 1.0 is the voice's own pitch.
  final double pitch;
}

/// What a handler says in notifications, from cool to hot. Lines can use
/// `{codename}`, `{objective}` and `{time}` (the last safe moment, UK time).
class HandlerLines {
  const HandlerLines({
    required this.checkIn,
    required this.slot,
    required this.nudges,
    required this.finalCall,
    required this.callBack,
    required this.debrief,
    required this.standDown,
  });

  /// "When can you slot this in?"
  final String checkIn;

  /// Fires at the slot she picked.
  final String slot;

  /// Hotter with each one. The last repeats if there are more nudges.
  final List<String> nudges;

  /// The final mission call: a full screen alert.
  final String finalCall;

  /// After she hung up before it was done.
  final String callBack;

  /// For the mission report when the handler had nothing to say.
  final String debrief;

  /// When she stands down. No shame.
  final String standDown;
}

/// One genre pack: an original handler with a voice, a look and lines.
class HandlerPack {
  const HandlerPack({
    required this.id,
    required this.name,
    required this.genre,
    required this.tagline,
    required this.agentName,
    required this.callLabel,
    required this.color,
    required this.voice,
    required this.lines,
  });

  /// Matches a persona in the Worker's `src/prompts/personas.ts`.
  final String id;
  final String name;
  final String genre;
  final String tagline;

  /// What the handler calls her.
  final String agentName;

  /// Shown on the incoming call screen, like a caller id.
  final String callLabel;
  final Color color;
  final HandlerVoice voice;
  final HandlerLines lines;
}

/// [line] with its `{placeholders}` filled in.
String fillLine(
  String line, {
  required String codename,
  required String objective,
  required String time,
}) => line
    .replaceAll('{codename}', codename)
    .replaceAll('{objective}', objective)
    .replaceAll('{time}', time);
