import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> initialize({String? timeZoneName}) async {
    if (_initialized) return;
    tz_data.initializeTimeZones();

    if (timeZoneName != null && timeZoneName.isNotEmpty) {
      try {
        tz.setLocalLocation(tz.getLocation(timeZoneName));
      } catch (e) {
        debugPrint('Timezone not found: $timeZoneName, using UTC');
      }
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const linux = LinuxInitializationSettings(defaultActionName: 'Open');

    await _plugin.initialize(
      const InitializationSettings(
          android: android, iOS: darwin, macOS: darwin, linux: linux),
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    _initialized = true;
  }

  static void _onNotificationTap(NotificationResponse response) {
    debugPrint('Notification tapped: ${response.payload}');
  }

  /// Request all permissions required for notifications to fire reliably on
  /// real devices.  Must be called from a UI context (shows system dialogs).
  static Future<bool> requestPermissions() async {
    if (Platform.isAndroid) {
      // 1. POST_NOTIFICATIONS — runtime permission on Android 13+.
      final notif = await Permission.notification.request();

      // 2. SCHEDULE_EXACT_ALARM — required for alarms to fire on time.
      //    Opens the "Alarms & Reminders" Settings page on Android 12+.
      final alarm = await Permission.scheduleExactAlarm.status;
      if (!alarm.isGranted) {
        await Permission.scheduleExactAlarm.request();
      }

      // 3. Battery optimisation exemption — THE most common reason
      //    notifications never fire on real devices. OEM power managers
      //    (Samsung, Xiaomi, Huawei, OnePlus …) kill the alarm receiver
      //    when the app is in the background unless this is granted.
      final battery = await Permission.ignoreBatteryOptimizations.status;
      if (!battery.isGranted) {
        await Permission.ignoreBatteryOptimizations.request();
      }

      return notif.isGranted;
    }

    if (Platform.isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(
              alert: true, badge: true, sound: true) ??
          false;
    }

    if (Platform.isMacOS) {
      final macos = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      return await macos?.requestPermissions(
              alert: true, badge: true, sound: true) ??
          false;
    }

    return true;
  }

  /// Returns a human-readable map of the current permission states so the
  /// Settings sheet can show users exactly what needs to be fixed.
  static Future<Map<String, bool>> checkPermissionStatus() async {
    if (!Platform.isAndroid) return {'notifications': true};
    return {
      'notifications': await Permission.notification.isGranted,
      'exactAlarm': await Permission.scheduleExactAlarm.isGranted,
      'batteryOptimization':
          await Permission.ignoreBatteryOptimizations.isGranted,
    };
  }

  /// Opens the system notification settings page for this app.
  static Future<void> openNotificationSettings() async =>
      openAppSettings();

  /// Sends an immediate notification to confirm the full pipeline is working.
  static Future<void> sendTestNotification() async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'dayforge_test', 'Test Notifications',
        channelDescription: 'Used to verify notification delivery',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
      ),
      iOS: DarwinNotificationDetails(
          presentSound: true, presentAlert: true, presentBanner: true),
      macOS: DarwinNotificationDetails(presentSound: true),
    );
    await _plugin.show(
      99999,
      'DayForge — Notification test',
      'Notifications are working correctly!',
      details,
    );
  }

  // ── Journal daily notifications ──────────────────────────────────────────

  static Future<void> scheduleMorningJournalReminder() async {
    await _scheduleDailyAt(
      id: 1001,
      title: 'Good morning!',
      body: 'Start your daily journal — plan your day.',
      hour: 6,
      minute: 0,
      payload: 'journal:morning',
    );
  }

  static Future<void> scheduleEveningJournalReminder() async {
    await _scheduleDailyAt(
      id: 1002,
      title: 'Evening reflection',
      body: 'Complete your end-of-day journal review.',
      hour: 21,
      minute: 0,
      payload: 'journal:evening',
    );
  }

  // ── Period check-in notifications ─────────────────────────────────────────

  static Future<void> schedulePeriodReminder({
    required int id,
    required String periodName,
    required int hour,
    required int minute,
  }) async {
    await _scheduleDailyAt(
      id: 2000 + id,
      title: 'Period check-in: $periodName',
      body: 'Log what you accomplished during $periodName.',
      hour: hour,
      minute: minute,
      payload: 'period:$periodName',
    );
  }

  static Future<void> cancelPeriodReminder(int id) async {
    await _plugin.cancel(2000 + id);
  }

  // ── Study review notifications ────────────────────────────────────────────

  static Future<void> scheduleStudyReview({
    required int id,
    required String topicName,
    required DateTime scheduledDate,
  }) async {
    final scheduled = tz.TZDateTime(
      tz.local,
      scheduledDate.year,
      scheduledDate.month,
      scheduledDate.day,
      9,
    );
    if (scheduled.isBefore(tz.TZDateTime.now(tz.local))) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'study_reviews', 'Study Reviews',
        channelDescription: 'Reminders to review study topics',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
      ),
      iOS: DarwinNotificationDetails(presentSound: true, presentBanner: true),
      macOS: DarwinNotificationDetails(presentSound: true),
    );
    try {
      await _plugin.zonedSchedule(
        id, 'Study review due', 'Review: $topicName', scheduled, details,
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'study:$id',
      );
    } catch (_) {
      await _plugin.zonedSchedule(
        id, 'Study review due', 'Review: $topicName', scheduled, details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'study:$id',
      );
    }
  }

  // ── Custom repeating reminders ────────────────────────────────────────────

  /// Schedules a repeating reminder. Returns a diagnostic result so the caller
  /// can surface scheduling failures to the user.
  ///
  /// Result keys:
  ///   'scheduled' (int) — number of notifications successfully scheduled
  ///   'mode'      (String) — 'alarmClock' | 'inexact' | 'failed'
  ///   'firstAt'   (DateTime?) — when the first notification will fire
  ///   'error'     (String?) — error message if any
  static Future<Map<String, dynamic>> scheduleRepeatingReminder({
    required int id,
    required String title,
    required String? message,
    required double intervalHours,
    required String? startTime,
    required String? endTime,
  }) async {
    await cancelReminder(id);

    final now = tz.TZDateTime.now(tz.local);
    final intervalMs = (intervalHours * 3600 * 1000).toInt();

    // Fire the FIRST reminder soon (within 5 minutes) so the user gets quick
    // feedback that scheduling works. Subsequent reminders follow the
    // configured interval. Without this, a "every 2 hours" reminder would not
    // produce ANY visible notification for 2 hours after enabling it — making
    // it impossible to tell if scheduling failed.
    const firstDelayCapMs = 5 * 60 * 1000; // 5 minutes
    final firstDelayMs =
        intervalMs < firstDelayCapMs ? intervalMs : firstDelayCapMs;
    var next = _adjustToWindow(
      now.add(Duration(milliseconds: firstDelayMs)),
      startTime,
      endTime,
    );

    final firstAt = next;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'reminders', 'Custom Reminders',
        channelDescription: 'User-defined repeating reminders',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: false,
        visibility: NotificationVisibility.public,
      ),
      iOS: DarwinNotificationDetails(presentSound: true, presentBanner: true),
      macOS: DarwinNotificationDetails(presentSound: true),
    );

    int scheduled = 0;
    String mode = 'alarmClock';
    String? error;

    for (int i = 0; i < 64 && next != null; i++) {
      try {
        await _plugin.zonedSchedule(
          id * 1000 + i, title, message ?? '', next, details,
          androidScheduleMode: AndroidScheduleMode.alarmClock,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: 'reminder:$id',
        );
        scheduled++;
      } catch (e) {
        try {
          await _plugin.zonedSchedule(
            id * 1000 + i, title, message ?? '', next, details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload: 'reminder:$id',
          );
          scheduled++;
          if (mode == 'alarmClock') mode = 'inexact';
        } catch (e2) {
          mode = 'failed';
          error = e2.toString();
          break;
        }
      }
      final candidate = next.add(Duration(milliseconds: intervalMs));
      next = _adjustToWindow(candidate, startTime, endTime);
    }

    return {
      'scheduled': scheduled,
      'mode': mode,
      'firstAt': firstAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(firstAt.millisecondsSinceEpoch),
      'error': error,
    };
  }

  /// Schedules a one-shot test notification N seconds in the future so users
  /// can verify the OS-level scheduling pipeline works for THEIR device.
  /// Returns the same diagnostic shape as scheduleRepeatingReminder.
  static Future<Map<String, dynamic>> scheduleTestInSeconds(int seconds) async {
    final fireAt =
        tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'reminders', 'Custom Reminders',
        channelDescription: 'User-defined repeating reminders',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
      ),
      iOS: DarwinNotificationDetails(presentSound: true, presentBanner: true),
      macOS: DarwinNotificationDetails(presentSound: true),
    );
    String mode = 'alarmClock';
    String? error;
    try {
      await _plugin.zonedSchedule(
        99998, 'Scheduled test', 'If you see this, scheduling works.',
        fireAt, details,
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'test:scheduled',
      );
    } catch (e) {
      try {
        await _plugin.zonedSchedule(
          99998, 'Scheduled test', 'If you see this, scheduling works.',
          fireAt, details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: 'test:scheduled',
        );
        mode = 'inexact';
      } catch (e2) {
        mode = 'failed';
        error = e2.toString();
      }
    }
    return {
      'mode': mode,
      'firstAt': DateTime.fromMillisecondsSinceEpoch(
          fireAt.millisecondsSinceEpoch),
      'error': error,
    };
  }

  static Future<void> cancelReminder(int id) async {
    for (int i = 0; i < 64; i++) {
      await _plugin.cancel(id * 1000 + i);
    }
  }

  static Future<void> cancelById(int id) async => _plugin.cancel(id);

  static Future<void> cancelAll() async => _plugin.cancelAll();

  // ── Running timer notification ────────────────────────────────────────────

  static const int _timerNotifId = 88888;

  static Future<void> showTimerNotification(
      String taskName, String? category, {String elapsed = ''}) async {
    final body = elapsed.isNotEmpty ? elapsed : (category ?? 'Timer running');
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'timer_running', 'Running Timer',
        channelDescription: 'Shows elapsed time while a timer is active',
        importance: Importance.low,
        priority: Priority.low,
        ongoing: true,
        autoCancel: false,
        playSound: false,
        enableVibration: false,
        icon: '@mipmap/ic_launcher',
        subText: category,
        usesChronometer: false,
        showWhen: false,
      ),
      iOS: const DarwinNotificationDetails(presentSound: false, presentBanner: false),
      macOS: const DarwinNotificationDetails(presentSound: false),
    );
    await _plugin.show(_timerNotifId, taskName, body, details,
        payload: 'timer');
  }

  static Future<void> cancelTimerNotification() async =>
      _plugin.cancel(_timerNotifId);

  // ── Helpers ───────────────────────────────────────────────────────────────

  static Future<void> _scheduleDailyAt({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    String? payload,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'journal_reminders', 'Journal Reminders',
        channelDescription: 'Daily journal reminders',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        enableLights: true,
      ),
      iOS: DarwinNotificationDetails(presentSound: true, presentBanner: true),
      macOS: DarwinNotificationDetails(presentSound: true),
    );
    try {
      await _plugin.zonedSchedule(
        id, title, body, scheduled, details,
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: payload,
      );
    } catch (_) {
      await _plugin.zonedSchedule(
        id, title, body, scheduled, details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: payload,
      );
    }
  }

  // Adjusts candidate to fit within the active window.
  // Returns null if no valid slot exists within the next 90 days.
  static tz.TZDateTime? _adjustToWindow(
    tz.TZDateTime candidate,
    String? startTime,
    String? endTime,
  ) {
    if (startTime == null && endTime == null) return candidate;

    int startH = 0, startM = 0, endH = 23, endM = 59;
    if (startTime != null) {
      final p = startTime.split(':');
      startH = int.tryParse(p[0]) ?? 0;
      startM = int.tryParse(p.length > 1 ? p[1] : '0') ?? 0;
    }
    if (endTime != null) {
      final p = endTime.split(':');
      endH = int.tryParse(p[0]) ?? 23;
      endM = int.tryParse(p.length > 1 ? p[1] : '59') ?? 59;
    }

    for (int dayOffset = 0; dayOffset < 90; dayOffset++) {
      final base = dayOffset == 0 ? candidate : tz.TZDateTime(
        tz.local,
        candidate.year,
        candidate.month,
        candidate.day + dayOffset,
        startH,
        startM,
      );

      final windowStart = tz.TZDateTime(
          tz.local, base.year, base.month, base.day, startH, startM);
      final windowEnd = tz.TZDateTime(
          tz.local, base.year, base.month, base.day, endH, endM);

      if (base.isBefore(windowStart)) return windowStart;
      if (!base.isAfter(windowEnd)) return base;
      // Past end of window — try start of next day
    }
    return null;
  }
}
