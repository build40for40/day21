import 'ladder.dart';

enum MissionStatus { open, complete, stoodDown }

/// What the handler made of the brief.
class Dossier {
  const Dossier({
    required this.codename,
    required this.objective,
    required this.deadline,
    required this.lastSafeMoment,
    required this.trap,
    required this.summary,
    this.stakes = '',
    this.intel = '',
  });

  factory Dossier.fromJson(Map<String, Object?> json) => Dossier(
    codename: json['codename'] as String,
    objective: json['objective'] as String,
    deadline: DateTime.parse(json['deadline'] as String),
    lastSafeMoment: DateTime.parse(json['last_safe_moment'] as String),
    trap: json['trap'] as String? ?? '',
    summary: json['summary'] as String? ?? '',
    stakes: json['stakes'] as String? ?? '',
    intel: json['intel'] as String? ?? '',
  );

  final String codename;
  final String objective;
  final DateTime deadline;
  final DateTime lastSafeMoment;
  final String trap;
  final String summary;

  /// What failing costs, in plain words. Empty for missions briefed before
  /// it existed.
  final String stakes;

  /// How this kind of job is usually done: front door, side entrance,
  /// fallback and cover story. Empty for older missions.
  final String intel;

  Dossier copyWith({DateTime? deadline, DateTime? lastSafeMoment}) => Dossier(
    codename: codename,
    objective: objective,
    deadline: deadline ?? this.deadline,
    lastSafeMoment: lastSafeMoment ?? this.lastSafeMoment,
    trap: trap,
    summary: summary,
    stakes: stakes,
    intel: intel,
  );

  Map<String, Object?> toJson() => {
    'codename': codename,
    'objective': objective,
    'deadline': deadline.toUtc().toIso8601String(),
    'last_safe_moment': lastSafeMoment.toUtc().toIso8601String(),
    'trap': trap,
    'summary': summary,
    'stakes': stakes,
    'intel': intel,
  };
}

/// One mission, from brief to debrief. Saved on the phone as JSON.
class Mission {
  const Mission({
    required this.id,
    required this.handlerId,
    required this.brief,
    required this.briefedAt,
    required this.dossier,
    this.committedSlot,
    this.status = MissionStatus.open,
    this.endedAt,
    this.photoPath,
    this.debriefLine,
  });

  factory Mission.fromJson(Map<String, Object?> json) => Mission(
    id: json['id'] as String,
    handlerId: json['handler'] as String,
    brief: json['brief'] as String? ?? '',
    briefedAt: DateTime.parse(json['briefed_at'] as String),
    dossier: Dossier.fromJson(json['dossier'] as Map<String, Object?>),
    committedSlot: _date(json['committed_slot']),
    status: MissionStatus.values.byName(json['status'] as String? ?? 'open'),
    endedAt: _date(json['ended_at']),
    photoPath: json['photo'] as String?,
    debriefLine: json['debrief'] as String?,
  );

  final String id;
  final String handlerId;

  /// What they typed.
  final String brief;
  final DateTime briefedAt;
  final Dossier dossier;

  /// When they said they'd do it, from the check-in.
  final DateTime? committedSlot;
  final MissionStatus status;
  final DateTime? endedAt;

  /// The optional proof photo, on the phone only.
  final String? photoPath;

  /// The handler's one line for the mission report.
  final String? debriefLine;

  bool get isOpen => status == MissionStatus.open;

  /// How long it took from brief to done, once it's over.
  Duration? get timeTaken => endedAt?.difference(briefedAt);

  /// Every rung since the brief, for working out where the mission is now.
  List<Rung> get ladderSinceBrief => ladder(
    now: briefedAt,
    deadline: dossier.deadline,
    lastSafeMoment: dossier.lastSafeMoment,
    committedSlot: committedSlot,
  );

  /// The rung name to send with a call started at [now]: `brief` before
  /// the first rung has fired.
  String rungAt(DateTime now) =>
      currentRung(ladderSinceBrief, now)?.apiName ?? 'brief';

  Mission copyWith({
    Dossier? dossier,
    DateTime? committedSlot,
    MissionStatus? status,
    DateTime? endedAt,
    String? photoPath,
    String? debriefLine,
  }) => Mission(
    id: id,
    handlerId: handlerId,
    brief: brief,
    briefedAt: briefedAt,
    dossier: dossier ?? this.dossier,
    committedSlot: committedSlot ?? this.committedSlot,
    status: status ?? this.status,
    endedAt: endedAt ?? this.endedAt,
    photoPath: photoPath ?? this.photoPath,
    debriefLine: debriefLine ?? this.debriefLine,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'handler': handlerId,
    'brief': brief,
    'briefed_at': briefedAt.toUtc().toIso8601String(),
    'dossier': dossier.toJson(),
    'committed_slot': committedSlot?.toUtc().toIso8601String(),
    'status': status.name,
    'ended_at': endedAt?.toUtc().toIso8601String(),
    'photo': photoPath,
    'debrief': debriefLine,
  };

  /// What the Worker needs to brief the handler for a call.
  Map<String, Object?> toCallJson() => {
    'codename': dossier.codename,
    'objective': dossier.objective,
    'deadline': dossier.deadline.toUtc().toIso8601String(),
    'last_safe_moment': dossier.lastSafeMoment.toUtc().toIso8601String(),
    'trap': dossier.trap,
    'stakes': dossier.stakes,
    'intel': dossier.intel,
    'briefed_at': briefedAt.toUtc().toIso8601String(),
  };
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.parse(value) : null;
