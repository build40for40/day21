import 'package:flutter_test/flutter_test.dart';
import 'package:day21/handlers/handler.dart';
import 'package:day21/handlers/handlers.dart';
import 'package:day21/mission/mission.dart';
import 'package:day21/mission/uk_time.dart';
import 'package:day21/services.dart';
import 'package:day21/voice/livekit/livekit_voice_service.dart';
import 'package:day21/voice/voice_service.dart';
import 'package:day21/voice/worker_voice_service.dart';

import 'support/fakes.dart';
import 'support/fixtures.dart';

void main() {
  setUpAll(initUkTime);

  final now = DateTime.utc(2026, 11, 30, 12);
  final filed = FiledMission(
    title: 'SILVER KITE',
    goal: 'Pick up Maya from Little Acorns',
    deadline: maya().deadline,
    checkIns: maya().checkIns,
  );

  Future<(MissionController, FakeEscalation)> started() async {
    final escalation = FakeEscalation();
    final controller = await fakeController(escalation: escalation, now: now);
    await controller.accept(filed);
    return (controller, escalation);
  }

  test(
    'accepting a mission asks for permissions and books every call',
    () async {
      final (controller, escalation) = await started();
      expect(controller.mission?.title, 'SILVER KITE');
      expect(controller.mission?.briefedAt, now);
      expect(escalation.permissionsAsked, 1);
      expect([for (final a in escalation.scheduled) a.id], [1, 2, 100, 101]);
    },
  );

  test('a check-in leaves a note and books the call back it agreed', () async {
    final (controller, escalation) = await started();
    final callBack = DateTime.utc(2026, 11, 30, 12, 20);
    await controller.logCall(note: 'In the bath.', nextCheckIn: callBack);
    expect(controller.mission?.notes.single.text, 'In the bath.');
    expect(controller.mission?.notes.single.at, now);
    expect(controller.mission?.checkIns.first.at, callBack);
    expect(escalation.scheduled.first.at, callBack);
    expect(escalation.scheduled.first.body, contains('ringing back as agreed'));
  });

  test('closing cancels every alarm and files the debrief', () async {
    final (controller, escalation) = await started();
    final done = await controller.close(success: true, debriefLine: 'Tidy.');
    expect(escalation.cancelled, 1);
    expect(escalation.scheduled, isEmpty);
    expect(done?.status, MissionStatus.success);
    expect(done?.debriefLine, 'Tidy.');
    expect(controller.mission, isNull);
    expect(controller.debrief, done);
    expect(controller.history.single.id, done?.id);
    expect(controller.recentTitles, ['SILVER KITE']);
  });

  test(
    'a mission the clock won is closed as not completed, with a kind line',
    () async {
      final (controller, _) = await started();
      final missed = await controller.close(success: false);
      expect(missed?.status, MissionStatus.failure);
      expect(missed?.debriefLine, isNotEmpty);
    },
  );

  test('standing down cancels everything with no shame', () async {
    final (controller, escalation) = await started();
    final line = await controller.standDown();
    expect(mum.lines[LineRung.standDown], contains(line));
    expect(escalation.scheduled, isEmpty);
    expect(controller.mission, isNull);
    expect(controller.history.single.status, MissionStatus.stoodDown);
  });

  test(
    'moving the test clock moves now and books the alarms that much sooner',
    () async {
      final (controller, escalation) = await started();
      await controller.jumpTo(
        DateTime.utc(2026, 11, 30, 15, 20),
        lead: const Duration(seconds: 10),
      );
      expect(controller.now, DateTime.utc(2026, 11, 30, 15, 19, 50));
      expect(
        escalation.skew,
        const Duration(hours: 3, minutes: 19, seconds: 50),
      );
      expect([for (final a in escalation.scheduled) a.id], [2, 100, 101]);
      await controller.setClockSkew(Duration.zero);
      expect(controller.now, now);
      expect(escalation.scheduled, hasLength(4));
    },
  );

  test('a canned mission replaces whatever is live', () async {
    final (controller, _) = await started();
    await controller.openScenario(
      FiledMission(
        title: 'TIN DRUM',
        goal: 'Bins out',
        deadline: now.add(const Duration(minutes: 6)),
        checkIns: const [],
      ),
    );
    expect(controller.mission?.title, 'TIN DRUM');
    expect(controller.history.single.status, MissionStatus.stoodDown);
  });

  test('the next call goes on the voice stack the test panel picked', () async {
    final controller = await fakeController(now: now);
    const setup = CallSetup(handlerId: 'mum', stage: 'capture');
    expect(controller.callStack, isNull);
    expect(controller.callFor(setup), isA<WorkerVoiceService>());

    for (final stack in CallStack.values.skip(1)) {
      await controller.setCallStack(stack);
      final call = controller.callFor(setup);
      expect(call, isA<LiveKitVoiceService>());
      expect((call as LiveKitVoiceService).stack, stack.id);
    }

    await controller.setCallStack(CallStack.worker);
    expect(controller.callFor(setup), isA<WorkerVoiceService>());
    expect(controller.services.store.callStack, 'worker');
  });

  test('finishing early earns the pride lines, on time gets the rest', () {
    final pool = mum.lines[LineRung.debrief];
    final mission = maya();
    final early = MissionController.debriefLineFor(
      mission,
      mission.finalCallAt.subtract(const Duration(hours: 1)),
    );
    expect(pool.take(MissionController.earlyDebriefLines), contains(early));
    final onTime = MissionController.debriefLineFor(
      mission,
      mission.finalCallAt.add(const Duration(minutes: 1)),
    );
    expect(pool.skip(MissionController.earlyDebriefLines), contains(onTime));
  });
}
