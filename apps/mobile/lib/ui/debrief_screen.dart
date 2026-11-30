import 'package:flutter/material.dart';

import '../handlers/handlers.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import 'theme.dart';

/// The mission report: title, how it ended, time taken and one line from
/// the handler.
class DebriefScreen extends StatelessWidget {
  const DebriefScreen({super.key, required this.mission, required this.onDone});

  final Mission mission;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final pack = handlerById(mission.handlerId);
    final text = Theme.of(context).textTheme;
    final taken = mission.timeTaken;
    final success = mission.status == MissionStatus.success;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 24),
            const Label('Mission report'),
            Text(
              mission.title,
              style: text.displaySmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              success ? 'Status: accomplished' : 'Status: not completed',
              key: const Key('debrief-status'),
              style: text.titleMedium,
            ),
            const SizedBox(height: 24),
            const Label('Mission'),
            Text(mission.goal, style: text.titleLarge),
            const SizedBox(height: 16),
            const Label('Time taken'),
            Text(
              taken == null ? 'Unknown' : spokenDuration(taken),
              style: text.titleLarge,
            ),
            if (mission.endedAt != null)
              Text(
                '${success ? 'Done' : 'Closed'} at ${ukClockWithLocal(mission.endedAt!)}',
                style: text.bodyMedium,
              ),
            const SizedBox(height: 24),
            Card(
              color: pack.color.withValues(alpha: 0.25),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Label('From ${pack.name}'),
                    Text(
                      '"${mission.debriefLine ?? ''}"',
                      style: text.titleMedium?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: onDone,
              child: const Text('Brief the next one'),
            ),
          ],
        ),
      ),
    );
  }
}
