import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../api/api_client.dart';
import '../call/mission_session.dart';
import '../handlers/handler.dart';
import '../handlers/handlers.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import '../services.dart';
import '../voice/voice_loop.dart';

/// The mission call: takes over the screen like an incoming call, and stays
/// on until the mission is done or she hangs up (which books a call back).
class CallScreen extends StatefulWidget {
  const CallScreen({
    super.key,
    required this.controller,
    required this.mission,
    required this.rung,
  });

  final MissionController controller;
  final Mission mission;

  /// Why the handler is calling: `brief`, `final_call`, `call_back` and so on.
  final String rung;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  late final Handler _pack = handlerById(widget.mission.handlerId);
  late final MissionSession _session = MissionSession(
    api: widget.controller.services.api,
    mission: widget.mission,
    rung: widget.rung,
    clock: widget.controller.services.clock,
  );
  final _typed = TextEditingController();
  StreamSubscription<CallState>? _calls;
  StreamSubscription<VoiceState>? _voiceStates;
  VoiceLoop? _loop;
  VoiceState _voice = const VoiceState();
  late final DateTime _startedAt = DateTime.now();
  Timer? _tick;
  var _ending = false;

  @override
  void initState() {
    super.initState();
    unawaited(_wakelock(true));
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _calls = _session.states.listen((state) {
      if (!mounted) return;
      setState(() {});
      if (state.phase == CallPhase.complete) unawaited(_finish());
    });
    unawaited(_connect());
  }

  Future<void> _connect() async {
    final voice = widget.controller.services.voice;
    if (voice != null && await voice.isReady()) {
      final loop = _loop = voice.loopFor(_session, _pack);
      _voiceStates = loop.states.listen((s) {
        if (mounted) setState(() => _voice = s);
      });
      await loop.start();
    }
    await _session.start();
  }

  Future<void> _wakelock(bool on) async {
    try {
      await (on ? WakelockPlus.enable() : WakelockPlus.disable());
    } on Object catch (e) {
      debugPrint('Wakelock: $e');
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    unawaited(_calls?.cancel());
    unawaited(_voiceStates?.cancel());
    unawaited(_loop?.dispose());
    unawaited(_session.dispose());
    unawaited(_wakelock(false));
    _typed.dispose();
    super.dispose();
  }

  void _sendTyped([String? text]) {
    final words = (text ?? _typed.text).trim();
    if (words.isEmpty) return;
    _typed.clear();
    unawaited(_loop?.silence());
    unawaited(_session.send(words));
  }

  /// She says it's done. The handler celebrates and files it; if HQ can't
  /// be reached, it's filed anyway.
  Future<void> _done() async {
    if (_session.state.busy) _session.interrupt();
    await _session.send("It's done. Mission complete!");
    if (_session.state.phase != CallPhase.complete) await _finish();
  }

  /// Lets the handler's last words play out, then files the debrief.
  Future<void> _finish() async {
    if (_ending) return;
    _ending = true;
    final loop = _loop;
    if (loop != null && loop.state.status == VoiceStatus.speaking) {
      await loop.states
          .firstWhere((s) => s.status != VoiceStatus.speaking)
          .timeout(const Duration(seconds: 10), onTimeout: () => loop.state);
    }
    await widget.controller.complete(handlerLine: _session.lastHandlerLine);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _hangUp() async {
    if (_ending) return;
    _ending = true;
    if (widget.controller.mission?.isOpen ?? false) {
      await widget.controller.hungUp();
      widget.controller.say(
        "${_pack.name} will call back in a few minutes. It isn't done yet.",
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  String get _status {
    final call = _session.state;
    if (call.phase == CallPhase.failed) {
      return call.error?.friendly ?? 'Line trouble';
    }
    if (call.phase == CallPhase.complete) return 'Mission accomplished';
    if (_loop == null) {
      return switch (call.phase) {
        CallPhase.ringing || CallPhase.thinking => 'Connecting',
        CallPhase.replying => '${_pack.name} is talking',
        _ => 'Your turn. Type or tap a reply.',
      };
    }
    return switch (_voice.status) {
      VoiceStatus.starting => 'Connecting',
      VoiceStatus.hearing => 'Listening to you',
      VoiceStatus.thinking => '${_pack.name} is thinking',
      VoiceStatus.speaking => '${_pack.name} is talking',
      VoiceStatus.failed => 'Mic trouble. Type instead.',
      _ => 'Go ahead, ${_pack.name} is listening',
    };
  }

  @override
  Widget build(BuildContext context) {
    final call = _session.state;
    final text = Theme.of(context).textTheme;
    final lines = [
      ...call.lines,
      if (call.busy && call.reply.isNotEmpty) CallLine.handler(call.reply),
    ];
    final recent = lines.length > 6 ? lines.sublist(lines.length - 6) : lines;
    final elapsed = DateTime.now().difference(_startedAt);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_hangUp());
      },
      child: Scaffold(
        backgroundColor: Color.lerp(_pack.color, Colors.black, 0.75),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Text(
                  _pack.callLabel.toUpperCase(),
                  style: text.labelLarge?.copyWith(letterSpacing: 2),
                ),
                const SizedBox(height: 12),
                CircleAvatar(
                  radius: 44,
                  backgroundColor: _pack.color,
                  child: Text(
                    _pack.name.characters.first,
                    style: text.displaySmall?.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(height: 12),
                Text(_pack.name, style: text.headlineMedium),
                Text(
                  '${widget.mission.dossier.codename} · ${countdown(elapsed)}',
                  style: text.titleSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  _status,
                  key: const Key('call-status'),
                  textAlign: TextAlign.center,
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: ListView(
                    reverse: true,
                    children: [
                      for (final line in recent.reversed)
                        _Bubble(line: line, color: _pack.color),
                    ],
                  ),
                ),
                if (_voice.partial.isNotEmpty)
                  Text('"${_voice.partial}"', style: text.bodyMedium),
                if (_loop == null || _voice.status == VoiceStatus.failed)
                  _TypeBar(controller: _typed, onSend: _sendTyped),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('hang-up'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _hangUp,
                        icon: const Icon(Icons.call_end),
                        label: const Text('Hang up'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('done'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.green.shade700,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _ending ? null : _done,
                        icon: const Icon(Icons.check),
                        label: const Text("It's done"),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.line, required this.color});

  final CallLine line;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final handler = line.fromHandler;
    return Align(
      alignment: handler ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: BoxDecoration(
          color: handler ? color.withValues(alpha: 0.5) : Colors.white12,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(line.text, style: Theme.of(context).textTheme.bodyLarge),
      ),
    );
  }
}

class _TypeBar extends StatelessWidget {
  const _TypeBar({required this.controller, required this.onSend});

  final TextEditingController controller;
  final void Function([String? text]) onSend;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final reply in const ['On my way', 'Give me 5', 'Driving'])
              ActionChip(label: Text(reply), onPressed: () => onSend(reply)),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('call-reply'),
                controller: controller,
                textInputAction: TextInputAction.send,
                onSubmitted: (value) => onSend(value),
                decoration: const InputDecoration(hintText: 'Reply'),
              ),
            ),
            IconButton(onPressed: () => onSend(), icon: const Icon(Icons.send)),
          ],
        ),
      ],
    );
  }
}
