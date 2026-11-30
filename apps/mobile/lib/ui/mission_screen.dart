import 'dart:async';

import 'package:flutter/material.dart';

import '../escalation/escalation.dart';
import '../handlers/handler.dart';
import '../handlers/handlers.dart';
import '../mission/uk_time.dart';
import '../services.dart';
import 'bezel.dart';
import 'call_screen.dart';
import 'debug_panel.dart';
import 'earpiece_card.dart';
import 'theme.dart';

/// The live mission: its title and goal, a big countdown to the deadline,
/// when the handler will ring, and what earlier calls recorded.
class MissionScreen extends StatefulWidget {
  const MissionScreen({super.key, required this.controller});

  final MissionController controller;

  @override
  State<MissionScreen> createState() => _MissionScreenState();
}

class _MissionScreenState extends State<MissionScreen> {
  Timer? _tick;

  MissionController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _call({bool knownSuccess = false}) => CallScreen.openFor(
    _c,
    Navigator.of(context),
    stage: knownSuccess ? 'final' : null,
    userCalled: true,
    knownSuccess: knownSuccess,
  );

  Future<void> _standDown() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stand down?'),
        content: const Text(
          'The handler stops ringing about this one. No shame, no score.',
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

  @override
  Widget build(BuildContext context) {
    final mission = _c.mission;
    if (mission == null) return const SizedBox.shrink();
    final pack = handlerById(mission.handlerId);
    final now = _c.now;
    final left = mission.deadline.difference(now);
    final expired = !mission.deadline.isAfter(now);
    final closing = !now.isBefore(mission.finalCallAt);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${pack.name} · ${mission.title}',
          style: Spectrum.file.copyWith(fontSize: 13),
        ),
        actions: [DebugButton(controller: _c)],
      ),
      body: Blueprint(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              TestClockBanner(controller: _c),
              if (!expired) _AlertsCard(controller: _c, handler: pack),
              Center(
                child: Bezel(
                  left: expired ? Duration.zero : left,
                  size: 248,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          expired ? "Time's up" : countdown(left),
                          key: const Key('countdown'),
                          style: Spectrum.clock.copyWith(
                            color: closing ? Spectrum.brass : Spectrum.bone,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        (expired ? 'Deadline passed' : 'to go').toUpperCase(),
                        style: Spectrum.file,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                mission.goal,
                key: const Key('goal'),
                textAlign: TextAlign.center,
                style: text.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                expired
                    ? 'The deadline was ${ukClockWithLocal(mission.deadline)}, '
                          '${spokenDuration(-left)} ago. Did it get done?'
                    : 'Done by ${ukWhen(mission.deadline, now)}.',
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                key: const Key('call'),
                onPressed: _call,
                icon: const Icon(Icons.call),
                label: Text(
                  closing ? 'Debrief with ${pack.name}' : 'Call ${pack.name}',
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('complete'),
                onPressed: () => _call(knownSuccess: true),
                icon: const Icon(Icons.check, color: Spectrum.brass),
                label: const Text('Mission complete'),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: _standDown,
                child: Text(
                  'Stand down',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 24),
              if (mission.stakes.isNotEmpty) ...[
                const Label('The stakes'),
                Text(mission.stakes, style: text.bodyLarge),
                const SizedBox(height: 20),
              ],
              if (mission.intel.isNotEmpty) ...[
                const Label('Intel'),
                Text(
                  mission.intel,
                  key: const Key('intel'),
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 20),
              ],
              Label('When ${pack.name} rings'),
              for (final checkIn in mission.checkIns)
                _ScheduleRow(
                  at: checkIn.at,
                  now: now,
                  label: checkIn.purpose.isEmpty ? 'Check-in' : checkIn.purpose,
                ),
              _ScheduleRow(
                at: mission.finalCallAt,
                now: now,
                label: 'Closing call, two minutes before the deadline',
              ),
              if (mission.notes.isNotEmpty) ...[
                const SizedBox(height: 20),
                Label("${pack.name}'s log"),
                for (final note in mission.notes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${ukClock(note.at)}  ${note.text}',
                      style: text.bodyMedium,
                    ),
                  ),
              ],
              const SizedBox(height: 20),
              EarpieceCard(controller: _c),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({
    required this.at,
    required this.now,
    required this.label,
  });

  final DateTime at;
  final DateTime now;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final past = !at.isAfter(now);
    final colour = past ? Theme.of(context).disabledColor : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            past ? Icons.check : Icons.call_outlined,
            size: 18,
            color: colour ?? Spectrum.muted,
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 116,
            child: Text(
              ukWhen(at, now),
              style: Spectrum.file.copyWith(
                fontSize: 13,
                letterSpacing: 0,
                color: colour ?? Spectrum.brass,
              ),
            ),
          ),
          Expanded(
            child: Text(label, style: text.bodyMedium?.copyWith(color: colour)),
          ),
        ],
      ),
    );
  }
}

/// Says so when the handler's alerts can't reach them, with the fix.
class _AlertsCard extends StatefulWidget {
  const _AlertsCard({required this.controller, required this.handler});

  final MissionController controller;
  final Handler handler;

  @override
  State<_AlertsCard> createState() => _AlertsCardState();
}

class _AlertsCardState extends State<_AlertsCard> with WidgetsBindingObserver {
  var _readiness = const AlertReadiness();

  Escalation get _escalation => widget.controller.services.escalation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<AlertReadiness> _refresh() async {
    final readiness = await _escalation.readiness();
    final gainedDnd = readiness.throughDnd && !_readiness.throughDnd;
    if (mounted) setState(() => _readiness = readiness);
    if (gainedDnd) await widget.controller.reschedule();
    return readiness;
  }

  Future<void> _turnOn() async {
    await _escalation.requestPermissions();
    final readiness = await _refresh();
    if (!readiness.notifications) {
      widget.controller.say(
        'Still off. Open Settings, Apps, Day21, Notifications and switch '
        'them on.',
      );
    }
  }

  Future<void> _allowThroughDnd() async {
    await _escalation.requestDndAccess();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (_readiness.ready) return const SizedBox.shrink();
    final name = widget.handler.name;
    final scheme = Theme.of(context).colorScheme;
    final blocked = !_readiness.notifications;
    return Card(
      key: const Key('alerts-card'),
      color: scheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              blocked
                  ? "Notifications are off, so $name can't reach you. "
                        'Nothing will fire for this mission.'
                  : "Do Not Disturb would silence $name's calls. "
                        'Let $name through.',
              style: TextStyle(color: scheme.onErrorContainer),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: blocked ? _turnOn : _allowThroughDnd,
              child: Text(
                blocked ? 'Turn on notifications' : 'Let $name through',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
