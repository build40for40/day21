import 'package:flutter/material.dart';

import '../handlers/handler_pack.dart';
import '../handlers/packs.dart';
import '../services.dart';

/// Step one: pick who's on the other end of the line.
class HandlerPickerScreen extends StatelessWidget {
  const HandlerPickerScreen({super.key, required this.controller});

  final MissionController controller;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Choose your handler', style: text.headlineMedium),
            const SizedBox(height: 8),
            Text(
              "They'll chase the one thing you can't miss, louder as it gets "
              'close. You can swap later.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 20),
            for (final pack in handlerPacks)
              _PackCard(
                pack: pack,
                selected: controller.pack?.id == pack.id,
                onTap: () async {
                  await controller.choosePack(pack);
                  if (context.mounted && Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _PackCard extends StatelessWidget {
  const _PackCard({
    required this.pack,
    required this.selected,
    required this.onTap,
  });

  final HandlerPack pack;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? pack.color : Colors.transparent,
          width: 2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: pack.color,
                child: Text(
                  pack.name.characters.first,
                  style: text.titleLarge?.copyWith(color: Colors.white),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(pack.name, style: text.titleLarge),
                    Text(pack.genre, style: text.labelLarge),
                    const SizedBox(height: 4),
                    Text(pack.tagline, style: text.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
