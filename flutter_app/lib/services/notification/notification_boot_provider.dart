import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../python_bridge/python_bridge.dart';
import 'notification_service.dart';

/// Runs once per app session after the bridge is ready.
/// Re-schedules all enabled reminders and pending study review notifications
/// so they survive app restarts.
final notificationBootProvider = FutureProvider<void>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);

  // ── Re-schedule enabled custom reminders ──────────────────────────────────
  final remindersResult = await bridge.invoke(command: 'list_reminders', data: {});
  final reminders = (remindersResult['items'] as List? ?? [])
      .cast<Map<String, dynamic>>();

  for (final r in reminders) {
    final id = r['id'] as int? ?? 0;
    if ((r['is_enabled'] as int? ?? 1) == 1) {
      await NotificationService.scheduleRepeatingReminder(
        id: id,
        title: r['title'] as String? ?? '',
        message: r['message'] as String?,
        intervalHours: (r['interval_hours'] as num? ?? 2).toDouble(),
        startTime: r['start_time'] as String?,
        endTime: r['end_time'] as String?,
      );
    } else {
      // Make sure disabled reminders are cancelled (covers the case where
      // the app was killed before the cancel completed).
      await NotificationService.cancelReminder(id);
    }
  }

  // ── Re-schedule pending study review notifications ────────────────────────
  final pendingResult =
      await bridge.invoke(command: 'list_pending_reviews', data: {});
  final pending = (pendingResult['items'] as List? ?? [])
      .cast<Map<String, dynamic>>();

  for (final r in pending) {
    final topicId = r['topic_id'] as int? ?? 0;
    final stage = r['review_stage'] as int? ?? 1;
    final notifId = topicId * 100 + stage;
    final dateStr = r['scheduled_date'] as String? ?? '';
    if (dateStr.isEmpty) continue;
    await NotificationService.scheduleStudyReview(
      id: notifId,
      topicName: r['name'] as String? ?? 'Study topic',
      scheduledDate: DateTime.parse(dateStr),
    );
  }
});
