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
import 'ui/brief_screen.dart';
import 'ui/call_screen.dart';
import 'ui/debrief_screen.dart';
import 'ui/handler_picker_screen.dart';
import 'ui/mission_screen.dart';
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
    photos: CameraPhotoTaker(),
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
        ? (mission, rung) => LiveKitVoiceService(
            api: api,
            mission: mission,
            rung: rung,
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

  /// A tapped notification: the final call opens the call screen, the
  /// check-in asks for a slot, nudges open the mission.
  void _onTap(AlertPayload tap) {
    final mission = _c.mission;
    final navigator = _c.navigatorKey.currentState;
    if (mission == null || mission.id != tap.missionId || navigator == null) {
      return;
    }
    switch (tap.action) {
      case AlertAction.call:
        navigator.popUntil((route) => route.isFirst);
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => CallScreen(
                controller: _c,
                mission: mission,
                rung: tap.rung ?? 'final_call',
              ),
            ),
          ),
        );
      case AlertAction.checkIn:
        navigator.popUntil((route) => route.isFirst);
        _c.slotRequests.value++;
      case AlertAction.mission:
        navigator.popUntil((route) => route.isFirst);
    }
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

/// Picks the screen for where they are: choose a handler, brief, the open
/// mission, or the report for the one just finished.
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
        return BriefScreen(controller: controller);
      },
    );
  }
}
