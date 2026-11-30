import 'dart:async';

import 'package:flutter/material.dart';

import '../handlers/handlers.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import '../services.dart';
import '../voice/model_downloader.dart';
import 'call_screen.dart';
import 'theme.dart';

/// The open mission: a big countdown to the last safe moment, where the
/// ladder is, and the three buttons.
class MissionScreen extends StatefulWidget {
  const MissionScreen({super.key, required this.controller});

  final MissionController controller;

  @override
  State<MissionScreen> createState() => _MissionScreenState();
}

class _MissionScreenState extends State<MissionScreen> {
  Timer? _tick;
  var _busy = false;

  MissionController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _c.slotRequests.addListener(_onSlotRequest);
  }

  /// The check-in notification was tapped: ask for the slot.
  void _onSlotRequest() {
    if (mounted && _c.mission?.committedSlot == null) unawaited(_pickSlot());
  }

  @override
  void dispose() {
    _c.slotRequests.removeListener(_onSlotRequest);
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _pickSlot() async {
    final mission = _c.mission;
    if (mission == null) return;
    final now = _c.now;
    final suggested = inUk(now.add(const Duration(minutes: 30)));
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: suggested.hour, minute: suggested.minute),
      helpText: 'When can you slot this in? (UK time)',
    );
    if (picked == null || !mounted) return;
    var slot = ukTimeOn(now, picked.hour, picked.minute);
    if (slot.isBefore(now)) slot = slot.add(const Duration(days: 1));
    if (slot.isAfter(mission.dossier.lastSafeMoment)) {
      _snack(
        "That's after the last safe moment "
        '(${ukClock(mission.dossier.lastSafeMoment)}). Pick something earlier.',
      );
      return;
    }
    await _c.commitSlot(slot);
    _snack('Locked in for ${ukClock(slot)}. It\'s in your calendar too.');
  }

  Future<void> _call() async {
    final mission = _c.mission;
    if (mission == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CallScreen(
          controller: _c,
          mission: mission,
          rung: mission.rungAt(_c.now),
        ),
      ),
    );
  }

  Future<void> _complete() async {
    final photo = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mission complete?'),
        content: const Text('Want to snap a proof photo for the report?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('No photo'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Take photo'),
          ),
        ],
      ),
    );
    if (photo == null || !mounted) return;
    setState(() => _busy = true);
    String? path;
    if (photo) {
      try {
        path = await _c.services.photos.take();
      } on Object catch (e) {
        debugPrint('Camera failed: $e');
      }
    }
    await _c.complete(photoPath: path);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _standDown() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stand down?'),
        content: const Text(
          'The handler stops chasing this one. No shame, no score.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep going'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Stand down'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    final line = await _c.standDown();
    if (line != null) _c.say(line);
  }

  void _snack(String text) => _c.say(text);

  @override
  Widget build(BuildContext context) {
    final mission = _c.mission;
    if (mission == null) return const SizedBox.shrink();
    final pack = handlerById(mission.handlerId);
    final d = mission.dossier;
    final now = _c.now;
    final toSafe = d.lastSafeMoment.difference(now);
    final toDeadline = d.deadline.difference(now);
    final text = Theme.of(context).textTheme;
    final pastSafe = toSafe.isNegative;
    return Scaffold(
      appBar: AppBar(title: Text('${pack.name} · ${d.codename}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Label(pastSafe ? 'Deadline in' : 'Last safe moment in'),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                countdown(pastSafe ? toDeadline : toSafe),
                key: const Key('countdown'),
                style: text.displayLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: pastSafe ? Theme.of(context).colorScheme.error : null,
                ),
              ),
            ),
            Text(
              pastSafe
                  ? 'Last safe moment has gone. Deadline '
                        '${ukClockWithLocal(d.deadline)}.'
                  : 'Start by ${ukClockWithLocal(d.lastSafeMoment)}. '
                        'Deadline ${ukClockWithLocal(d.deadline)}.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 20),
            const Label('Objective'),
            Text(d.objective, style: text.titleLarge),
            const SizedBox(height: 12),
            const Label('The trap'),
            Text(d.trap, style: text.bodyLarge),
            const SizedBox(height: 12),
            _RungRow(mission: mission, now: now),
            const SizedBox(height: 8),
            if (mission.committedSlot == null)
              OutlinedButton.icon(
                onPressed: _pickSlot,
                icon: const Icon(Icons.event),
                label: const Text('When can you slot this in?'),
              )
            else
              Text(
                'Slot: ${ukWhen(mission.committedSlot!, now)}',
                style: text.titleMedium,
              ),
            const SizedBox(height: 16),
            _Earpiece(controller: _c),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _call,
              icon: const Icon(Icons.call),
              label: Text('Call ${pack.name}'),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _complete,
              icon: const Icon(Icons.check_circle),
              label: const Text('Mission complete'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : _standDown,
              child: const Text('Stand down'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RungRow extends StatelessWidget {
  const _RungRow({required this.mission, required this.now});

  final Mission mission;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final label = switch (mission.rungAt(now)) {
      'check_in' => 'Check-in sent',
      'nudge' => 'Nudging',
      'final_call' => 'Final mission call',
      _ => 'Briefed, all quiet',
    };
    return Row(
      children: [
        const Label('Status'),
        const SizedBox(width: 8),
        Chip(label: Text(label)),
      ],
    );
  }
}

/// Offers the speech model download, so they can talk back on calls.
class _Earpiece extends StatefulWidget {
  const _Earpiece({required this.controller});

  final MissionController controller;

  @override
  State<_Earpiece> createState() => _EarpieceState();
}

class _EarpieceState extends State<_Earpiece> {
  bool? _ready;
  DownloadProgress? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    final voice = widget.controller.services.voice;
    if (voice == null) {
      _ready = true;
    } else {
      voice.isReady().then((ready) {
        if (mounted) setState(() => _ready = ready);
      });
    }
  }

  Future<void> _download() async {
    final voice = widget.controller.services.voice;
    if (voice == null) return;
    setState(() => _error = null);
    try {
      await for (final progress in voice.prepare()) {
        if (mounted) setState(() => _progress = progress);
      }
      if (mounted) setState(() => _ready = true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Download failed. Try again.');
      debugPrint('Earpiece download failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final voice = widget.controller.services.voice;
    if (_ready != false || voice == null) return const SizedBox.shrink();
    final progress = _progress;
    final mb = (voice.downloadBytes / 1e6).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Get the earpiece so you can talk back on calls. '
              'Best on Wi-Fi.',
            ),
            const SizedBox(height: 8),
            if (progress != null && !progress.done)
              LinearProgressIndicator(value: progress.fraction)
            else
              TextButton.icon(
                onPressed: _download,
                icon: const Icon(Icons.download),
                label: Text('Download ($mb MB)'),
              ),
            if (_error != null) Text(_error!),
          ],
        ),
      ),
    );
  }
}
