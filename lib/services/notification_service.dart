import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';

import '../models/task.dart';

/// Fires whenever a notification is tapped (foreground, background, or from
/// a terminated app). The payload is the task id, so the UI layer can
/// navigate straight to the relevant task screen.
final StreamController<String> notificationTapStream =
    StreamController<String>.broadcast();

/// Must be a top-level or static function so it can run in the background
/// isolate that Android spawns to deliver notification taps when the app
/// process isn't already running.
@pragma('vm:entry-point')
void _onBackgroundNotificationResponse(NotificationResponse response) {
  final payload = response.payload;
  if (payload != null && payload.isNotEmpty) {
    notificationTapStream.add(payload);
  }
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const _channelId = 'task_reminders_v2';
  static const _channelName = 'Task Reminders';
  static const _channelDescription =
      'Reminders for tasks you scheduled in the to-do app';

  bool _initialized = false;

  /// Sets up timezones, the Android notification channel, and callbacks.
  /// Must be called once, before scheduling or requesting permissions.
  Future<void> init() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    try {
      final localTz = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(localTz.identifier));
    } catch (e) {
      debugPrint('Could not resolve device timezone, defaulting to UTC: $e');
    }

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false, // we ask explicitly, see requestPermissions()
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        // App was in foreground/background but process alive.
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) {
          notificationTapStream.add(payload);
        }
      },
      onDidReceiveBackgroundNotificationResponse:
          _onBackgroundNotificationResponse,
    );

    // Android 8+ requires a channel; importance high so it can alert while
    // the phone is locked / app is closed.
    const androidChannel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDescription,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(androidChannel);

    _initialized = true;
  }

  /// If the app was launched by tapping a notification (cold start), returns
  /// the task id payload so the UI can navigate on first frame.
  Future<String?> getLaunchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details != null &&
        details.didNotificationLaunchApp &&
        details.notificationResponse?.payload != null) {
      return details.notificationResponse!.payload;
    }
    return null;
  }

  /// Requests the notification permission (Android 13+ / iOS) and the
  /// exact-alarm permission (Android 12+). Safe to call multiple times.
  /// Returns true if the app can schedule exact, alerting reminders.
  Future<bool> requestPermissions() async {
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final iosImpl = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();

    bool notificationsGranted = true;
    if (androidImpl != null) {
      notificationsGranted =
          await androidImpl.requestNotificationsPermission() ?? false;
      // Android 12+ ("exact alarms") — needed so the reminder fires at the
      // precise minute even in Doze / battery-saver states.
      await androidImpl.requestExactAlarmsPermission();
    } else if (iosImpl != null) {
      notificationsGranted = await iosImpl.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return notificationsGranted;
  }

  Future<bool> canScheduleExactAlarms() async {
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) return true; // iOS has no such concept
    return await androidImpl.canScheduleExactNotifications() ?? false;
  }

  /// Schedules (or reschedules) a one-off alarm/notification for [task].
  /// Uses exactAllowWhileIdle so it still fires while the device is in Doze,
  /// the app is closed, the screen is locked, or offline. Works with zero
  /// network access — this is purely on-device OS alarm scheduling.
  Future<void> scheduleTaskReminder(Task task) async {
    if (!task.reminderEnabled) {
      await cancelTaskReminder(task);
      return;
    }
    final scheduledDate = tz.TZDateTime.from(task.dateTime, tz.local);
    if (scheduledDate.isBefore(tz.TZDateTime.now(tz.local))) {
      // Don't schedule reminders in the past.
      return;
    }

    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.alarm,
      fullScreenIntent: true, // lets it alert even over the lock screen
      visibility: NotificationVisibility.public,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT: Loops the sound
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );
    final details =
        NotificationDetails(android: androidDetails, iOS: iosDetails);

    await _plugin.zonedSchedule(
      task.notificationId,
      task.title,
      _bodyFor(task),
      scheduledDate,
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: task.id,
      matchDateTimeComponents: null, // one-off, not repeating
    );
  }

  String _bodyFor(Task task) {
    if (task.notes != null && task.notes!.trim().isNotEmpty) {
      return task.notes!.trim();
    }
    return 'Reminder due now';
  }

  Future<void> cancelTaskReminder(Task task) async {
    await _plugin.cancel(task.notificationId);
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }
}
