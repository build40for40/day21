import '../call/mission_session.dart';
import '../handlers/handler.dart';
import 'audio_io.dart';
import 'platform_audio_io.dart';
import 'sounds.dart';
import 'text_to_speech.dart';
import 'voice_loop.dart';

/// The handler's mouth on a Worker call: the phone's speaker, the handler's
/// character voice from the Worker, and the line's sound effects. The phone
/// never recognises speech or speaks in its own voice, so this call only
/// speaks and they reply by typing. A call that listens goes through
/// LiveKit.
class Voice {
  Voice({required this.audio, required this.textToSpeechFor, this.sounds});

  factory Voice.speaker({
    required TextToSpeech Function(Handler handler) characterVoice,
  }) => Voice(
    audio: PlatformAudioIO(),
    textToSpeechFor: characterVoice,
    sounds: SoundBank(),
  );

  final AudioIO audio;

  /// A voice for each handler.
  final TextToSpeech Function(Handler handler) textToSpeechFor;

  /// The sound effects a handler can play on the line.
  final SoundBank? sounds;

  /// A loop that speaks [session]'s replies in [handler]'s voice.
  VoiceLoop loopFor(MissionSession session, Handler handler) => VoiceLoop(
    audio: audio,
    textToSpeech: textToSpeechFor(handler),
    session: session,
    sounds: sounds,
  );

  Future<void> dispose() => audio.dispose();
}
