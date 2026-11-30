import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'api/api_client.dart';
import 'escalation/escalation.dart';
import 'handlers/handler.dart';
import 'handlers/handlers.dart';
import 'mission/mission.dart';
import 'mission/mission_store.dart';
import 'voice/voice.dart';
import 'voice/voice_service.dart';
import 'voice/worker_voice_service.dart';

/// Takes the optional proof photo for a finished mission.
abstract interface class PhotoTaker {
  /// A path to the photo on the phone, or null if they backed out.
  Future<String?> take();
}

class CameraPhotoTaker implements PhotoTaker {
  @override
  Future<String?> take() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 1600,
      imageQuality: 80,
      requestFullMetadata: false,
    );
    if (photo == null) return null;
    final dir = Directory(
      '${(await getApplicationSupportDirectory()).path}/proof',
    );
    await dir.create(recursive: true);
    final path = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}.jpg';
    await photo.saveTo(path);
    return path;
  }
}

/// Builds the call for a mission. This is where a provider is chosen.
typedef CallFactory = VoiceService Function(Mission mission, String rung);

/// Everything the screens need, swapped for fakes in tests.
class Services {
  Services({
    required this.store,
    required this.api,
    required this.escalation,
    required this.photos,
    this.voice,
    this.callFactory,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final MissionStore store;
  final ApiClient api;
  final Escalation escalation;
  final PhotoTaker photos;

  /// Null where on-device speech isn't available: the call runs as text.
  final Voice? voice;

  /// Null for the original call through the Worker, one turn at a time.
  final CallFactory? callFactory;
  final DateTime Function() clock;

  /// The live call for [mission]. [rung] is why the handler is calling.
  VoiceService callFor(Mission mission, String rung) =>
      callFactory?.call(mission, rung) ??
      WorkerVoiceService(
        api: api,
        mission: mission,
        rung: rung,
        voice: voice,
        clock: clock,
      );
}

/// The app's state and every move they can make: pick a handler, brief,
/// commit to a slot, call, complete or stand down.
class MissionController extends ChangeNotifier {
  MissionController(this.services);

  final Services services;
  final _random = Random();

  /// For snack bars that outlive the screen that raised them.
  final messengerKey = GlobalKey<ScaffoldMessengerState>();

  /// For opening the call from a notification tap.
  final navigatorKey = GlobalKey<NavigatorState>();

  /// Bumped when the check-in notification is tapped.
  final slotRequests = ValueNotifier<int>(0);

  /// The mission just finished, until they close its report.
  Mission? debrief;

  void say(String text) =>
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(text)));

  void dismissDebrief() {
    debrief = null;
    notifyListeners();
  }

  MissionStore get _store => services.store;
  DateTime get now => services.clock();

  /// With one handler there's nothing to pick: everyone gets Mum. An id
  /// saved by an older build falls back to the first handler too.
  Handler? get handler => _store.handlerId == null && handlers.length > 1
      ? null
      : handlerById(_store.handlerId);
  Mission? get mission => _store.current;
  List<Mission> get history => _store.history;

  Future<void> chooseHandler(Handler handler) async {
    await _store.chooseHandler(handler.id);
    notifyListeners();
  }

  /// Asks the handler to turn [text] into a dossier. Throws [ApiException].
  /// Recent codenames go along so every mission gets a fresh one.
  Future<Dossier> brief(String text) => services.api.brief(
    text: text,
    handlerId: handler!.id,
    now: now,
    recentCodenames: [for (final m in history.take(10)) m.dossier.codename],
  );

  /// Accepts the dossier (with their edits) and starts the ladder.
  Future<Mission> accept(String brief, Dossier dossier) async {
    final mission = Mission(
      id: '${now.millisecondsSinceEpoch}-${_random.nextInt(1 << 20)}',
      handlerId: handler!.id,
      brief: brief,
      briefedAt: now,
      dossier: dossier,
    );
    await _store.open(mission);
    await services.escalation.requestPermissions();
    await services.escalation.schedule(mission, handler!, now: now);
    notifyListeners();
    return mission;
  }

  /// Schedules the open mission's ladder again, after what the phone allows
  /// has changed.
  Future<void> reschedule() async {
    final open = mission;
    if (open == null) return;
    await services.escalation.schedule(
      open,
      handlerById(open.handlerId),
      now: now,
    );
  }

  /// Their answer to the check-in: the slot goes in the calendar and gets a
  /// nudge of its own.
  Future<void> commitSlot(DateTime slot, {bool addToCalendar = true}) async {
    final open = mission;
    if (open == null) return;
    final updated = open.copyWith(committedSlot: slot);
    await _store.update(updated);
    await services.escalation.schedule(
      updated,
      handlerById(open.handlerId),
      now: now,
    );
    if (addToCalendar) {
      try {
        await services.escalation.addSlotToCalendar(updated, slot);
      } on Object catch (e) {
        debugPrint('Calendar refused: $e');
      }
    }
    notifyListeners();
  }

  /// Mission complete. Cancels every alert and files the debrief.
  Future<Mission?> complete({String? photoPath, String? handlerLine}) async {
    final open = mission;
    if (open == null) return null;
    await services.escalation.cancelAll();
    final done = open.copyWith(
      status: MissionStatus.complete,
      endedAt: now,
      photoPath: photoPath,
      debriefLine: handlerLine ?? debriefLineFor(open, now),
    );
    await _store.close(done);
    debrief = done;
    notifyListeners();
    return done;
  }

  /// The handler's line for the report when the call didn't give one.
  /// Finishing before the last safe moment earns the pilot episode pride
  /// lines, the first [earlyDebriefLines] of the pool.
  static String debriefLineFor(Mission mission, DateTime at) {
    final pool = handlerById(mission.handlerId).lines[LineRung.debrief];
    final early = at.isBefore(mission.dossier.lastSafeMoment);
    final split = earlyDebriefLines.clamp(0, pool.length);
    var choices = early ? pool.sublist(0, split) : pool.sublist(split);
    if (choices.isEmpty) choices = pool;
    if (choices.isEmpty) return '';
    return choices[mission.id.hashCode.abs() % choices.length];
  }

  /// How many of the debrief lines at the top of a pool are for finishing
  /// early.
  static const earlyDebriefLines = 3;

  /// Stand down: no shame, nothing more fires, brief the next one.
  Future<String?> standDown() async {
    final open = mission;
    if (open == null) return null;
    await services.escalation.cancelAll();
    final line = LinePicker(
      handlerById(open.handlerId).lines,
      open.id,
    ).next(LineRung.standDown);
    await _store.close(
      open.copyWith(
        status: MissionStatus.stoodDown,
        endedAt: now,
        debriefLine: line,
      ),
    );
    notifyListeners();
    return line;
  }

  /// They hung up before it was done: the handler rings back.
  Future<void> hungUp() async {
    final open = mission;
    if (open == null) return;
    await services.escalation.scheduleCallBack(
      open,
      handlerById(open.handlerId),
      now: now,
    );
  }
}
