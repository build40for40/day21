import 'package:flutter_test/flutter_test.dart';
import 'package:day21/escalation/alerts.dart';
import 'package:day21/handlers/handler.dart';
import 'package:day21/handlers/handlers.dart';
import 'package:day21/mission/uk_time.dart';

import '../support/fixtures.dart';

void main() {
  setUpAll(initUkTime);

  final mission = maya();

  test('one alarm per check-in, then the closing call and the deadline', () {
    final alerts = alertsFor(mission, mum, briefedAt);
    expect(
      [for (final a in alerts) (a.id, a.at, a.payload.encode())],
      [
        (1, DateTime.utc(2026, 11, 30, 13), 'call:m1:check_in:0'),
        (2, DateTime.utc(2026, 11, 30, 15, 20), 'call:m1:check_in:1'),
        (100, DateTime.utc(2026, 11, 30, 15, 58), 'call:m1:final'),
        (101, DateTime.utc(2026, 11, 30, 16), 'call:m1:final'),
      ],
    );
    expect(alerts.first.title, 'Mum · SILVER KITE');
    expect(alerts.first.body, 'Mum. Is the car back, Agent?');
    expect(alerts.first.channel.id, 'mum_check_in_call');
    expect(alerts[2].channel.id, 'mum_final_call');
    for (final alert in alerts) {
      expect(alert.body, isNotEmpty);
      expect(alert.body, isNot(contains('{')), reason: 'placeholders filled');
    }
  });

  test('a check-in with no line of its own borrows one from the handler', () {
    final alert = alertsFor(mission, mum, briefedAt)[1];
    expect([
      for (final line in mum.lines[LineRung.checkIn])
        fillLine(
          line,
          codename: 'SILVER KITE',
          objective: 'Pick up Maya from Little Acorns',
          time: '16:00',
        ),
    ], contains(alert.body));
  });

  test('alarms that have already gone are left out', () {
    final later = alertsFor(mission, mum, DateTime.utc(2026, 11, 30, 15, 59));
    expect([for (final a in later) a.id], [101]);
    expect(alertsFor(mission, mum, DateTime.utc(2026, 11, 30, 16)), isEmpty);
  });

  test('rescheduling the same mission picks the same lines', () {
    final first = [for (final a in alertsFor(mission, mum, briefedAt)) a.body];
    final again = [for (final a in alertsFor(mission, mum, briefedAt)) a.body];
    expect(again, first);
  });

  test('one channel per handler per kind of call', () {
    final channels = channelsFor(handlers);
    expect(channels, hasLength(handlers.length * notifiedRungs.length));
    expect(channels.map((c) => c.id).toSet(), hasLength(channels.length));
    expect(channels.first.name, 'Mum: check-ins');
    expect(channels.every((c) => c.sound == null), isTrue);
  });

  test('payloads round trip, and strangers are ignored', () {
    final payload = AlertPayload.parse('call:m1:check_in:2');
    expect(payload?.missionId, 'm1');
    expect(payload?.stage, 'check_in');
    expect(payload?.checkIn, 2);
    expect(payload?.encode(), 'call:m1:check_in:2');
    expect(AlertPayload.parse('call:m1:final')?.stage, 'final');
    expect(AlertPayload.parse('call:m1:final_call'), isNull);
    expect(AlertPayload.parse('something else'), isNull);
    expect(AlertPayload.parse(null), isNull);
  });

  group('every line', () {
    final all = [
      for (final h in handlers)
        for (final rung in LineRung.values)
          for (final line in h.lines[rung]) (h.id, rung, line),
    ];

    test('exists for every rung', () {
      for (final h in handlers) {
        for (final rung in LineRung.values) {
          expect(h.lines[rung], isNotEmpty, reason: '${h.id} ${rung.name}');
        }
      }
    });

    test('calls her Agent, never anything gendered', () {
      final gendered = RegExp(
        r'\b(girl|boy|lady|sir|madam|mate|son|love)\b',
        caseSensitive: false,
      );
      for (final (id, rung, line) in all) {
        expect(gendered.hasMatch(line), isFalse, reason: '$id ${rung.name}');
      }
    });

    test('never invents a number anyone could act on', () {
      for (final (id, rung, line) in all) {
        expect(
          line,
          isNot(matches(RegExp(r'[0-9%]'))),
          reason: '$id ${rung.name}',
        );
      }
    });

    test('has no dashes mid sentence', () {
      for (final (id, rung, line) in all) {
        expect(line, isNot(contains(' - ')), reason: '$id ${rung.name}');
        expect(line, isNot(contains('—')), reason: '$id ${rung.name}');
      }
    });

    test('gets shorter as it escalates', () {
      double average(Handler h, LineRung rung) {
        final pool = h.lines[rung];
        return pool.fold(0, (sum, l) => sum + l.length) / pool.length;
      }

      for (final h in handlers) {
        expect(
          average(h, LineRung.finalCall),
          lessThan(average(h, LineRung.checkIn)),
          reason: h.id,
        );
      }
    });
  });

  test('LinePicker cycles a pool without repeats, then starts again', () {
    final picker = LinePicker(mum.lines, 'mission-1');
    final pool = mum.lines[LineRung.nudge];
    final firstRound = [for (final _ in pool) picker.next(LineRung.nudge)];
    expect(firstRound.toSet(), pool.toSet());
    expect(picker.next(LineRung.nudge), firstRound.first);
  });
}
