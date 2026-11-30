import '../handlers/handler.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';

/// What a tapped notification asks the app to do: open a call on
/// [missionId] at [stage].
class AlertPayload {
  const AlertPayload(this.missionId, this.stage, {this.checkIn});

  /// Reads `call:<mission id>:<stage>:<check-in index>`. Null if it isn't
  /// ours.
  static AlertPayload? parse(String? payload) {
    final parts = payload?.split(':');
    if (parts == null || parts.length < 3 || parts[0] != 'call') return null;
    if (parts[2] != 'check_in' && parts[2] != 'final') return null;
    return AlertPayload(
      parts[1],
      parts[2],
      checkIn: parts.length > 3 ? int.tryParse(parts[3]) : null,
    );
  }

  final String missionId;

  /// `check_in` or `final`.
  final String stage;

  /// Which of the mission's check-ins rang, for its purpose.
  final int? checkIn;

  String encode() => ['call', missionId, stage, ?checkIn].join(':');
}

/// One Android notification channel per handler per rung. Android fixes a
/// channel's sound when it's created, so this is where each handler's
/// pre-rendered voice for that rung goes (`res/raw/<id>.mp3`), once the
/// voice branch's pre-render script has made the files.
class AlertChannel {
  const AlertChannel(this.handler, this.rung);

  final Handler handler;
  final LineRung rung;

  /// `mum_final_call`: names the channel and its sound file.
  String get baseId => '${handler.id}_${_snake(rung.name)}';

  /// A channel's sound and importance can't change once created, so a
  /// channel that gains its voice gets a new id, and so did the check-ins
  /// when they became calls.
  String get id =>
      '$baseId${rung == LineRung.checkIn ? '_call' : ''}'
      '${sound == null ? '' : '_voice'}';

  String get name => '${handler.name}: ${_label[rung]}';

  String get description => '${handler.name} ${_about[rung]}';

  /// The raw resource the channel plays, named like its id. Null until the
  /// audio is bundled, so channels use the default sound for now.
  String? get sound => bundledSounds.contains(baseId) ? baseId : null;
}

/// Channel base ids whose voice audio is bundled in `android/app/src/main/res/raw`.
/// Empty until the pre-rendered lines land.
const bundledSounds = <String>{};

/// The rungs that become notifications, each with its own channel.
const notifiedRungs = [LineRung.checkIn, LineRung.finalCall];

/// Every channel the app can post to, for creating them up front.
List<AlertChannel> channelsFor(Iterable<Handler> handlers) => [
  for (final handler in handlers)
    for (final rung in notifiedRungs) AlertChannel(handler, rung),
];

const _label = {
  LineRung.checkIn: 'check-ins',
  LineRung.slot: 'your slot',
  LineRung.nudge: 'nudges',
  LineRung.finalCall: 'final mission calls',
  LineRung.callBack: 'call backs',
  LineRung.debrief: 'debriefs',
  LineRung.standDown: 'stand downs',
};

const _about = {
  LineRung.checkIn: 'ringing to check in on the mission',
  LineRung.slot: 'at the time you picked',
  LineRung.nudge: 'nudging as the last safe moment gets close',
  LineRung.finalCall: 'ringing to close the mission out',
  LineRung.callBack: 'ringing back after a dropped call',
  LineRung.debrief: 'filing the report',
  LineRung.standDown: 'standing down',
};

String _snake(String camel) =>
    camel.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

/// One local notification to schedule.
class PlannedAlert {
  const PlannedAlert({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
    required this.channel,
  });

  /// Check-ins take ids from 1, the closing calls [finalAlertId] and the
  /// one after it.
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final AlertPayload payload;
  final AlertChannel channel;

  @override
  String toString() => 'PlannedAlert($id, $at, ${channel.id}: $body)';
}

const finalAlertId = 100;

/// Every alarm still to come for [mission] after [now]: the check-ins the
/// handler booked, in its own words, then the closing call two minutes
/// before the deadline and once more when the deadline lands.
List<PlannedAlert> alertsFor(Mission mission, Handler handler, DateTime now) {
  final title = '${handler.name} · ${mission.title}';
  final picker = LinePicker(handler.lines, mission.id);
  final alerts = <PlannedAlert>[];
  for (final (i, checkIn) in mission.checkIns.indexed) {
    if (!checkIn.at.isAfter(now) || !checkIn.at.isBefore(mission.finalCallAt)) {
      continue;
    }
    alerts.add(
      PlannedAlert(
        id: i + 1,
        at: checkIn.at,
        title: title,
        body: checkIn.line.isEmpty
            ? _fill(picker.next(LineRung.checkIn), mission)
            : checkIn.line,
        channel: AlertChannel(handler, LineRung.checkIn),
        payload: AlertPayload(mission.id, 'check_in', checkIn: i),
      ),
    );
  }
  final closing = [mission.finalCallAt, mission.deadline];
  for (final (i, at) in closing.indexed) {
    if (!at.isAfter(now)) continue;
    alerts.add(
      PlannedAlert(
        id: finalAlertId + i,
        at: at,
        title: title,
        body: i == 0
            ? _fill(picker.next(LineRung.finalCall), mission)
            : "Time's up on ${mission.title}. Pick up for the debrief.",
        channel: AlertChannel(handler, LineRung.finalCall),
        payload: AlertPayload(mission.id, 'final'),
      ),
    );
  }
  return alerts;
}

String _fill(String line, Mission mission) => fillLine(
  line,
  codename: mission.title,
  objective: mission.goal,
  time: ukClock(mission.deadline),
  stakes: mission.stakes,
);
