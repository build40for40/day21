import 'package:flutter/material.dart';

import '../handlers/handlers.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import 'bezel.dart';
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
      body: Blueprint(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            children: [
              const Center(child: Label('Mission report')),
              const SizedBox(height: 16),
              Center(
                child: Bezel(
                  left: success ? null : Duration.zero,
                  size: 180,
                  child: Icon(
                    success ? Icons.check : Icons.close,
                    size: 56,
                    color: success ? Spectrum.brass : Spectrum.muted,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                mission.title,
                textAlign: TextAlign.center,
                style: text.displaySmall,
              ),
              const SizedBox(height: 4),
              Text(
                success ? 'Status: accomplished' : 'Status: not completed',
                key: const Key('debrief-status'),
                textAlign: TextAlign.center,
                style: text.titleMedium?.copyWith(color: Spectrum.muted),
              ),
              const SizedBox(height: 20),
              Text(
                '"${mission.debriefLine ?? ''}"',
                textAlign: TextAlign.center,
                style: Spectrum.voice.copyWith(fontSize: 17),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  pack.name,
                  textAlign: TextAlign.center,
                  style: Spectrum.file,
                ),
              ),
              const SizedBox(height: 28),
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
                  style: text.bodyMedium?.copyWith(color: Spectrum.muted),
                ),
              const SizedBox(height: 32),
              FilledButton(
                onPressed: onDone,
                child: const Text('Brief the next one'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
