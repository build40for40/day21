import 'package:flutter/material.dart';

import '../handlers/handlers.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import '../services.dart';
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
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TestClockBanner(controller: controller),
            Text(
              "What's the one thing you can't miss?",
              style: text.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Tell ${pack.name} what it is and when it has to be done by. '
              '${pack.name} takes it from there.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 20),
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
                  title: Text(mission.title),
                  subtitle: Text(mission.goal),
                  trailing: Text(switch (mission.status) {
                    MissionStatus.success => 'Done',
                    MissionStatus.failure => 'Missed',
                    MissionStatus.stoodDown => 'Stood down',
                    MissionStatus.open => 'Live',
                  }),
                  leading: Text(
                    ukClock(mission.endedAt ?? mission.briefedAt),
                    style: text.labelLarge,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
