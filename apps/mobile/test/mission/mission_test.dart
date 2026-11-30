import 'package:flutter_test/flutter_test.dart';
import 'package:day21/mission/mission.dart';

import '../support/fixtures.dart';

void main() {
  test('round trips through JSON', () {
    final done =
        maya(
          notes: [CallNote(at: DateTime.utc(2026, 11, 30, 13), text: 'On it.')],
        ).copyWith(
          status: MissionStatus.success,
          endedAt: DateTime.utc(2026, 11, 30, 15, 45),
          debriefLine: 'Clean op.',
        );
    final back = Mission.fromJson(done.toJson());
    expect(back.toJson(), done.toJson());
    expect(back.status, MissionStatus.success);
    expect(back.timeTaken, const Duration(hours: 6, minutes: 45));
    expect(back.isOpen, isFalse);
  });

  test('sends the Worker what it needs for a call', () {
    final mission = maya(
      notes: [CallNote(at: DateTime.utc(2026, 11, 30, 13), text: 'On it.')],
    );
    expect(mission.toCallJson(), {
      'title': 'SILVER KITE',
      'goal': 'Pick up Maya from Little Acorns',
      'deadline': '2026-11-30T16:00:00.000Z',
      'briefed_at': '2026-11-30T09:00:00.000Z',
      'stakes': 'Maya waits alone at the gate.',
      'intel': 'The side gate is quicker than the front desk.',
      'check_ins': [
        {
          'at': '2026-11-30T13:00:00.000Z',
          'purpose': 'Check the car is back from the neighbour.',
        },
        {'at': '2026-11-30T15:20:00.000Z', 'purpose': 'Time to leave.'},
      ],
      'notes': [
        {'at': '2026-11-30T13:00:00.000Z', 'text': 'On it.'},
      ],
    });
  });

  test('a call is a check-in until two minutes before the deadline', () {
    final mission = maya();
    expect(mission.finalCallAt, DateTime.utc(2026, 11, 30, 15, 58));
    expect(mission.stageAt(briefedAt), 'check_in');
    expect(mission.stageAt(DateTime.utc(2026, 11, 30, 15, 57, 59)), 'check_in');
    expect(mission.stageAt(DateTime.utc(2026, 11, 30, 15, 58)), 'final');
    expect(mission.stageAt(DateTime.utc(2026, 11, 30, 17)), 'final');
  });
}
