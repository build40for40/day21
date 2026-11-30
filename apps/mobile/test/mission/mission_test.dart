import 'package:flutter_test/flutter_test.dart';
import 'package:day21/mission/mission.dart';

import '../support/fixtures.dart';

void main() {
  test('round trips through JSON', () {
    final done = maya(slot: DateTime.utc(2026, 11, 30, 15)).copyWith(
      status: MissionStatus.complete,
      endedAt: DateTime.utc(2026, 11, 30, 15, 45),
      debriefLine: 'Clean op.',
    );
    final back = Mission.fromJson(done.toJson());
    expect(back.toJson(), done.toJson());
    expect(back.status, MissionStatus.complete);
    expect(back.timeTaken, const Duration(hours: 6, minutes: 45));
    expect(back.isOpen, isFalse);
  });

  test('loads a mission saved before stakes and intel existed', () {
    final json = maya().toJson();
    final dossier = Map<String, Object?>.from(json['dossier']! as Map)
      ..remove('stakes')
      ..remove('intel');
    final old = Mission.fromJson({...json, 'dossier': dossier});
    expect(old.dossier.stakes, isEmpty);
    expect(old.dossier.intel, isEmpty);
    expect(old.dossier.codename, 'SILVER KITE');
  });

  test('reads the dossier the Worker sends', () {
    final dossier = Dossier.fromJson({
      'codename': 'SILVER KITE',
      'objective': 'Pick up Maya',
      'deadline': '2026-11-30T16:00:00.000Z',
      'last_safe_moment': '2026-11-30T15:30:00.000Z',
      'trap': 'Leave at 3:30',
      'summary': 'Go.',
    });
    expect(dossier.deadline, DateTime.utc(2026, 11, 30, 16));
    expect(dossier.lastSafeMoment, DateTime.utc(2026, 11, 30, 15, 30));
  });

  test('sends the Worker what it needs for a call', () {
    expect(maya().toCallJson(), {
      'codename': 'SILVER KITE',
      'objective': 'Pick up Maya from Little Acorns',
      'deadline': '2026-11-30T16:00:00.000Z',
      'last_safe_moment': '2026-11-30T15:30:00.000Z',
      'trap': 'Your gut says 3:50. It is 3:30.',
      'stakes': '',
      'intel': '',
      'briefed_at': '2026-11-30T09:00:00.000Z',
    });
  });

  test('knows which rung it is on', () {
    final mission = maya();
    expect(mission.rungAt(briefedAt), 'brief');
    expect(mission.rungAt(DateTime.utc(2026, 11, 30, 9, 31)), 'check_in');
    expect(mission.rungAt(DateTime.utc(2026, 11, 30, 13)), 'nudge');
    expect(mission.rungAt(DateTime.utc(2026, 11, 30, 15, 31)), 'final_call');
  });
}
