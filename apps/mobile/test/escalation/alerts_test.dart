import 'package:flutter_test/flutter_test.dart';
import 'package:day21/escalation/alerts.dart';
import 'package:day21/handlers/handler.dart';
import 'package:day21/handlers/handlers.dart';
import 'package:day21/mission/ladder.dart';
import 'package:day21/mission/uk_time.dart';

import '../support/fixtures.dart';

void main() {
  setUpAll(initUkTime);

  final mission = maya();
  final rungs = ladder(
    now: briefedAt,
    deadline: mission.dossier.deadline,
    lastSafeMoment: mission.dossier.lastSafeMoment,
  );

  test('one alert per rung, in the handler\'s words', () {
    final alerts = alertsFor(mission, juniper, rungs);
    expect(alerts, hasLength(rungs.length));
    expect(alerts.first.title, 'Juniper · SILVER KITE');
    expect(alerts.first.payload.action, AlertAction.checkIn);
    expect(alerts.first.channel.id, 'day21_spy_check_in');
    expect(
      [for (final a in alerts) a.id],
      [for (var i = 1; i <= rungs.length; i++) i],
    );
    for (final alert in alerts) {
      expect(alert.body, isNot(contains('{')), reason: 'placeholders filled');
    }
  });

  test('no nudge repeats inside a mission while the pool lasts', () {
    final nudges = [
      for (final a in alertsFor(mission, hale, rungs))
        if (a.channel.rung == LineRung.nudge) a.body,
    ];
    expect(nudges.length, greaterThanOrEqualTo(3));
    final pool = hale.lines[LineRung.nudge].length;
    final fresh = nudges.take(pool).toList();
    expect(fresh.toSet(), hasLength(fresh.length));
  });

  test('rescheduling the same mission picks the same lines', () {
    final first = [for (final a in alertsFor(mission, juniper, rungs)) a.body];
    final again = [for (final a in alertsFor(mission, juniper, rungs)) a.body];
    expect(again, first);
  });

  test('the final call takes over the screen and opens the call', () {
    final finals = alertsFor(
      mission,
      hale,
      rungs,
    ).where((a) => a.fullScreen).toList();
    expect(finals, isNotEmpty);
    expect(finals.first.at, mission.dossier.lastSafeMoment);
    expect(finals.first.payload.encode(), 'call:m1:final_call');
    expect(finals.first.channel.id, 'day21_hale_final_call');
  });

  test('the original cast, with a second spy', () {
    expect(
      [for (final h in handlers) (h.id, h.name, h.pack)],
      [
        ('spy', 'Juniper', 'spy'),
        ('hale', 'Hale', 'spy'),
        ('ship', 'ORLA', 'ship'),
        ('gaffer', 'Gaffer Moss', 'gaffer'),
        ('quest', 'Old Bramble', 'quest'),
      ],
    );
    expect(orla.address, 'Captain');
  });

  test('one channel per handler per rung, voiced once audio is bundled', () {
    final channels = channelsFor(handlers);
    expect(channels, hasLength(handlers.length * notifiedRungs.length));
    expect(channels.map((c) => c.id).toSet(), hasLength(channels.length));
    expect(channels.first.name, 'Juniper: check-ins');
    expect(channels.every((c) => c.sound == null), isTrue);
  });

  test('payloads round trip, and strangers are ignored', () {
    final payload = AlertPayload.parse('call:m1:call_back');
    expect(payload?.action, AlertAction.call);
    expect(payload?.missionId, 'm1');
    expect(payload?.rung, 'call_back');
    expect(AlertPayload.parse('checkIn:m1')?.action, AlertAction.checkIn);
    expect(AlertPayload.parse('checkIn:m1')?.encode(), 'checkIn:m1');
    expect(AlertPayload.parse('something else'), isNull);
    expect(AlertPayload.parse(null), isNull);
  });

  test('the call back rings as a call', () {
    final alert = callBackAlert(mission, juniper, briefedAt);
    expect(alert.id, callBackAlertId);
    expect(alert.fullScreen, isTrue);
    expect(alert.payload.rung, 'call_back');
    expect(alert.channel.id, 'day21_spy_call_back');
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
    final picker = LinePicker(juniper.lines, 'mission-1');
    final pool = juniper.lines[LineRung.nudge];
    final firstRound = [for (final _ in pool) picker.next(LineRung.nudge)];
    expect(firstRound.toSet(), pool.toSet());
    expect(picker.next(LineRung.nudge), firstRound.first);
  });
}
