import 'dart:math' as math;

/// The escalation ladder: when the handler gets in touch and how hot they
/// are. Pure, so every rule is tested without a phone.
enum RungKind {
  /// "When can you slot this in?" Early on, and only without a slot.
  checkIn,

  /// A notification that gets hotter and closer to the next one each time.
  nudge,

  /// The full screen mission call at the last safe moment, repeated until
  /// the deadline or until they're done.
  finalCall,
}

class Rung {
  const Rung({
    required this.kind,
    required this.at,
    required this.heat,
    this.isSlot = false,
  });

  final RungKind kind;
  final DateTime at;

  /// 0 is calm. Each rung after the first is at least as hot as the last.
  final int heat;

  /// This nudge is the slot they committed to.
  final bool isSlot;

  /// The rung name the Worker's handler prompt knows.
  String get apiName => switch (kind) {
    RungKind.checkIn => 'check_in',
    RungKind.nudge => 'nudge',
    RungKind.finalCall => 'final_call',
  };

  @override
  bool operator ==(Object other) =>
      other is Rung &&
      other.kind == kind &&
      other.at == at &&
      other.heat == heat &&
      other.isSlot == isSlot;

  @override
  int get hashCode => Object.hash(kind, at, heat, isSlot);

  @override
  String toString() =>
      'Rung(${kind.name}, ${at.toUtc().toIso8601String()}, heat $heat'
      '${isSlot ? ', slot' : ''})';
}

/// How long before the last safe moment the nudges start, unless they picked
/// a slot. Shrunk for short missions.
const defaultFinalWindow = Duration(hours: 4);

/// Nudges are never closer together than this.
const minNudgeGap = Duration(minutes: 5);

/// At most this many nudges before the final call.
const maxNudges = 6;

/// How many times the final call rings again before the deadline.
const finalCallRepeats = 2;

/// Missions shorter than this skip the check-in and go straight to nudges.
const checkInThreshold = Duration(hours: 1);

/// Every rung still to come for a mission, in time order.
///
/// - A **check-in** shortly after the brief, if the mission is at least an
///   hour away and they haven't committed to a slot.
/// - **Nudges** from the slot they committed to (or from the start of the
///   final window, which is [finalWindow] before the last safe moment,
///   shrunk to three quarters of the time left for short missions), each one
///   hotter and halving the gap to the final call.
/// - The **final call** at the last safe moment, then again up to
///   [finalCallRepeats] times before the deadline.
///
/// Rungs before [now] are left out, so after a missed slot only the hotter
/// nudges are left. A slot after the last safe moment is ignored, since it
/// would be too late.
List<Rung> ladder({
  required DateTime now,
  required DateTime deadline,
  required DateTime lastSafeMoment,
  DateTime? committedSlot,
  Duration finalWindow = defaultFinalWindow,
}) {
  if (!deadline.isAfter(now)) return const [];
  final finalAt = _clamp(lastSafeMoment, now, deadline);
  final lead = finalAt.difference(now);
  // A slot counts even once it has passed: missing it is what turns the
  // nudges up.
  final slot = committedSlot != null && committedSlot.isBefore(finalAt)
      ? committedSlot
      : null;

  final rungs = <Rung>[];
  if (slot == null && lead >= checkInThreshold) {
    rungs.add(
      Rung(
        kind: RungKind.checkIn,
        at: now.add(_min(const Duration(minutes: 30), lead ~/ 4)),
        heat: 0,
      ),
    );
  }

  final window = _min(finalWindow, lead * 3 ~/ 4);
  final nudgeStart = slot ?? finalAt.subtract(window);
  var heat = slot == null ? 1 : 0;
  if (slot != null) {
    rungs.add(Rung(kind: RungKind.nudge, at: slot, heat: 0, isSlot: true));
    heat = 1;
  } else if (window >= minNudgeGap) {
    rungs.add(Rung(kind: RungKind.nudge, at: nudgeStart, heat: heat++));
  }
  var gap = finalAt.difference(nudgeStart) ~/ 2;
  var count = 0;
  while (gap >= minNudgeGap && count < maxNudges) {
    rungs.add(
      Rung(kind: RungKind.nudge, at: finalAt.subtract(gap), heat: heat++),
    );
    gap = gap ~/ 2;
    count++;
  }

  rungs.add(Rung(kind: RungKind.finalCall, at: finalAt, heat: heat++));
  final tail = deadline.difference(finalAt);
  final repeatGap = _clampDuration(
    tail ~/ (finalCallRepeats + 1),
    const Duration(minutes: 2),
    const Duration(minutes: 10),
  );
  for (var i = 1; i <= finalCallRepeats; i++) {
    final at = finalAt.add(repeatGap * i);
    if (!at.isBefore(deadline)) break;
    rungs.add(Rung(kind: RungKind.finalCall, at: at, heat: heat++));
  }

  return [
    for (final rung in rungs)
      if (!rung.at.isBefore(now)) rung,
  ]..sort((a, b) => a.at.compareTo(b.at));
}

/// When the handler rings back after they hang up mid mission: three
/// minutes on, or sooner if the deadline is closer than that. Null once the
/// deadline has passed.
DateTime? callBackAt({required DateTime now, required DateTime deadline}) {
  if (!deadline.isAfter(now)) return null;
  final wait = _min(const Duration(minutes: 3), deadline.difference(now) ~/ 2);
  return now.add(wait);
}

/// The rung the mission is on at [now]: the last one that has fired since
/// the brief, or null before the first.
Rung? currentRung(List<Rung> sinceBrief, DateTime now) {
  Rung? current;
  for (final rung in sinceBrief) {
    if (rung.at.isAfter(now)) break;
    current = rung;
  }
  return current;
}

DateTime _clamp(DateTime value, DateTime low, DateTime high) =>
    value.isBefore(low) ? low : (value.isAfter(high) ? high : value);

Duration _min(Duration a, Duration b) => a < b ? a : b;

Duration _clampDuration(Duration value, Duration low, Duration high) =>
    Duration(
      microseconds: math.min(
        math.max(value.inMicroseconds, low.inMicroseconds),
        high.inMicroseconds,
      ),
    );
