enum MissionStatus { open, success, failure, stoodDown }

/// The handler rings one last time this long before the deadline, to close
/// the mission out. Matches `FINAL_WINDOW_MINUTES` in the Worker.
const finalWindow = Duration(minutes: 2);

/// One call the handler booked while taking the mission down.
class CheckIn {
  const CheckIn({required this.at, this.line = '', this.purpose = ''});

  factory CheckIn.fromJson(Map<String, Object?> json) => CheckIn(
    at: DateTime.parse(json['at'] as String),
    line: json['line'] as String? ?? '',
    purpose: json['purpose'] as String? ?? '',
  );

  final DateTime at;

  /// What the notification says, in the handler's words.
  final String line;

  /// The handler's note to itself about why it's ringing.
  final String purpose;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'line': line,
    'purpose': purpose,
  };
}

/// What the handler wrote down at the end of a call.
class CallNote {
  const CallNote({required this.at, required this.text});

  factory CallNote.fromJson(Map<String, Object?> json) => CallNote(
    at: DateTime.parse(json['at'] as String),
    text: json['text'] as String,
  );

  final DateTime at;
  final String text;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'text': text,
  };
}

/// What the capture call ends with: the mission as the handler filed it.
class FiledMission {
  const FiledMission({
    required this.title,
    required this.goal,
    required this.deadline,
    required this.checkIns,
    this.stakes = '',
    this.intel = '',
  });

  factory FiledMission.fromJson(Map<String, Object?> json) => FiledMission(
    title: json['title'] as String,
    goal: json['goal'] as String,
    stakes: json['stakes'] as String? ?? '',
    intel: json['intel'] as String? ?? '',
    deadline: DateTime.parse(json['deadline'] as String),
    checkIns: [
      for (final item in json['check_ins'] as List? ?? const [])
        CheckIn.fromJson(item as Map<String, Object?>),
    ],
  );

  final String title;
  final String goal;
  final DateTime deadline;
  final List<CheckIn> checkIns;
  final String stakes;
  final String intel;
}

/// One mission, from the briefing call to the debrief. Saved on the phone
/// as JSON.
class Mission {
  const Mission({
    required this.id,
    required this.handlerId,
    required this.title,
    required this.goal,
    required this.deadline,
    required this.briefedAt,
    this.stakes = '',
    this.intel = '',
    this.checkIns = const [],
    this.notes = const [],
    this.status = MissionStatus.open,
    this.endedAt,
    this.debriefLine,
  });

  factory Mission.fromJson(Map<String, Object?> json) => Mission(
    id: json['id'] as String,
    handlerId: json['handler'] as String,
    title: json['title'] as String,
    goal: json['goal'] as String,
    deadline: DateTime.parse(json['deadline'] as String),
    briefedAt: DateTime.parse(json['briefed_at'] as String),
    stakes: json['stakes'] as String? ?? '',
    intel: json['intel'] as String? ?? '',
    checkIns: [
      for (final item in json['check_ins'] as List? ?? const [])
        CheckIn.fromJson(item as Map<String, Object?>),
    ],
    notes: [
      for (final item in json['notes'] as List? ?? const [])
        CallNote.fromJson(item as Map<String, Object?>),
    ],
    status: MissionStatus.values.byName(json['status'] as String? ?? 'open'),
    endedAt: _date(json['ended_at']),
    debriefLine: json['debrief'] as String?,
  );

  final String id;
  final String handlerId;

  /// The on-screen title, in the theme's style: a codename for the spy pack.
  final String title;

  /// What done looks like, in plain words.
  final String goal;
  final DateTime deadline;
  final DateTime briefedAt;

  /// What failing costs, in plain words. Empty when the briefing didn't
  /// say.
  final String stakes;

  /// How this kind of job is usually done: front door, side entrance,
  /// fallback and cover story.
  final String intel;

  /// Every call the handler has booked, earliest first.
  final List<CheckIn> checkIns;

  /// What earlier calls recorded, oldest first.
  final List<CallNote> notes;
  final MissionStatus status;
  final DateTime? endedAt;

  /// The handler's one line for the mission report.
  final String? debriefLine;

  bool get isOpen => status == MissionStatus.open;

  /// When the handler rings to close the mission out.
  DateTime get finalCallAt => deadline.subtract(finalWindow);

  /// How long it took from briefing to the end, once it's over.
  Duration? get timeTaken => endedAt?.difference(briefedAt);

  /// Which prompt a call started at [now] gets: `check_in` until the final
  /// window opens, then `final`.
  String stageAt(DateTime now) =>
      now.isBefore(finalCallAt) ? 'check_in' : 'final';

  /// The next booked check-in after [now], if any.
  CheckIn? nextCheckIn(DateTime now) {
    for (final checkIn in checkIns) {
      if (checkIn.at.isAfter(now)) return checkIn;
    }
    return null;
  }

  Mission copyWith({
    List<CheckIn>? checkIns,
    List<CallNote>? notes,
    MissionStatus? status,
    DateTime? endedAt,
    String? debriefLine,
  }) => Mission(
    id: id,
    handlerId: handlerId,
    title: title,
    goal: goal,
    deadline: deadline,
    briefedAt: briefedAt,
    stakes: stakes,
    intel: intel,
    checkIns: checkIns ?? this.checkIns,
    notes: notes ?? this.notes,
    status: status ?? this.status,
    endedAt: endedAt ?? this.endedAt,
    debriefLine: debriefLine ?? this.debriefLine,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'handler': handlerId,
    'title': title,
    'goal': goal,
    'deadline': deadline.toUtc().toIso8601String(),
    'briefed_at': briefedAt.toUtc().toIso8601String(),
    'stakes': stakes,
    'intel': intel,
    'check_ins': [for (final c in checkIns) c.toJson()],
    'notes': [for (final n in notes) n.toJson()],
    'status': status.name,
    'ended_at': endedAt?.toUtc().toIso8601String(),
    'debrief': debriefLine,
  };

  /// What the Worker needs to brief the handler for a call.
  Map<String, Object?> toCallJson() => {
    'title': title,
    'goal': goal,
    'deadline': deadline.toUtc().toIso8601String(),
    'briefed_at': briefedAt.toUtc().toIso8601String(),
    'stakes': stakes,
    'intel': intel,
    'check_ins': [
      for (final c in checkIns)
        {'at': c.at.toUtc().toIso8601String(), 'purpose': c.purpose},
    ],
    'notes': [for (final n in notes) n.toJson()],
  };
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.parse(value) : null;
