import 'dart:async';

import 'package:flutter/material.dart';

import '../config.dart';
import '../escalation/alerts.dart';
import '../handlers/handlers.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import '../services.dart';
import 'call_screen.dart';
import 'theme.dart';

/// Whether the test panel is built in. On for now, while the prompts and
/// alarms are being tried out by hand: `--dart-define=TEST_PANEL=false`
/// leaves it out.
const testPanel = bool.fromEnvironment('TEST_PANEL', defaultValue: true);

/// How long before an alarm the "jump to" buttons land, so the phone's own
/// alarm is the thing that fires.
const jumpLead = Duration(seconds: 10);

/// Opens the test panel.
class DebugButton extends StatelessWidget {
  const DebugButton({super.key, required this.controller});

  final MissionController controller;

  @override
  Widget build(BuildContext context) {
    if (!testPanel) return const SizedBox.shrink();
    return IconButton(
      key: const Key('test-panel'),
      tooltip: 'Test panel',
      icon: const Icon(Icons.bug_report_outlined),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => DebugPanel(controller: controller),
      ),
    );
  }
}

/// Says so on every screen while the app's clock isn't the phone's.
class TestClockBanner extends StatelessWidget {
  const TestClockBanner({super.key, required this.controller});

  final MissionController controller;

  @override
  Widget build(BuildContext context) {
    final skew = controller.clockSkew;
    if (skew == Duration.zero) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: const Key('test-clock'),
      color: scheme.tertiaryContainer,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          'Test clock: the app thinks it is ${ukClock(controller.now)}, '
          '${spokenDuration(skew)} ahead of the phone.',
          style: TextStyle(color: scheme.onTertiaryContainer),
        ),
      ),
    );
  }
}

/// A mission to open without the briefing call, for trying the later
/// stages quickly. Times are from the moment it's opened.
class TestScenario {
  const TestScenario(
    this.name,
    this.title,
    this.goal,
    this.stakes,
    this.due,
    this.checkIns,
  );

  final String name;
  final String title;
  final String goal;
  final String stakes;
  final Duration due;
  final List<(Duration, String)> checkIns;

  FiledMission at(DateTime now) => FiledMission(
    title: title,
    goal: goal,
    stakes: stakes,
    intel: 'Test mission: no intel was gathered.',
    deadline: now.add(due),
    checkIns: [
      for (final (after, purpose) in checkIns)
        CheckIn(
          at: now.add(after),
          line: 'Test check-in on $title. Pick up, Agent.',
          purpose: purpose,
        ),
    ],
  );
}

const testScenarios = [
  TestScenario(
    'Bins, due in 6 minutes',
    'TIN DRUM',
    'Put the bins out before the lorry comes',
    'Two weeks of rubbish on the doorstep.',
    Duration(minutes: 6),
    [(Duration(minutes: 2), 'Are the bins at the kerb yet?')],
  ),
  TestScenario(
    'Fuel, due in 30 minutes',
    'COPPER KETTLE',
    "Fill the car's tank before setting off",
    'Running dry on the way and needing a rescue.',
    Duration(minutes: 30),
    [
      (Duration(minutes: 5), 'Have they left for the petrol station?'),
      (Duration(minutes: 15), 'Should be at the pump by now.'),
    ],
  ),
  TestScenario(
    'Permission slip, due in 3 hours',
    'PAPER LANTERN',
    'Sign the school trip slip and put it in the book bag',
    'She misses the school trip.',
    Duration(hours: 3),
    [
      (Duration(minutes: 30), 'At home with the slip. Ask them to sign it.'),
      (Duration(minutes: 90), 'Signed? Now it needs to be in the bag.'),
      (Duration(minutes: 150), 'Last look before the deadline.'),
    ],
  ),
];

/// Everything a person needs to try the three stages by hand: move the
/// app's clock, see and fire the alarms, open any call, and start from a
/// canned mission.
class DebugPanel extends StatefulWidget {
  const DebugPanel({super.key, required this.controller});

  final MissionController controller;

  @override
  State<DebugPanel> createState() => _DebugPanelState();
}

class _DebugPanelState extends State<DebugPanel> {
  Timer? _tick;
  int? _pending;

