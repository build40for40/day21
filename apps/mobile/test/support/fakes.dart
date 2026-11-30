import 'dart:async';

import 'package:day21/escalation/alerts.dart';
import 'package:day21/escalation/escalation.dart';
import 'package:day21/handlers/handler.dart';
import 'package:day21/mission/mission.dart';
import 'package:day21/mission/mission_store.dart';
import 'package:day21/services.dart';

import 'fake_api.dart';

/// Records what would have been scheduled instead of touching the phone.
class FakeEscalation implements Escalation {
  final scheduled = <PlannedAlert>[];
  final fired = <PlannedAlert>[];

  /// How far ahead of the phone's clock the last schedule was made.
  var skew = Duration.zero;
  var permissionsAsked = 0;
  var dndAsked = 0;
  var ready = const AlertReadiness();
  var cancelled = 0;
  final _taps = StreamController<AlertPayload>.broadcast();

  void tap(AlertPayload payload) => _taps.add(payload);

  @override
  Future<void> requestPermissions() async => permissionsAsked++;

  @override
  Future<AlertReadiness> readiness() async => ready;

  @override
  Future<void> requestDndAccess() async => dndAsked++;

  @override
  Future<void> schedule(
    Mission mission,
    Handler pack, {
    required DateTime now,
    Duration skew = Duration.zero,
  }) async {
    this.skew = skew;
    scheduled
      ..clear()
      ..addAll(alertsFor(mission, pack, now));
  }

  @override
  Future<void> cancelAll() async {
    cancelled++;
    scheduled.clear();
  }

  @override
  Future<void> fireNow(PlannedAlert alert) async => fired.add(alert);

  @override
  Future<int> pendingCount() async => scheduled.length;

  @override
  Stream<AlertPayload> get taps => _taps.stream;

  @override
  Future<AlertPayload?> launchTap() async => null;
}

/// A controller with fakes everywhere, its clock at [now].
Future<MissionController> fakeController({
  FakeWorker? worker,
  FakeEscalation? escalation,
  DateTime? now,
  DateTime Function()? clock,
  String? handlerId = 'mum',
}) async {
  final store = MissionStore(MemoryJsonFile());
  await store.load();
  store.handlerId = handlerId;
  final fixed = now ?? DateTime.utc(2026, 11, 30, 12);
  return MissionController(
    Services(
      store: store,
      api: (worker ?? FakeWorker()).api,
      escalation: escalation ?? FakeEscalation(),
      clock: clock ?? () => fixed,
    ),
  );
}
