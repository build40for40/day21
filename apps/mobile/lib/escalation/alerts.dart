import 'dart:math' as math;

import '../handlers/handler_pack.dart';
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

  String encode() => [action.name, missionId, if (rung != null) rung].join(':');
}

/// One local notification to schedule.
class PlannedAlert {
  const PlannedAlert({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
  });

  /// Notification ids 1 to 99 belong to the ladder, 100 to the call back.
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final AlertPayload payload;

  /// The final call and call backs take over the screen.
  bool get fullScreen => payload.action == AlertAction.call;

  @override
  String toString() => 'PlannedAlert($id, $at, $title: $body)';
}

const callBackAlertId = 100;

/// The notifications for [rungs], in [pack]'s words.
List<PlannedAlert> alertsFor(
  Mission mission,
  HandlerPack pack,
  List<Rung> rungs,
) {
  final lines = pack.lines;
  String fill(String line) => fillLine(
    line,
    codename: mission.dossier.codename,
    objective: mission.dossier.objective,
    time: ukClock(mission.dossier.lastSafeMoment),
  );

  var nudge = 0;
  return [
    for (final (i, rung) in rungs.indexed)
      PlannedAlert(
        id: i + 1,
        at: rung.at,
        title: '${pack.name} · ${mission.dossier.codename}',
        body: fill(switch (rung.kind) {
          RungKind.checkIn => lines.checkIn,
          RungKind.nudge when rung.isSlot => lines.slot,
          RungKind.nudge =>
            lines.nudges[math.min(nudge++, lines.nudges.length - 1)],
          RungKind.finalCall => lines.finalCall,
        }),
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
  ];
}

/// The call back after she hangs up before it's done.
PlannedAlert callBackAlert(Mission mission, HandlerPack pack, DateTime at) =>
    PlannedAlert(
      id: callBackAlertId,
      at: at,
      title: '${pack.name} · ${mission.dossier.codename}',
      body: fillLine(
        pack.lines.callBack,
        codename: mission.dossier.codename,
        objective: mission.dossier.objective,
        time: ukClock(mission.dossier.lastSafeMoment),
      ),
      payload: AlertPayload(AlertAction.call, mission.id, rung: 'call_back'),
    );
