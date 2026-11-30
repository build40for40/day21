import '../handlers/handler.dart';
import '../mission/ladder.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';

enum AlertAction {
  /// Opens the mission screen with the slot picker.
  checkIn,

  /// Opens the mission screen.
  mission,

  /// Opens the full screen call.
  call,
}

/// What a tapped notification asks the app to do.
class AlertPayload {
  const AlertPayload(this.action, this.missionId, {this.rung});

  /// Reads `call:<mission id>:<rung>` and friends. Null if it isn't ours.
  static AlertPayload? parse(String? payload) {
    final parts = payload?.split(':');
    if (parts == null || parts.length < 2) return null;
    final action = AlertAction.values.where((a) => a.name == parts[0]);
    if (action.isEmpty) return null;
    return AlertPayload(
      action.first,
      parts[1],
      rung: parts.length > 2 ? parts[2] : null,
    );
  }

  final AlertAction action;
  final String missionId;

  /// For calls: `final_call` or `call_back`.
  final String? rung;

  String encode() => [action.name, missionId, ?rung].join(':');
}

/// One Android notification channel per handler per rung. Android fixes a
/// channel's sound when it's created, so this is where each handler's
/// pre-rendered voice for that rung goes (`res/raw/<id>.ogg`), once the
/// voice branch's pre-render script has made the files.
class AlertChannel {
  const AlertChannel(this.handler, this.rung);

  final Handler handler;
  final LineRung rung;

  /// `day21_spy_final_call`: the handler (a pack's first handler uses the
  /// pack id) and the rung. Names the channel and its sound file.
  String get baseId => 'day21_${handler.id}_${_snake(rung.name)}';

  /// A channel's sound can't change once created, so a channel that gains
  /// its voice gets a new id.
  String get id => sound == null ? baseId : '${baseId}_voice';

  String get name => '${handler.name}: ${_label[rung]}';

  String get description => '${handler.name} ${_about[rung]}';

  /// The raw resource the channel plays, named like its id. Null until the
  /// audio is bundled, so channels use the default sound for now.
  String? get sound => bundledSounds.contains(baseId) ? baseId : null;

  /// The final call and call backs take over the screen like a phone call.
  bool get isCall => rung == LineRung.finalCall || rung == LineRung.callBack;
}

/// Channel base ids whose voice audio is bundled in `android/app/src/main/res/raw`.
/// Empty until the pre-rendered lines land.
const bundledSounds = <String>{};

/// The rungs that become notifications, each with its own channel.
const notifiedRungs = [
  LineRung.checkIn,
  LineRung.slot,
  LineRung.nudge,
  LineRung.finalCall,
  LineRung.callBack,
];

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
  LineRung.checkIn: 'asking when you can slot the mission in',
  LineRung.slot: 'at the time you picked',
  LineRung.nudge: 'nudging as the last safe moment gets close',
  LineRung.finalCall: 'calling in the final window',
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

  /// Notification ids 1 to 99 belong to the ladder, 100 to the call back.
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final AlertPayload payload;
  final AlertChannel channel;

  /// The final call and call backs take over the screen.
  bool get fullScreen => channel.isCall;

  @override
  String toString() => 'PlannedAlert($id, $at, ${channel.id}: $body)';
}

const callBackAlertId = 100;

/// The notifications for [rungs], in [handler]'s words. No line repeats
/// inside one mission while its pool lasts.
List<PlannedAlert> alertsFor(
  Mission mission,
  Handler handler,
  List<Rung> rungs,
) {
  final picker = LinePicker(handler.lines, mission.id);
  final alerts = <PlannedAlert>[];
  for (final (i, rung) in rungs.indexed) {
    final line = lineRungFor(rung);
    alerts.add(
      PlannedAlert(
        id: i + 1,
        at: rung.at,
        title: '${handler.name} · ${mission.dossier.codename}',
        body: _fill(picker.next(line), mission),
        channel: AlertChannel(handler, line),
        payload: AlertPayload(
          switch (rung.kind) {
            RungKind.checkIn => AlertAction.checkIn,
            RungKind.nudge => AlertAction.mission,
            RungKind.finalCall => AlertAction.call,
          },
          mission.id,
          rung: rung.kind == RungKind.finalCall ? 'final_call' : null,
        ),
      ),
    );
  }
  return alerts;
}

/// Which pool a ladder rung draws its line from.
LineRung lineRungFor(Rung rung) => switch (rung.kind) {
  RungKind.checkIn => LineRung.checkIn,
  RungKind.nudge when rung.isSlot => LineRung.slot,
  RungKind.nudge => LineRung.nudge,
  RungKind.finalCall => LineRung.finalCall,
};

/// The call back after they hang up before it's done.
PlannedAlert callBackAlert(Mission mission, Handler handler, DateTime at) {
  final picker = LinePicker(
    handler.lines,
    '${mission.id}:${at.millisecondsSinceEpoch}',
  );
  return PlannedAlert(
    id: callBackAlertId,
    at: at,
    title: '${handler.name} · ${mission.dossier.codename}',
    body: _fill(picker.next(LineRung.callBack), mission),
    channel: AlertChannel(handler, LineRung.callBack),
    payload: AlertPayload(AlertAction.call, mission.id, rung: 'call_back'),
  );
}

String _fill(String line, Mission mission) => fillLine(
  line,
  codename: mission.dossier.codename,
  objective: mission.dossier.objective,
  time: ukClock(mission.dossier.lastSafeMoment),
);
