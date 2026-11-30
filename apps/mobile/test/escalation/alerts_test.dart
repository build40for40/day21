import 'package:flutter_test/flutter_test.dart';
import 'package:day21/escalation/alerts.dart';
import 'package:day21/handlers/packs.dart';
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
    final alerts = alertsFor(mission, spyPack, rungs);
    expect(alerts, hasLength(rungs.length));
    expect(alerts.first.title, 'Juniper · SILVER KITE');
    expect(alerts.first.body, contains('When can you slot it in?'));
    expect(alerts.first.payload.action, AlertAction.checkIn);
    expect(
      [for (final a in alerts) a.id],
      [for (var i = 1; i <= rungs.length; i++) i],
    );
  });

  test('nudges heat up and name the last safe moment in UK time', () {
    final nudges = alertsFor(
      mission,
      gafferPack,
      rungs,
    ).where((a) => a.payload.action == AlertAction.mission).toList();
    expect(nudges.first.body, contains('15:30'));
    expect(
      nudges.last.body,
      gafferPack.lines.nudges.last.replaceAll(
        '{objective}',
        mission.dossier.objective,
      ),
    );
  });

  test('the final call takes over the screen and opens the call', () {
    final finals = alertsFor(
      mission,
      shipPack,
      rungs,
    ).where((a) => a.fullScreen).toList();
    expect(finals, isNotEmpty);
    expect(finals.first.at, mission.dossier.lastSafeMoment);
    expect(finals.first.payload.encode(), 'call:m1:final_call');
  });

  test('payloads round trip, and strangers are ignored', () {
    final payload = AlertPayload.parse('call:m1:call_back');
    expect(payload?.action, AlertAction.call);
    expect(payload?.missionId, 'm1');
    expect(payload?.rung, 'call_back');
    expect(AlertPayload.parse('checkIn:m1')?.action, AlertAction.checkIn);
    expect(AlertPayload.parse('something else'), isNull);
    expect(AlertPayload.parse(null), isNull);
  });

  test('every pack has a line for every rung, with no dashes mid sentence', () {
    for (final pack in handlerPacks) {
      final lines = pack.lines;
      final all = [
        lines.checkIn,
        lines.slot,
        ...lines.nudges,
        lines.finalCall,
        lines.callBack,
        lines.debrief,
        lines.standDown,
      ];
      for (final line in all) {
        expect(line, isNotEmpty);
        expect(line, isNot(contains(' - ')), reason: pack.id);
        expect(line, isNot(contains('—')), reason: pack.id);
      }
    }
  });

  test('the call back rings as a call', () {
    final alert = callBackAlert(mission, questPack, briefedAt);
    expect(alert.id, callBackAlertId);
    expect(alert.fullScreen, isTrue);
    expect(alert.payload.rung, 'call_back');
  });
}
