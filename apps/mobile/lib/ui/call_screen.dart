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
  late final MissionSession _session = MissionSession(
    api: _c.services.api,
    handlerId: _pack.id,
    stage: widget.stage,
    mission: widget.mission,
    recentTitles: _c.recentTitles,
    firstCall: _c.history.isEmpty,
    userCalled: widget.userCalled,
    purpose: widget.purpose,
    knownSuccess: widget.knownSuccess,
    clock: () => _c.now,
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
      final result = state.result;
      if (state.phase == CallPhase.complete && result != null) {
        unawaited(_onResult(result));
      }
    });
    unawaited(_connect());
  }

  Future<void> _connect() async {
    final voice = _c.services.voice;
    if (!_c.typedCalls && voice != null && await voice.isReady()) {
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
    if (_session.state.busy) _session.interrupt();
    unawaited(_session.send(words));
  }

  /// The handler used its tool: act on it once its last words have played.
  Future<void> _onResult(TurnEvent result) async {
    if (_ending) return;
    if (result is TurnEndCall && result.outcome == 'done') {
      await _spoken();
      await _session.closeOut();
      // No closing script came back: file the win anyway.
      if (_session.state.result is! TurnClose) await _close(success: true);
      return;
    }
    _ending = true;
    await _spoken();
    switch (result) {
      case TurnMission(:final mission):
        await _c.accept(mission);
      case TurnEndCall(:final outcome, :final note, :final nextCheckIn):
        if (outcome == 'stood_down') {
          await _c.standDown(line: _session.lastHandlerLine);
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

  /// Waits for the handler to start and finish saying its last line.
  Future<void> _spoken() async {
    final loop = _loop;
    if (loop == null) {
      // A typed call: leave the last line up long enough to read.
      final words = (_session.lastHandlerLine ?? '').split(' ').length;
      await Future<void>.delayed(
        Duration(milliseconds: (words * 300).clamp(1500, 9000)),
      );
      return;
    }
    // Give the loop a beat to take the last line, then let every sentence
    // of it play out, however long the read-back is.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await loop.finishSpeaking().timeout(
      const Duration(minutes: 3),
      onTimeout: () {},
    );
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
    if (_session.state.busy) _session.interrupt();
    unawaited(_loop?.silence());
    await _session.send("It's done.");
    if (_session.state.phase == CallPhase.failed) await _close(success: true);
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
    final call = _session.state;
    if (call.phase == CallPhase.failed) {
      return call.error?.friendly ?? 'Line trouble';
    }
    if (call.phase == CallPhase.complete) {
      return switch (call.result) {
        TurnMission() => 'Mission filed',
        TurnClose(:final success) =>
          success ? 'Mission accomplished' : 'Mission closed',
        _ => 'Signing off',
      };
    }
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

  String get _heading => switch (_session.stage) {
    'capture' => 'Briefing',
    'final' => 'Debrief · ${widget.mission?.title ?? ''}',
    _ => 'Check-in · ${widget.mission?.title ?? ''}',
  };

  List<String> get _quickReplies => switch (_session.stage) {
    'capture' => const [
      'Fill the car up before I leave at 7 tomorrow morning',
      'Post my parcel, the shop shuts in 20 minutes',
    ],
    'final' => const ["It's done", 'Not done', "I'm on it right now"],
    _ => const ['On it now', 'Not started', 'Ring me in 10', 'Stand down'],
  };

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
    final typing = _loop == null || _voice.status == VoiceStatus.failed;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_hangUp());
      },
      child: Scaffold(
        backgroundColor: Spectrum.black,
        body: SafeArea(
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
                    style: text.headlineLarge?.copyWith(fontSize: 34),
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
                if (_voice.partial.isNotEmpty)
                  Text(
                    '"${_voice.partial}"',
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
                    if (_session.stage != 'capture' &&
                        !widget.knownSuccess) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          key: const Key('done'),
                          style: FilledButton.styleFrom(
                            backgroundColor: Spectrum.brass,
                            foregroundColor: Spectrum.black,
                          ),
                          onPressed: _ending || call.phase == CallPhase.complete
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
