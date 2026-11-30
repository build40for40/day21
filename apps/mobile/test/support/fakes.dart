import 'dart:async';

import 'package:day21/escalation/alerts.dart';
import 'package:day21/escalation/escalation.dart';
import 'package:day21/handlers/handler_pack.dart';
import 'package:day21/mission/ladder.dart';
import 'package:day21/mission/mission.dart';
import 'package:day21/mission/mission_store.dart';
import 'package:day21/services.dart';

import 'fake_api.dart';

/// Records what would have been scheduled instead of touching the phone.
class FakeEscalation implements Escalation {
  final scheduled = <PlannedAlert>[];
  final calendar = <DateTime>[];
  var permissionsAsked = 0;
  var cancelled = 0;
  final _taps = StreamController<AlertPayload>.broadcast();

  void tap(AlertPayload payload) => _taps.add(payload);

  @override
  Future<void> requestPermissions() async => permissionsAsked++;

  @override
  Future<void> schedule(
    Mission mission,
    HandlerPack pack, {
    DateTime? now,
  }) async {
    scheduled
      ..clear()
      ..addAll(
        alertsFor(
          mission,
          pack,
          ladder(
            now: now ?? DateTime.now(),
            deadline: mission.dossier.deadline,
            lastSafeMoment: mission.dossier.lastSafeMoment,
            committedSlot: mission.committedSlot,
          ),
        ),
      );
  }

  @override
  Future<void> scheduleCallBack(
    Mission mission,
    HandlerPack pack, {
    DateTime? now,
  }) async {
    final at = callBackAt(
      now: now ?? DateTime.now(),
      deadline: mission.dossier.deadline,
    );
    if (at != null) scheduled.add(callBackAlert(mission, pack, at));
  }

  @override
  Future<void> cancelAll() async {
    cancelled++;
    scheduled.clear();
  }

  @override
  Future<bool> addSlotToCalendar(Mission mission, DateTime slot) async {
    calendar.add(slot);
    return true;
  }

  @override
  Stream<AlertPayload> get taps => _taps.stream;

  @override
  Future<AlertPayload?> launchTap() async => null;
}

class FakePhotos implements PhotoTaker {
  @override
  Future<String?> take() async => '/fake/proof.jpg';
}

/// A controller with fakes everywhere, its clock at [now].
Future<MissionController> fakeController({
  FakeWorker? worker,
  FakeEscalation? escalation,
  DateTime? now,
  String? packId = 'spy',
}) async {
  final store = MissionStore(MemoryJsonFile());
  await store.load();
  store.packId = packId;
  final clock = now ?? DateTime.utc(2026, 11, 30, 12);
  return MissionController(
    Services(
      store: store,
      api: (worker ?? FakeWorker(dossier: fakeDossierJson)).api,
      escalation: escalation ?? FakeEscalation(),
      photos: FakePhotos(),
      clock: () => clock,
    ),
  );
}
