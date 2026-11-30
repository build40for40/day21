import 'package:day21/mission/mission.dart';

/// Obviously fake people and plans only.
final briefedAt = DateTime.utc(2026, 11, 30, 9);

Mission maya({DateTime? slot}) => Mission(
  id: 'm1',
  handlerId: 'wren',
  brief: 'pick up Maya at 4',
  briefedAt: briefedAt,
  committedSlot: slot,
  dossier: Dossier(
    codename: 'SILVER KITE',
    objective: 'Pick up Maya from Little Acorns',
    deadline: DateTime.utc(2026, 11, 30, 16),
    lastSafeMoment: DateTime.utc(2026, 11, 30, 15, 30),
    trap: 'Your gut says 3:50. It is 3:30.',
    summary: 'One small human, one hard window.',
  ),
);
