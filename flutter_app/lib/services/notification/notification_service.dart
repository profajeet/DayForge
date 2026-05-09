import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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
    await cancelReminder(id);

    final now = tz.TZDateTime.now(tz.local);
    final intervalMs = (intervalHours * 3600 * 1000).toInt();

    // Start from intervalHours in the future, adjusted to active window
    var next = _adjustToWindow(
      now.add(Duration(milliseconds: intervalMs)),
      startTime,
      endTime,
    );

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'reminders', 'Custom Reminders',
        channelDescription: 'User-defined repeating reminders',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
      ),
      iOS: DarwinNotificationDetails(presentSound: true, presentBanner: true),
      macOS: DarwinNotificationDetails(presentSound: true),
    );

    for (int i = 0; i < 64 && next != null; i++) {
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
      final candidate = next.add(Duration(milliseconds: intervalMs));
      next = _adjustToWindow(candidate, startTime, endTime);
    }
  }

  static Future<void> cancelReminder(int id) async {
    for (int i = 0; i < 64; i++) {
      await _plugin.cancel(id * 1000 + i);
    }
  }

  static Future<void> cancelById(int id) async => _plugin.cancel(id);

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
