import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../handlers/handler.dart';
import '../mission/mission.dart';
import '../mission/uk_time.dart';
import 'alerts.dart';

/// Whether the handler's alerts can reach them as things stand.
class AlertReadiness {
  const AlertReadiness({this.notifications = true, this.throughDnd = true});

  /// Notifications are allowed for the app.
  final bool notifications;

  /// The handler's calls are let through Do Not Disturb.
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

  /// Replaces whatever was scheduled with every alarm still to come for
  /// [mission]. [now] is the app's clock, and [skew] is how far the test
  /// panel has moved it ahead of the phone's: each alarm fires that much
  /// sooner in real time.
  Future<void> schedule(
    Mission mission,
    Handler handler, {
    required DateTime now,
    Duration skew = Duration.zero,
  });

  /// Complete or stood down: nothing more fires.
  Future<void> cancelAll();

  /// Shows [alert] straight away, for testing how it arrives.
  Future<void> fireNow(PlannedAlert alert);

  /// How many alarms the phone is holding for the app.
  Future<int> pendingCount();

  /// Taps on the handler's notifications, including the one that launched
  /// the app.
  Stream<AlertPayload> get taps;

  /// The tap that launched the app, if any. Read once at start up.
  Future<AlertPayload?> launchTap();
}

/// [Escalation] with `flutter_local_notifications`: exact alarms on Android,
/// the time sensitive level on iOS, and a full screen call alert each time
/// the handler rings.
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
        if (payload == null) return;
        final id = response.id;
        if (id != null) unawaited(_plugin.cancel(id: id));
        _taps.add(payload);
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
    required DateTime now,
    Duration skew = Duration.zero,
  }) async {
    await init();
    await _plugin.cancelAll();
    final throughDnd = await _throughDnd();
    for (final alert in alertsFor(mission, handler, now)) {
      await _schedule(alert, alert.at.subtract(skew), throughDnd: throughDnd);
    }
  }

  @override
  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }

  @override
  Future<void> fireNow(PlannedAlert alert) async {
    await init();
    await _plugin.show(
      id: alert.id,
      title: alert.title,
      body: alert.body,
      notificationDetails: _details(alert, throughDnd: await _throughDnd()),
      payload: alert.payload.encode(),
    );
  }

  @override
  Future<int> pendingCount() async {
    await init();
    return (await _plugin.pendingNotificationRequests()).length;
  }

  Future<bool> _throughDnd() async =>
      await _android?.hasNotificationPolicyAccess() ?? false;

  NotificationDetails _details(PlannedAlert alert, {required bool throughDnd}) {
    final channel = alert.channel;
    final sound = channel.sound;
    final voice = sound == null
        ? null
        : RawResourceAndroidNotificationSound(sound);
    final android = AndroidNotificationDetails(
      // Android fixes a channel's Do Not Disturb bypass when the channel is
      // created, so access granted later needs a new id.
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
    );
    return NotificationDetails(
      android: android,
      iOS: const DarwinNotificationDetails(
        interruptionLevel: InterruptionLevel.timeSensitive,
        presentAlert: true,
        presentSound: true,
      ),
    );
  }

  Future<void> _schedule(
    PlannedAlert alert,
    DateTime at, {
    required bool throughDnd,
  }) async {
    final details = _details(alert, throughDnd: throughDnd);
    try {
      await _plugin.zonedSchedule(
        id: alert.id,
        scheduledDate: tz.TZDateTime.from(at, london),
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
        scheduledDate: tz.TZDateTime.from(at, london),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: alert.title,
        body: alert.body,
        payload: alert.payload.encode(),
      );
    }
  }
}
