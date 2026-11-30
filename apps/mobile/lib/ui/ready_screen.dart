import 'package:flutter/material.dart';

import '../handlers/handlers.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import '../services.dart';
import 'bezel.dart';
import 'call_screen.dart';
import 'debug_panel.dart';
import 'earpiece_card.dart';
import 'handler_picker_screen.dart';
import 'theme.dart';

/// Nothing live: one button to get the handler on the line for a briefing.
class ReadyScreen extends StatelessWidget {
  const ReadyScreen({super.key, required this.controller});

  final MissionController controller;

  @override
  Widget build(BuildContext context) {
    final pack = controller.handler!;
    final text = Theme.of(context).textTheme;
    final last = controller.history.take(3).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text('${pack.name} is standing by'),
        actions: [
          if (handlers.length > 1)
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => HandlerPickerScreen(controller: controller),
                ),
              ),
              child: const Text('Swap handler'),
            ),
          DebugButton(controller: controller),
        ],
      ),
      body: Blueprint(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              TestClockBanner(controller: controller),
              const Center(child: Bezel(left: Duration.zero, size: 200)),
              const SizedBox(height: 24),
              Text(
                "What's the one thing you can't miss?",
                textAlign: TextAlign.center,
                style: text.headlineMedium,
              ),
              const SizedBox(height: 10),
              Text(
                'Tell ${pack.name} what it is and when it has to be done by. '
                'Talk or type. ${pack.name} takes it from there.',
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: Spectrum.muted),
              ),
              const SizedBox(height: 24),
              EarpieceCard(controller: controller),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('brief'),
                onPressed: () =>
                    CallScreen.openFor(controller, Navigator.of(context)),
                icon: const Icon(Icons.call),
                label: Text('Brief ${pack.name}'),
              ),
              if (last.isNotEmpty) ...[
                const SizedBox(height: 28),
                const Label('Recent missions'),
                for (final mission in last)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      mission.title,
                      style: Spectrum.file.copyWith(fontSize: 13),
                    ),
                    subtitle: Text(mission.goal),
                    trailing: Text(switch (mission.status) {
                      MissionStatus.success => 'Done',
                      MissionStatus.failure => 'Missed',
                      MissionStatus.stoodDown => 'Stood down',
                      MissionStatus.open => 'Live',
                    }),
                    leading: Text(
                      ukClock(mission.endedAt ?? mission.briefedAt),
                      style: Spectrum.file.copyWith(
                        color: Spectrum.muted,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
