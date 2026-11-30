import 'dart:io';

import 'package:flutter/material.dart';

import '../handlers/handler.dart';
import '../handlers/handlers.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import 'theme.dart';

/// The mission report: codename, time taken and one line from the handler.
class DebriefScreen extends StatelessWidget {
  const DebriefScreen({super.key, required this.mission, required this.onDone});

  final Mission mission;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final pack = handlerById(mission.handlerId);
    final text = Theme.of(context).textTheme;
    final taken = mission.timeTaken;
    final photo = mission.photoPath;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 24),
            const Label('Mission report'),
            Text(
              mission.dossier.codename,
              style: text.displaySmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text('Status: accomplished', style: text.titleMedium),
            const SizedBox(height: 24),
            const Label('Objective'),
            Text(mission.dossier.objective, style: text.titleLarge),
            const SizedBox(height: 16),
            const Label('Time taken'),
            Text(
              taken == null ? 'Unknown' : spokenDuration(taken),
              style: text.titleLarge,
            ),
            if (mission.endedAt != null)
              Text(
                'Done at ${ukClockWithLocal(mission.endedAt!)}',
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
                      '"${mission.debriefLine ?? LinePicker(pack.lines, mission.id).next(LineRung.debrief)}"',
                      style: text.titleMedium?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (photo != null && File(photo).existsSync()) ...[
              const SizedBox(height: 16),
              const Label('Proof'),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(File(photo), height: 240, fit: BoxFit.cover),
              ),
            ],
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
