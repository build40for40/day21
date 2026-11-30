import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../api/api_client.dart';
import '../handlers/handler.dart';
import '../handlers/handlers.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import '../services.dart';
import '../voice/call_metrics.dart';
import '../voice/voice_service.dart';
import 'bezel.dart';
import 'theme.dart';

/// A call with the handler. Takes over the screen like a phone call and
/// runs one of three stages: `capture` (the briefing), `check_in` (while
/// the mission is live) or `final` (closing it out). It ends when the
/// handler does what the stage is for, or when they hang up.
class CallScreen extends StatefulWidget {
  const CallScreen({
    super.key,
    required this.controller,
    required this.stage,
    this.mission,
    this.userCalled = false,
    this.purpose = '',
    this.knownSuccess = false,
  });

  final MissionController controller;
  final String stage;

  /// The open mission. Null for the briefing.
  final Mission? mission;

  /// They rang the handler, rather than answering an alarm.
  final bool userCalled;

  /// Why the handler booked this check-in.
  final String purpose;

  /// They've already said it's done: the handler goes straight to the
  /// closing script.
  final bool knownSuccess;

  /// Opens the right call for the open mission at the app's current time.
  static Future<void> openFor(
    MissionController controller,
    NavigatorState navigator, {
    String? stage,
    bool userCalled = false,
    String purpose = '',
    bool knownSuccess = false,
  }) {
    final mission = controller.mission;
    return navigator.push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CallScreen(
          controller: controller,
          mission: mission,
          stage: mission == null
              ? 'capture'
              : stage ?? mission.stageAt(controller.now),
          userCalled: userCalled,
          purpose: purpose,
          knownSuccess: knownSuccess,
        ),
      ),
    );
  }

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  MissionController get _c => widget.controller;

  late final Handler _pack = widget.mission == null
      ? _c.handler ?? mum
      : handlerById(widget.mission!.handlerId);
  late final VoiceService _call = _c.services.callFor(
    CallSetup(
      handlerId: _pack.id,
      stage: widget.stage,
      mission: widget.mission,
      recentTitles: _c.recentTitles,
      firstCall: _c.history.isEmpty,
      userCalled: widget.userCalled,
      purpose: widget.purpose,
      knownSuccess: widget.knownSuccess,
      typed: _c.typedCalls,
    ),
    () => _c.now,
  );
  late final CallMetrics _metrics = CallMetrics(provider: _call.provider);
  final _typed = TextEditingController();
  StreamSubscription<VoiceSnapshot>? _states;
  TurnEvent? _handled;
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
    _states = _call.states.listen((state) {
      _metrics.record(state);
      if (!mounted) return;
      setState(() {});
      final result = state.result;
      if (result != null && !identical(result, _handled)) {
        _handled = result;
        unawaited(_onResult(result));
      }
    });
    _metrics.start();
    unawaited(_call.connect());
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
    debugPrint('day21.call_metrics ${jsonEncode(_metrics.summary())}');
    _tick?.cancel();
    unawaited(_states?.cancel());
    unawaited(_call.dispose());
    unawaited(_wakelock(false));
    _typed.dispose();
    super.dispose();
  }

  void _sendTyped([String? text]) {
    final words = (text ?? _typed.text).trim();
    if (words.isEmpty) return;
    _typed.clear();
    unawaited(_call.sendText(words));
  }

  /// The handler used its tool: act on it once its last words have played.
  Future<void> _onResult(TurnEvent result) async {
    if (_ending) return;
    if (result is TurnEndCall && result.outcome == 'done') {
      await _call.finishSpeaking();
      // No closing script on the way: file the win anyway.
      if (!await _call.closeOut()) await _close(success: true);
      return;
    }
    _ending = true;
    await _call.finishSpeaking();
    switch (result) {
      case TurnMission(:final mission):
        await _c.accept(mission);
      case TurnEndCall(:final outcome, :final note, :final nextCheckIn):
        if (outcome == 'stood_down') {
          await _c.standDown(line: _call.lastAssistantLine);
        } else {
          await _c.logCall(note: note, nextCheckIn: nextCheckIn);
        }
      case TurnClose(:final success, :final debrief):
        await _c.close(success: success, debriefLine: debrief);
      default:
        break;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _close({required bool success}) async {
    if (_ending) return;
    _ending = true;
    await _c.close(success: success);
    if (mounted) Navigator.of(context).pop();
  }

  /// They say it's done. The handler closes it out; if HQ can't be
  /// reached, it's filed anyway.
  Future<void> _done() async {
    if (!await _call.reportDone()) await _close(success: true);
  }

  Future<void> _hangUp() async {
    if (_ending) return;
    if (widget.knownSuccess && (_c.mission?.isOpen ?? false)) {
      await _close(success: true);
      return;
    }
    _ending = true;
    if (mounted) Navigator.of(context).pop();
  }

  String get _status {
    final call = _call.state;
    if (call.error != null) return call.error!;
    final result = call.result;
    if (result != null) {
      return switch (result) {
        TurnMission() => 'Mission filed',
        TurnClose(:final success) =>
          success ? 'Mission accomplished' : 'Mission closed',
        _ => 'Signing off',
      };
    }
    final connecting =
        call.connection == VoiceConnection.connecting ||
        call.connection == VoiceConnection.idle;
    if (!call.handsFree) {
      if (connecting || call.assistant == AssistantActivity.thinking) {
        return 'Connecting';
      }
      return call.assistant == AssistantActivity.speaking
          ? '${_pack.name} is talking'
          : 'Your turn. Type or tap a reply.';
    }
    if (call.micTrouble) return 'Mic trouble. Type instead.';
    if (call.connection == VoiceConnection.connecting) return 'Connecting';
    if (call.connection == VoiceConnection.reconnecting) return 'Reconnecting';
    if (call.userSpeaking) return 'Listening to you';
    return switch (call.assistant) {
      AssistantActivity.thinking => '${_pack.name} is thinking',
      AssistantActivity.speaking => '${_pack.name} is talking',
      _ => 'Go ahead, ${_pack.name} is listening',
    };
  }

  String get _heading => switch (_call.stage) {
    'capture' => 'Briefing',
    'final' => 'Debrief · ${widget.mission?.title ?? ''}',
    _ => 'Check-in · ${widget.mission?.title ?? ''}',
  };

  List<String> get _quickReplies => switch (_call.stage) {
    'capture' => const [
      'Fill the car up before I leave at 7 tomorrow morning',
      'Post my parcel, the shop shuts in 20 minutes',
    ],
    'final' => const ["It's done", 'Not done', "I'm on it right now"],
    _ => const ['On it now', 'Not started', 'Ring me in 10', 'Stand down'],
  };

  @override
  Widget build(BuildContext context) {
    final call = _call.state;
    final text = Theme.of(context).textTheme;
    final lines = [
      ...call.lines,
      if (call.reply.isNotEmpty) CallLine.handler(call.reply),
    ];
    final recent = lines.length > 6 ? lines.sublist(lines.length - 6) : lines;
    final elapsed = DateTime.now().difference(_startedAt);
    final typing = call.canType;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_hangUp());
      },
      child: Scaffold(
        backgroundColor: Spectrum.black,
        body: Blueprint(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Text(_pack.callLabel.toUpperCase(), style: Spectrum.file),
                  const SizedBox(height: 12),
                  Bezel(
                    size: 150,
                    child: Text(
                      _pack.name,
                      style: text.headlineLarge?.copyWith(fontSize: 30),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '$_heading · ${countdown(elapsed)}',
                    key: const Key('call-heading'),
                    textAlign: TextAlign.center,
                    style: Spectrum.file.copyWith(letterSpacing: 0.4),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _status,
                    key: const Key('call-status'),
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(color: Spectrum.muted),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView(
                      reverse: true,
                      children: [
                        for (final line in recent.reversed) _Bubble(line: line),
                      ],
                    ),
                  ),
                  if (call.partial.isNotEmpty)
                    Text(
                      '"${call.partial}"',
                      style: text.bodyMedium?.copyWith(color: Spectrum.muted),
                    ),
                  if (typing)
                    _TypeBar(
                      controller: _typed,
                      replies: _quickReplies,
                      onSend: _sendTyped,
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          key: const Key('hang-up'),
                          style: FilledButton.styleFrom(
                            backgroundColor: Spectrum.red,
                            foregroundColor: Spectrum.bone,
                          ),
                          onPressed: _hangUp,
                          icon: const Icon(Icons.call_end),
                          label: const Text('Hang up'),
                        ),
                      ),
                      if (_call.stage != 'capture' && !widget.knownSuccess) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('done'),
                            style: FilledButton.styleFrom(
                              backgroundColor: Spectrum.brass,
                              foregroundColor: Spectrum.black,
                            ),
                            onPressed: _ending || call.result != null
                                ? null
                                : _done,
                            icon: const Icon(Icons.check),
                            label: const Text("It's done"),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The handler's lines are her voice, in italic serif with no bubble; yours
/// sit in a grey bubble on the right.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.line});

  final CallLine line;

  @override
  Widget build(BuildContext context) {
    final handler = line.fromHandler;
    return Align(
      alignment: handler ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: handler
            ? const EdgeInsets.only(right: 24)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: handler
            ? null
            : const BoxDecoration(
                color: Spectrum.raised,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(4),
                ),
              ),
        child: Text(
          line.text,
          style: handler
              ? Spectrum.voice
              : Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}

class _TypeBar extends StatelessWidget {
  const _TypeBar({
    required this.controller,
    required this.replies,
    required this.onSend,
  });

  final TextEditingController controller;
  final List<String> replies;
  final void Function([String? text]) onSend;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              for (final reply in replies)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    label: Text(reply),
                    onPressed: () => onSend(reply),
                  ),
                ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('call-reply'),
                controller: controller,
                textInputAction: TextInputAction.send,
                onSubmitted: (value) => onSend(value),
                decoration: const InputDecoration(hintText: 'Type a reply'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: () => onSend(),
              style: IconButton.styleFrom(
                backgroundColor: Spectrum.brass,
                foregroundColor: Spectrum.black,
              ),
              icon: const Icon(Icons.arrow_upward),
            ),
          ],
        ),
      ],
    );
  }
}
