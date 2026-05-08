import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();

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
    // Navigation handled externally via the app router when needed.
  }

  static Future<bool> requestPermissions() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final macos = _plugin.resolvePlatformSpecificImplementation<
        MacOSFlutterLocalNotificationsPlugin>();

    if (android != null) {
      await android.requestNotificationsPermission();
      await android.requestExactAlarmsPermission();
      return true;
    }
    if (ios != null) {
      return await ios.requestPermissions(
              alert: true, badge: true, sound: true) ??
          false;
    }
    if (macos != null) {
      return await macos.requestPermissions(
              alert: true, badge: true, sound: true) ??
          false;
    }
    return true;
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
      9, // 9 AM
    );
    if (scheduled.isBefore(tz.TZDateTime.now(tz.local))) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'study_reviews', 'Study Reviews',
        channelDescription: 'Reminders to review study topics',
        importance: Importance.high,
      ),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );
    try {
      await _plugin.zonedSchedule(
        id, 'Study review due', 'Review: $topicName', scheduled, details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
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

  static Future<void> scheduleRepeatingReminder({
    required int id,
    required String title,
    required String? message,
    required double intervalHours,
    required String? startTime,
    required String? endTime,
  }) async {
    // Cancel previous schedule for this reminder
    await cancelReminder(id);

    final now = tz.TZDateTime.now(tz.local);
    final intervalMs = (intervalHours * 3600 * 1000).toInt();

    // Schedule up to 64 occurrences (iOS APNs limit)
    var next = _nextOccurrence(now, intervalHours, startTime, endTime);
    for (int i = 0; i < 64; i++) {
      if (next == null) break;
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders', 'Custom Reminders',
          channelDescription: 'User-defined repeating reminders',
          importance: Importance.defaultImportance,
        ),
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
      );
      try {
        await _plugin.zonedSchedule(
          id * 1000 + i, title, message ?? '', next, details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: 'reminder:$id',
        );
      } catch (_) {
        await _plugin.zonedSchedule(
          id * 1000 + i, title, message ?? '', next, details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: 'reminder:$id',
        );
      }
      next = next.add(Duration(milliseconds: intervalMs));
      // Stop if we've passed end of day's active window
      if (endTime != null) {
        final parts = endTime.split(':');
        final endHour = int.tryParse(parts[0]) ?? 23;
        if (next.hour > endHour) break;
      }
    }
  }

  static Future<void> cancelReminder(int id) async {
    for (int i = 0; i < 64; i++) {
      await _plugin.cancel(id * 1000 + i);
    }
  }

  static Future<void> cancelAll() async => _plugin.cancelAll();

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
        'journal', 'Journal Reminders',
        channelDescription: 'Daily journal reminders',
        importance: Importance.defaultImportance,
      ),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );
    try {
      await _plugin.zonedSchedule(
        id, title, body, scheduled, details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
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

  static tz.TZDateTime? _nextOccurrence(
    tz.TZDateTime from,
    double intervalHours,
    String? startTime,
    String? endTime,
  ) {
    final intervalMs = (intervalHours * 3600 * 1000).toInt();
    var candidate = from.add(Duration(milliseconds: intervalMs));

    if (startTime != null) {
      final parts = startTime.split(':');
      final startHour = int.tryParse(parts[0]) ?? 0;
      final startMin = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
      final earliest = tz.TZDateTime(
          tz.local, candidate.year, candidate.month, candidate.day,
          startHour, startMin);
      if (candidate.isBefore(earliest)) candidate = earliest;
    }

    if (endTime != null) {
      final parts = endTime.split(':');
      final endHour = int.tryParse(parts[0]) ?? 23;
      final endMin = int.tryParse(parts.length > 1 ? parts[1] : '59') ?? 59;
      final latest = tz.TZDateTime(
          tz.local, candidate.year, candidate.month, candidate.day,
          endHour, endMin);
      if (candidate.isAfter(latest)) return null;
    }

    return candidate;
  }
}
