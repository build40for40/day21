import 'package:flutter_test/flutter_test.dart';
import 'package:day21/api/api_client.dart';
import 'package:day21/escalation/alerts.dart';
import 'package:day21/handlers/handler.dart';
import 'package:day21/handlers/handlers.dart';
import 'package:day21/mission/mission.dart';
import 'package:day21/mission/uk_time.dart';
import 'package:day21/services.dart';

import 'support/fake_api.dart';
import 'support/fakes.dart';
import 'support/fixtures.dart';

void main() {
  setUpAll(initUkTime);

  final now = DateTime.utc(2026, 11, 30, 12);

  Future<(MissionController, FakeEscalation)> started() async {
    final escalation = FakeEscalation();
    final controller = await fakeController(escalation: escalation, now: now);
    final dossier = await controller.brief('pick up Maya at 4');
    await controller.accept('pick up Maya at 4', dossier);
    return (controller, escalation);
  }

  test(
    'accepting a mission asks for permissions and schedules the ladder',
    () async {
      final (controller, escalation) = await started();
      expect(controller.mission?.dossier.codename, 'SILVER KITE');
      expect(escalation.permissionsAsked, 1);
      expect(escalation.scheduled, isNotEmpty);
      expect(escalation.scheduled.last.fullScreen, isTrue);
    },
  );

  test('a committed slot reschedules and goes in the calendar', () async {
    final (controller, escalation) = await started();
    final slot = DateTime.utc(2026, 11, 30, 14);
    await controller.commitSlot(slot);
    expect(controller.mission?.committedSlot, slot);
    expect(escalation.calendar, [slot]);
    expect(
      escalation.scheduled.where(
        (a) => a.payload.action == AlertAction.checkIn,
      ),
      isEmpty,
    );
    expect(escalation.scheduled.first.at, slot);
  });

  test('completing cancels every alert and files the debrief', () async {
    final (controller, escalation) = await started();
    final done = await controller.complete(photoPath: '/fake/proof.jpg');
    expect(escalation.cancelled, 1);
    expect(escalation.scheduled, isEmpty);
    expect(done?.status, MissionStatus.complete);
    expect(done?.photoPath, '/fake/proof.jpg');
    expect(done?.debriefLine, isNotEmpty);
    expect(controller.mission, isNull);
    expect(controller.debrief, done);
    expect(controller.history.single.id, done?.id);
  });

  test('standing down cancels everything with no shame', () async {
    final (controller, escalation) = await started();
    final line = await controller.standDown();
    expect(mum.lines[LineRung.standDown], contains(line));
    expect(escalation.scheduled, isEmpty);
    expect(controller.mission, isNull);
    expect(controller.history.single.status, MissionStatus.stoodDown);
  });

  test('hanging up books a call back', () async {
    final (controller, escalation) = await started();
    await controller.hungUp();
    final callBack = escalation.scheduled.last;
    expect(callBack.id, callBackAlertId);
    expect(callBack.at, now.add(const Duration(minutes: 3)));
  });

  test('a new brief can start straight after the last one ends', () async {
    final (controller, _) = await started();
    await controller.complete();
    controller.dismissDebrief();
    final dossier = await controller.brief('fill the car up');
    await controller.accept('fill the car up', dossier);
    expect(controller.mission?.isOpen, isTrue);
  });

  test('brief failures come back as ApiException', () async {
    final controller = await fakeController(
      worker: FakeWorker(briefStatus: 422),
    );
    await expectLater(
      controller.brief('hmm'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'brief_unclear'),
      ),
    );
  });

  test('finishing early earns the pride lines, on time gets the rest', () {
    final pool = mum.lines[LineRung.debrief];
    final mission = maya();
    final early = MissionController.debriefLineFor(
      mission,
      mission.dossier.lastSafeMoment.subtract(const Duration(hours: 1)),
    );
    expect(pool.take(MissionController.earlyDebriefLines), contains(early));
    final onTime = MissionController.debriefLineFor(
      mission,
      mission.dossier.lastSafeMoment.add(const Duration(minutes: 5)),
    );
    expect(pool.skip(MissionController.earlyDebriefLines), contains(onTime));
  });
}
