import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../call/mission_session.dart';
import '../handlers/handler_pack.dart';
import 'audio_io.dart';
import 'local/platform_audio_io.dart';
import 'local/platform_text_to_speech.dart';
import 'local/sherpa_models.dart';
import 'local/sherpa_speech_to_text.dart';
import 'model_downloader.dart';
import 'speech_to_text.dart';
import 'text_to_speech.dart';
import 'voice_loop.dart';

/// Which speech engines the call uses. Only the on-device ones exist; a
/// cloud engine plugs in here without touching [VoiceLoop].
enum VoiceEngine { local }

class VoiceConfig {
  const VoiceConfig({
    this.engine = VoiceEngine.local,
    this.duplex = DuplexMode.half,
    this.lightModels = true,
  });

  /// Reads `--dart-define=DAY21_FULL_DUPLEX=true` and
  /// `--dart-define=DAY21_LIGHT_VOICE_MODELS=false`.
  factory VoiceConfig.fromEnvironment() => VoiceConfig(
    duplex: const bool.fromEnvironment('DAY21_FULL_DUPLEX')
        ? DuplexMode.full
        : DuplexMode.half,
    lightModels: const bool.fromEnvironment(
      'DAY21_LIGHT_VOICE_MODELS',
      defaultValue: true,
    ),
  );

  final VoiceEngine engine;
  final DuplexMode duplex;

  /// Moonshine tiny (30 MB) instead of base (111 MB). Tiny by default, so
  /// the earpiece downloads fast before the first mission call.
  final bool lightModels;
}

/// The handler's ears and mouth: the engines picked by [VoiceConfig], the
/// models they need, and a [VoiceLoop] for each call. Speech is recognised
/// on the phone; the handler speaks through the phone's own voice, tuned
/// per pack.
class Voice {
  Voice({
    required this.audio,
    required this.speechToText,
    required this.textToSpeechFor,
    this.settings = const VoiceLoopSettings(),
    this.models = const [],
    this.downloader,
  });

  /// The one place engines are chosen.
  factory Voice.fromConfig(VoiceConfig config, {http.Client? httpClient}) {
    switch (config.engine) {
      case VoiceEngine.local:
        final downloader = ModelDownloader(
          root: _modelRoot,
          httpClient: httpClient,
        );
        final stt = SherpaSpeechToText(
          models: downloader,
          recognizer: config.lightModels
              ? SherpaModels.moonshineTiny
              : SherpaModels.moonshineBase,
        );
        return Voice(
          audio: PlatformAudioIO(),
          speechToText: stt,
          textToSpeechFor: (voice) => PlatformTextToSpeech(
            language: voice.language,
            rate: voice.rate,
            pitch: voice.pitch,
          ),
          settings: VoiceLoopSettings(
            duplex: config.duplex,
            echoCancel: config.duplex == DuplexMode.full || Platform.isAndroid,
          ),
          models: stt.requiredModels,
          downloader: downloader,
        );
    }
  }

  final AudioIO audio;
  final SpeechToText speechToText;

  /// A voice for each handler.
  final TextToSpeech Function(HandlerVoice voice) textToSpeechFor;
  final VoiceLoopSettings settings;

  /// What has to be downloaded before the first [VoiceLoop.start].
  final List<VoiceModel> models;
  final ModelDownloader? downloader;

  int get downloadBytes => models.fold(0, (sum, m) => sum + m.bytes);

  /// Whether the models are all on the phone already.
  Future<bool> isReady() async =>
      downloader == null || await downloader!.allReady(models);

  /// Downloads the models with progress. Safe to call when they're there.
  Stream<DownloadProgress> prepare() =>
      downloader?.download(models) ??
      Stream.value(const DownloadProgress(received: 0, total: 0));

  /// A voice loop for [session] in [pack]'s voice. Start it once [isReady].
  VoiceLoop loopFor(MissionSession session, HandlerPack pack) => VoiceLoop(
    audio: audio,
    speechToText: speechToText,
    textToSpeech: textToSpeechFor(pack.voice),
    session: session,
    settings: settings,
  );

  Future<void> dispose() async {
    await audio.dispose();
    await speechToText.dispose();
  }
}

Future<Directory> _modelRoot() async {
  final base = Platform.isIOS
      ? await getApplicationCacheDirectory()
      : await getApplicationSupportDirectory();
  return Directory('${base.path}/voice-models');
}
