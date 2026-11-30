import 'dart:async';

import 'package:flutter/material.dart';

import 'api/api_client.dart';
import 'config.dart';
import 'escalation/alerts.dart';
import 'escalation/escalation.dart';
import 'handlers/handlers.dart';
import 'mission/mission_store.dart';
import 'mission/uk_time.dart';
import 'services.dart';
import 'ui/call_screen.dart';
import 'ui/debrief_screen.dart';
import 'ui/handler_picker_screen.dart';
import 'ui/mission_screen.dart';
import 'ui/ready_screen.dart';
import 'ui/theme.dart';
import 'voice/cloud/worker_text_to_speech.dart';
import 'voice/fallback_text_to_speech.dart';
import 'voice/livekit/livekit_voice_service.dart';
import 'voice/voice.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  initUkTime();
  final store = MissionStore(AppJsonFile());
  await store.load();
  final escalation = LocalEscalation();
  await escalation.init();
  final api = ApiClient(base: apiBase, installId: () => store.installId);
  final services = Services(
    store: store,
    api: api,
    escalation: escalation,
    voice: Voice.fromConfig(
      VoiceConfig.fromEnvironment(),
      characterVoice: (handler, fallback) => FallbackTextToSpeech(
        primary: WorkerTextToSpeech(
          base: apiBase,
          handler: handler.id,
          installId: () => store.installId,
        ),
        fallback: fallback,
      ),
    ),
    callFactory: voiceProvider == 'livekit'
        ? (setup, clock) => LiveKitVoiceService(
            api: api,
            setup: setup,
            clock: clock,
            stack: voiceStack.isEmpty ? null : voiceStack,
          )
        : null,
  );
  runApp(Day21App(controller: MissionController(services)));
}

class Day21App extends StatefulWidget {
  const Day21App({super.key, required this.controller});

  final MissionController controller;

  @override
  State<Day21App> createState() => _Day21AppState();
}

class _Day21AppState extends State<Day21App> {
  StreamSubscription<AlertPayload>? _taps;

  MissionController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    final escalation = _c.services.escalation;
    _taps = escalation.taps.listen(_onTap);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final launch = await escalation.launchTap();
      if (launch != null) _onTap(launch);
    });
  }

  @override
  void dispose() {
    unawaited(_taps?.cancel());
    super.dispose();
  }

  /// A tapped alarm is the handler ringing: it opens the call for that
  /// stage, or the closing call if the final window has opened since.
  void _onTap(AlertPayload tap) {
    final mission = _c.mission;
    final navigator = _c.navigatorKey.currentState;
    if (mission == null || mission.id != tap.missionId || navigator == null) {
      return;
    }
    final index = tap.checkIn;
    final stage = tap.stage == 'final' ? 'final' : mission.stageAt(_c.now);
    navigator.popUntil((route) => route.isFirst);
    unawaited(
      CallScreen.openFor(
        _c,
        navigator,
        stage: stage,
        purpose: index != null && index < mission.checkIns.length
            ? mission.checkIns[index].purpose
            : '',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final handler = _c.handler;
        return MaterialApp(
          title: 'Day21',
          debugShowCheckedModeBanner: false,
          theme: missionTheme(handler?.color ?? mum.color),
          navigatorKey: _c.navigatorKey,
          scaffoldMessengerKey: _c.messengerKey,
          home: Home(controller: _c),
        );
      },
    );
  }
}

/// Picks the screen for where they are: choose a handler, ready for a
/// briefing, the live mission, or the report for the one just finished.
class Home extends StatelessWidget {
  const Home({super.key, required this.controller});

  final MissionController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final debrief = controller.debrief;
        if (debrief != null) {
          return DebriefScreen(
            mission: debrief,
            onDone: controller.dismissDebrief,
          );
        }
        if (controller.handler == null) {
          return HandlerPickerScreen(controller: controller);
        }
        if (controller.mission?.isOpen ?? false) {
          return MissionScreen(controller: controller);
        }
        return ReadyScreen(controller: controller);
      },
    );
  }
}