  MissionController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final pending = await _c.services.escalation.pendingCount();
    if (mounted) setState(() => _pending = pending);
  }

  Future<void> _skew(Duration skew) async {
    await _c.setClockSkew(skew);
    await _refresh();
  }

  Future<void> _jump(DateTime moment) async {
    await _c.jumpTo(moment, lead: jumpLead);
    await _refresh();
  }

  Future<void> _stack(CallStack? stack) async {
    await _c.setCallStack(stack);
    if (mounted) setState(() {});
  }

  Future<void> _call(String stage, {PlannedAlert? alert, bool? userCalled}) {
    final mission = _c.mission;
    final index = alert?.payload.checkIn;
    final navigator = _c.navigatorKey.currentState ?? Navigator.of(context);
    Navigator.of(context).pop();
    return CallScreen.openFor(
      _c,
      navigator,
      stage: stage,
      userCalled: userCalled ?? alert == null,
      purpose:
          mission != null && index != null && index < mission.checkIns.length
          ? mission.checkIns[index].purpose
          : '',
    );
  }

  Future<void> _open(TestScenario scenario) async {
    await _c.openScenario(scenario.at(_c.now));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final mission = _c.mission;
    final now = _c.now;
    final alerts = mission == null
        ? const <PlannedAlert>[]
        : alertsFor(mission, handlerById(mission.handlerId), now);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Text('Test panel', style: text.headlineSmall),
          const SizedBox(height: 16),
          const Label('Clock'),
          Text(
            'App ${ukClock(now)}:${now.second.toString().padLeft(2, '0')} · '
            'phone ${ukClock(DateTime.now())} · '
            '${_c.clockSkew == Duration.zero ? 'in step' : '${spokenDuration(_c.clockSkew)} ahead'}',
            key: const Key('test-clock-readout'),
            style: text.titleMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final (label, step) in const [
                ('+1 min', Duration(minutes: 1)),
                ('+5 min', Duration(minutes: 5)),
                ('+15 min', Duration(minutes: 15)),
                ('+1 hour', Duration(hours: 1)),
              ])
                ActionChip(
                  label: Text(label),
                  onPressed: () => _skew(_c.clockSkew + step),
                ),
              ActionChip(
                key: const Key('clock-reset'),
                label: const Text('Reset'),
                onPressed: () => _skew(Duration.zero),
              ),
            ],
          ),
          if (mission != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (alerts.isNotEmpty)
                  ActionChip(
                    key: const Key('jump-next'),
                    label: const Text('10s before next alarm'),
                    onPressed: () => _jump(alerts.first.at),
                  ),
                if (now.isBefore(mission.finalCallAt))
                  ActionChip(
                    key: const Key('jump-final'),
                    label: const Text('10s before closing call'),
                    onPressed: () => _jump(mission.finalCallAt),
                  ),
                if (now.isBefore(mission.deadline))
                  ActionChip(
                    key: const Key('jump-deadline'),
                    label: const Text('Past the deadline'),
                    onPressed: () =>
                        _jump(mission.deadline.add(const Duration(minutes: 5))),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Label('Alarms for ${mission.title}'),
            Text(
              _pending == null
                  ? 'Asking the phone...'
                  : 'The phone is holding $_pending. '
                        'Lock it or leave the app to see one arrive.',
              key: const Key('pending-alarms'),
              style: text.bodyMedium,
            ),
            for (final alert in alerts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  '${ukWhen(alert.at, now)} · in ${countdown(alert.at.difference(now))} · ${alert.payload.stage}',
                ),
                subtitle: Text(alert.body),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Fire this alarm now',
                      icon: const Icon(Icons.notifications_active),
                      onPressed: () => _c.services.escalation.fireNow(alert),
                    ),
                    IconButton(
                      tooltip: 'Open this call now',
                      icon: const Icon(Icons.call),
                      onPressed: () => _call(alert.payload.stage, alert: alert),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            const Label('Open a call'),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: const Text('Check-in, they rang'),
                  onPressed: () => _call('check_in', userCalled: false),
                ),
                ActionChip(
                  label: const Text('Check-in, I rang'),
                  onPressed: () => _call('check_in', userCalled: true),
                ),
                ActionChip(
                  label: const Text('Closing call'),
                  onPressed: () => _call('final', userCalled: false),
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          const Label('Calls'),
          Text(
            'Voice for the next call. Build default: '
            '${CallStack.buildDefault?.label ?? "LiveKit, the Worker's pick"}.',
            key: const Key('call-stack-default'),
            style: text.bodyMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final stack in CallStack.values)
                ChoiceChip(
                  key: Key('call-stack-${stack.id}'),
                  label: Text(stack.label),
                  selected: (_c.callStack ?? CallStack.buildDefault) == stack,
                  onSelected: (_) => _stack(stack),
                ),
              if (_c.callStack != null)
                ActionChip(
                  key: const Key('call-stack-reset'),
                  label: const Text('Build default'),
                  onPressed: () => _stack(null),
                ),
            ],
          ),
          SwitchListTile(
            key: const Key('typed-calls'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Type instead of talking'),
            subtitle: const Text('Calls run as text with quick replies.'),
            value: _c.typedCalls,
            onChanged: (typed) => setState(() => _c.setTypedCalls(typed)),
          ),
          const SizedBox(height: 12),
          const Label('Start from a canned mission'),
          Text(
            'Skips the briefing call. Stands down any live mission first.',
            style: text.bodyMedium,
          ),
          for (final scenario in testScenarios)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(scenario.name),
              subtitle: Text('${scenario.title}: ${scenario.goal}'),
              trailing: const Icon(Icons.play_arrow),
              onTap: () => _open(scenario),
            ),
          const SizedBox(height: 20),
          const Label('Server'),
          SelectableText('$apiBase', style: text.bodyMedium),
        ],
      ),
    );
  }
}
