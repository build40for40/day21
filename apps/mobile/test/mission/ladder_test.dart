import 'package:flutter_test/flutter_test.dart';
import 'package:day21/mission/ladder.dart';

final now = DateTime.utc(2026, 11, 30, 9);

DateTime at(int hour, [int minute = 0, int second = 0]) =>
    DateTime.utc(2026, 11, 30, hour, minute, second);

List<RungKind> kinds(List<Rung> rungs) => [for (final r in rungs) r.kind];

void expectHotterAndCloser(List<Rung> rungs) {
  for (var i = 1; i < rungs.length; i++) {
    expect(
      rungs[i].at.isBefore(rungs[i - 1].at),
      isFalse,
      reason: 'rungs are in time order',
    );
    expect(rungs[i].heat, greaterThanOrEqualTo(rungs[i - 1].heat));
  }
  final nudges = rungs.where((r) => r.kind == RungKind.nudge && !r.isSlot);
  final times = [for (final n in nudges) n.at];
  for (var i = 2; i < times.length; i++) {
    final before = times[i - 1].difference(times[i - 2]);
    final after = times[i].difference(times[i - 1]);
    expect(after, lessThanOrEqualTo(before), reason: 'nudges get closer');
  }
}

void main() {
  group('a mission due in 24 hours', () {
    final deadline = now.add(const Duration(hours: 24));
    final lastSafe = deadline.subtract(const Duration(minutes: 30));
    final rungs = ladder(
      now: now,
      deadline: deadline,
      lastSafeMoment: lastSafe,
    );

    test('checks in after half an hour', () {
      expect(rungs.first, Rung(kind: RungKind.checkIn, at: at(9, 30), heat: 0));
    });

    test('starts nudging four hours before the last safe moment', () {
      final nudges = rungs.where((r) => r.kind == RungKind.nudge).toList();
      expect(nudges.first.at, lastSafe.subtract(const Duration(hours: 4)));
      expect(nudges.length, greaterThanOrEqualTo(4));
      expect(nudges.length, lessThanOrEqualTo(maxNudges + 1));
      for (var i = 1; i < nudges.length; i++) {
        expect(
          nudges[i].at.difference(nudges[i - 1].at),
          greaterThanOrEqualTo(minNudgeGap),
        );
      }
    });

    test('makes the final call at the last safe moment, then twice more', () {
      final calls = rungs.where((r) => r.kind == RungKind.finalCall).toList();
      expect(calls.first.at, lastSafe);
      expect(calls, hasLength(1 + finalCallRepeats));
      expect(calls.last.at, lastSafe.add(const Duration(minutes: 20)));
      expect(calls.every((c) => c.at.isBefore(deadline)), isTrue);
    });

    test('gets hotter and closer together', () {
      expectHotterAndCloser(rungs);
      expect(rungs.last.heat, greaterThan(3));
    });
  });

  group('a mission due in 4 hours', () {
    final deadline = now.add(const Duration(hours: 4));
    final lastSafe = deadline.subtract(const Duration(minutes: 30));
    final rungs = ladder(
      now: now,
      deadline: deadline,
      lastSafeMoment: lastSafe,
    );

    test('shrinks the final window to three quarters of the lead', () {
      final firstNudge = rungs.firstWhere((r) => r.kind == RungKind.nudge);
      // 3.5 hours of lead, so the nudges start 2 hours 37.5 minutes before.
      expect(firstNudge.at, at(9, 52, 30));
    });

    test('still checks in, then nudges, then calls', () {
      expect(kinds(rungs).first, RungKind.checkIn);
      expect(rungs.first.at, at(9, 30));
      expect(kinds(rungs), contains(RungKind.nudge));
      expect(
        rungs.where((r) => r.kind == RungKind.finalCall).first.at,
        at(12, 30),
      );
      expectHotterAndCloser(rungs);
    });
  });

  group('a mission due in 15 minutes', () {
    final deadline = now.add(const Duration(minutes: 15));
    final lastSafe = now.add(const Duration(minutes: 5));
    final rungs = ladder(
      now: now,
      deadline: deadline,
      lastSafeMoment: lastSafe,
    );

    test('skips the check-in and goes straight for the call', () {
      expect(kinds(rungs), isNot(contains(RungKind.checkIn)));
      expect(rungs.where((r) => r.kind == RungKind.nudge), isEmpty);
      expect(
        rungs.first,
        Rung(kind: RungKind.finalCall, at: at(9, 5), heat: 1),
      );
    });

    test('rings again before the deadline, a few minutes apart', () {
      final calls = rungs.where((r) => r.kind == RungKind.finalCall).toList();
      expect(
        [for (final c in calls) c.at],
        [at(9, 5), at(9, 8, 20), at(9, 11, 40)],
      );
    });
  });

  test('calls straight away when the last safe moment has already gone', () {
    final rungs = ladder(
      now: now,
      deadline: now.add(const Duration(minutes: 40)),
      lastSafeMoment: now.subtract(const Duration(minutes: 10)),
    );
    expect(rungs.first.kind, RungKind.finalCall);
    expect(rungs.first.at, now);
  });

  test('has nothing left once the deadline has passed', () {
    expect(ladder(now: now, deadline: now, lastSafeMoment: now), isEmpty);
  });

  group('a committed slot', () {
    final deadline = at(18);
    final lastSafe = at(17);

    test('replaces the check-in and stays quiet until the slot', () {
      final rungs = ladder(
        now: now,
        deadline: deadline,
        lastSafeMoment: lastSafe,
        committedSlot: at(13),
      );
      expect(kinds(rungs), isNot(contains(RungKind.checkIn)));
      expect(
        rungs.first,
        Rung(kind: RungKind.nudge, at: at(13), heat: 0, isSlot: true),
      );
    });

    test('once missed, nudges come hotter and closer until the final call', () {
      // The slot was 13:00 and it's now 14:10: she missed it.
      final rungs = ladder(
        now: at(14, 10),
        deadline: deadline,
        lastSafeMoment: lastSafe,
        committedSlot: at(13),
      );
      expect(kinds(rungs), isNot(contains(RungKind.checkIn)));
      final nudges = rungs.where((r) => r.kind == RungKind.nudge).toList();
      expect(nudges, isNotEmpty);
      expect(nudges.first.at.isAfter(at(14, 10)), isTrue);
      expect(nudges.first.heat, greaterThan(0));
      expectHotterAndCloser(rungs);
      expect(
        rungs.where((r) => r.kind == RungKind.finalCall).first.at,
        lastSafe,
      );
    });

    test('is ignored when it falls after the last safe moment', () {
      final rungs = ladder(
        now: now,
        deadline: deadline,
        lastSafeMoment: lastSafe,
        committedSlot: at(17, 30),
      );
      expect(rungs.any((r) => r.isSlot), isFalse);
      expect(rungs.first.kind, RungKind.checkIn);
    });
  });

  group('callBackAt', () {
    test('rings back in three minutes', () {
      expect(callBackAt(now: now, deadline: at(12)), at(9, 3));
    });

    test('rings back sooner when the deadline is close', () {
      expect(callBackAt(now: now, deadline: at(9, 2)), at(9, 1));
    });

    test('gives up after the deadline', () {
      expect(callBackAt(now: at(12, 1), deadline: at(12)), isNull);
    });
  });

  test('currentRung is the last one that has fired', () {
    final rungs = ladder(now: now, deadline: at(18), lastSafeMoment: at(17));
    expect(currentRung(rungs, at(9, 10)), isNull);
    expect(currentRung(rungs, at(9, 31))?.kind, RungKind.checkIn);
    expect(currentRung(rungs, at(17, 1))?.kind, RungKind.finalCall);
    expect(currentRung(rungs, at(17, 1))?.apiName, 'final_call');
  });
}
