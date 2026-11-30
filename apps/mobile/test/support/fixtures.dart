import 'package:day21/mission/mission.dart';

/// Obviously fake people and plans only.
final briefedAt = DateTime.utc(2026, 11, 30, 9);

Mission maya({List<CallNote> notes = const []}) => Mission(
  id: 'm1',
  handlerId: 'mum',
  title: 'SILVER KITE',
  goal: 'Pick up Maya from Little Acorns',
  deadline: DateTime.utc(2026, 11, 30, 16),
  briefedAt: briefedAt,
  stakes: 'Maya waits alone at the gate.',
  intel: 'The side gate is quicker than the front desk.',
  checkIns: [
    CheckIn(
      at: DateTime.utc(2026, 11, 30, 13),
      line: 'Mum. Is the car back, Agent?',
      purpose: 'Check the car is back from the neighbour.',
    ),
    CheckIn(at: DateTime.utc(2026, 11, 30, 15, 20), purpose: 'Time to leave.'),
  ],
  notes: notes,
);
