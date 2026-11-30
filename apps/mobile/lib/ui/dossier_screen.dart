import 'package:flutter/material.dart';

import '../mission/mission.dart';
import '../mission/uk_time.dart';
import '../services.dart';
import 'theme.dart';

/// The mission dossier, with the deadline and last safe moment they can fix.
class DossierScreen extends StatefulWidget {
  const DossierScreen({
    super.key,
    required this.controller,
    required this.brief,
    required this.dossier,
  });

  final MissionController controller;
  final String brief;
  final Dossier dossier;

  @override
  State<DossierScreen> createState() => _DossierScreenState();
}

class _DossierScreenState extends State<DossierScreen> {
  late Dossier _dossier = widget.dossier;
  var _busy = false;
  String? _error;

  Future<DateTime?> _pick(DateTime current) async {
    final uk = inUk(current);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: uk.hour, minute: uk.minute),
      helpText: 'UK time',
    );
    if (picked == null) return null;
    final now = widget.controller.now;
    var at = ukTimeOn(current, picked.hour, picked.minute);
    // A time earlier than now means tomorrow, within the 24 hour limit.
    if (at.isBefore(now)) at = at.add(const Duration(days: 1));
    if (at.isAfter(now.add(const Duration(hours: 24)))) {
      at = at.subtract(const Duration(days: 1));
    }
    return at;
  }

  Future<void> _editDeadline() async {
    final at = await _pick(_dossier.deadline);
    if (at == null) return;
    setState(() {
      _dossier = _dossier.copyWith(
        deadline: at,
        lastSafeMoment: _dossier.lastSafeMoment.isAfter(at)
            ? at
            : _dossier.lastSafeMoment,
      );
      _error = null;
    });
  }

  Future<void> _editSafe() async {
    final at = await _pick(_dossier.lastSafeMoment);
    if (at == null) return;
    setState(() {
      if (at.isAfter(_dossier.deadline)) {
        _error = "The last safe moment can't be after the deadline.";
      } else {
        _dossier = _dossier.copyWith(lastSafeMoment: at);
        _error = null;
      }
    });
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await widget.controller.accept(widget.brief, _dossier);
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = "Couldn't start the mission: $e";
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = widget.controller.now;
    final d = _dossier;
    return Scaffold(
      appBar: AppBar(title: const Text('Mission dossier')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Label('Codename'),
            Text(d.codename, style: text.displaySmall),
            const SizedBox(height: 8),
            Text(d.summary, style: text.titleMedium),
            const SizedBox(height: 24),
            const Label('Objective'),
            Text(d.objective, style: text.titleLarge),
            const SizedBox(height: 16),
            _TimeTile(
              label: 'Deadline',
              value: ukWhen(d.deadline, now),
              detail: ukClockWithLocal(d.deadline),
              onTap: _editDeadline,
            ),
            _TimeTile(
              label: 'Last safe moment to start',
              value: ukWhen(d.lastSafeMoment, now),
              detail: ukClockWithLocal(d.lastSafeMoment),
              onTap: _editSafe,
            ),
            const SizedBox(height: 16),
            const Label('The trap'),
            Text(d.trap, style: text.bodyLarge),
            if (d.stakes.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Label('The stakes'),
              Text(d.stakes, style: text.bodyLarge),
            ],
            if (d.intel.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Label('Intel'),
              Text(d.intel, style: text.bodyLarge),
            ],
            const SizedBox(height: 24),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  style: text.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            FilledButton(
              onPressed: _busy ? null : _accept,
              child: const Text('Accept mission'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('Rebrief'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({
    required this.label,
    required this.value,
    required this.detail,
    required this.onTap,
  });

  final String label;
  final String value;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Label(label),
                  Text(value, style: text.headlineSmall),
                  if (detail.contains('your time'))
                    Text(detail, style: text.bodySmall),
                ],
              ),
            ),
            const Icon(Icons.edit),
          ],
        ),
      ),
    );
  }
}
