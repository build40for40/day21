import 'dart:async';

import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../handlers/handler.dart';
import '../mission/ladder.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import 'alerts.dart';

/// Whether the handler's alerts can reach them as things stand.
class AlertReadiness {
  const AlertReadiness({this.notifications = true, this.throughDnd = true});

  /// Notifications are allowed for the app.
  final bool notifications;

  /// The final call and call backs are let through Do Not Disturb.
  final bool throughDnd;

  bool get ready => notifications && throughDnd;
}

/// Gets the handler's escalation onto the phone, so it fires offline and
/// with the app closed.
abstract interface class Escalation {
  /// Asks for notifications, exact alarms and full screen alerts.
  Future<void> requestPermissions();

  /// What the phone currently allows.
  Future<AlertReadiness> readiness();

  /// Asks for the final call to be let through Do Not Disturb. On Android
  /// this opens the system's Do Not Disturb access list.
  Future<void> requestDndAccess();

  /// Replaces whatever was scheduled with the ladder for [mission].
  Future<void> schedule(Mission mission, Handler handler, {DateTime? now});

  /// The handler rings back shortly, after they hung up before it was done.
  Future<void> scheduleCallBack(
    Mission mission,
    Handler handler, {
    DateTime? now,
  });

  /// Complete or stood down: nothing more fires.
  Future<void> cancelAll();

  /// Puts the slot they picked in their calendar, through the calendar app.
  Future<bool> addSlotToCalendar(Mission mission, DateTime slot);

  /// Taps on the handler's notifications, including the one that launched
  /// the app.
  Stream<AlertPayload> get taps;

  /// The tap that launched the app, if any. Read once at start up.
  Future<AlertPayload?> launchTap();
}

/// [Escalation] with `flutter_local_notifications`: exact alarms on Android,
/// the time sensitive level on iOS, and a full screen call alert for the
/// final mission call.
class LocalEscalation implements Escalation {
  LocalEscalation({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final _taps = StreamController<AlertPayload>.broadcast();
  Future<void>? _ready;

  Future<void> init() => _ready ??= _init();

  Future<void> _init() async {
    initUkTime();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = AlertPayload.parse(response.payload);
        if (payload != null) _taps.add(payload);
      },
    );
  }

  @override
  Stream<AlertPayload> get taps => _taps.stream;

  @override
  Future<AlertPayload?> launchTap() async {
    await init();
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return AlertPayload.parse(details.notificationResponse?.payload);
  }

  @override
  Future<void> requestPermissions() async {
    await init();
    final android = _android;
    if (android != null) {
      await android.requestNotificationsPermission();
      await android.requestExactAlarmsPermission();
      await android.requestFullScreenIntentPermission();
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    await ios?.requestPermissions(alert: true, sound: true, badge: true);
  }

  @override
  Future<AlertReadiness> readiness() async {
    await init();
    final android = _android;
    if (android != null) {
      return AlertReadiness(
        notifications: await android.areNotificationsEnabled() ?? true,
        throughDnd: await android.hasNotificationPolicyAccess() ?? true,
      );
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final allowed = await ios?.checkPermissions();
    return AlertReadiness(notifications: allowed?.isEnabled ?? true);
  }

  @override
  Future<void> requestDndAccess() async {
    await init();
    await _android?.requestNotificationPolicyAccess();
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> schedule(
    Mission mission,
    Handler handler, {
    DateTime? now,
  }) async {
    await init();
    await _plugin.cancelAll();
    final rungs = ladder(
      now: now ?? DateTime.now(),
      deadline: mission.dossier.deadline,
      lastSafeMoment: mission.dossier.lastSafeMoment,
      committedSlot: mission.committedSlot,
    );
    final throughDnd = await _throughDnd();
    for (final alert in alertsFor(mission, handler, rungs)) {
      await _show(alert, throughDnd: throughDnd);
    }
  }

  @override
  Future<void> scheduleCallBack(
    Mission mission,
    Handler handler, {
    DateTime? now,
  }) async {
    await init();
    final at = callBackAt(
      now: now ?? DateTime.now(),
      deadline: mission.dossier.deadline,
    );
    if (at != null) {
      await _show(
        callBackAlert(mission, handler, at),
        throughDnd: await _throughDnd(),
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }

  Future<bool> _throughDnd() async =>
      await _android?.hasNotificationPolicyAccess() ?? false;

  Future<void> _show(PlannedAlert alert, {required bool throughDnd}) async {
    final channel = alert.channel;
    final sound = channel.sound;
    final voice = sound == null
        ? null
        : RawResourceAndroidNotificationSound(sound);
    final android = channel.isCall
        ? AndroidNotificationDetails(
            // Android fixes a channel's Do Not Disturb bypass when the
            // channel is created, so access granted later needs a new id.
            throughDnd ? '${channel.id}_dnd' : channel.id,
            channel.name,
            channelDescription: channel.description,
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.call,
            fullScreenIntent: true,
            channelBypassDnd: throughDnd,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            sound: voice,
            ongoing: true,
            autoCancel: false,
          )
        : AndroidNotificationDetails(
            channel.id,
            channel.name,
            channelDescription: channel.description,
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
            sound: voice,
          );
    final details = NotificationDetails(
      android: android,
      iOS: const DarwinNotificationDetails(
        interruptionLevel: InterruptionLevel.timeSensitive,
        presentAlert: true,
        presentSound: true,
      ),
    );
    try {
      await _plugin.zonedSchedule(
        id: alert.id,
        scheduledDate: tz.TZDateTime.from(alert.at, london),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        title: alert.title,
        body: alert.body,
        payload: alert.payload.encode(),
      );
    } on PlatformException catch (e) {
      // Exact alarms refused: fall back to inexact rather than nothing.
      debugPrint('Exact alarm refused (${e.code}), scheduling inexact');
      await _plugin.zonedSchedule(
        id: alert.id,
        scheduledDate: tz.TZDateTime.from(alert.at, london),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: alert.title,
        body: alert.body,
        payload: alert.payload.encode(),
      );
    }
  }

  @override
  Future<bool> addSlotToCalendar(Mission mission, DateTime slot) {
    final d = mission.dossier;
    return Add2Calendar.addEvent2Cal(
      Event(
        title: 'Mission ${d.codename}: ${d.objective}',
        description:
            '${d.trap}\n\nLast safe moment ${ukClock(d.lastSafeMoment)}.',
        startDate: slot,
        endDate: slot.add(const Duration(minutes: 30)),
        timeZone: 'Europe/London',
        iosParams: const IOSParams(reminder: Duration(minutes: 10)),
      ),
    );
  }
}
