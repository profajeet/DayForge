import 'dart:async';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../services/notification/notification_service.dart';

class ActiveTimer {
  final int entryId;
  final DateTime startTime;
  final String taskName;
  final String? category;

  const ActiveTimer({
    required this.entryId,
    required this.startTime,
    required this.taskName,
    this.category,
  });

  Duration get elapsed => DateTime.now().difference(startTime);

  String get elapsedFormatted {
    final d = elapsed;
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

class TimerNotifier extends StateNotifier<ActiveTimer?> {
  static const _keyId = 'timer_entry_id';
  static const _keyStart = 'timer_start_ms';
  static const _keyTask = 'timer_task';
  static const _keyCat = 'timer_category';

  Timer? _ticker;

  TimerNotifier() : super(null) {
    _restore();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getInt(_keyId);
    final startMs = prefs.getInt(_keyStart);
    final task = prefs.getString(_keyTask);
    if (id != null && startMs != null && task != null) {
      final category = prefs.getString(_keyCat);
      state = ActiveTimer(
        entryId: id,
        startTime: DateTime.fromMillisecondsSinceEpoch(startMs),
        taskName: task,
        category: category,
      );
      _startTick();
      try {
        await NotificationService.showTimerNotification(task, category);
      } catch (_) {}
    }
  }

  void _startTick() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state != null) {
        state = ActiveTimer(
          entryId: state!.entryId,
          startTime: state!.startTime,
          taskName: state!.taskName,
          category: state!.category,
        );
        final s = state;
        if (s != null) {
          NotificationService.showTimerNotification(
            s.taskName, s.category,
            elapsed: s.elapsedFormatted,
          ).catchError((_) {});
        }
      }
    });
  }

  Future<void> start({
    required int entryId,
    required DateTime startTime,
    required String taskName,
    String? category,
  }) async {
    state = ActiveTimer(
      entryId: entryId,
      startTime: startTime,
      taskName: taskName,
      category: category,
    );
    _startTick();
    try {
      await NotificationService.showTimerNotification(taskName, category);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyId, entryId);
    await prefs.setInt(_keyStart, startTime.millisecondsSinceEpoch);
    await prefs.setString(_keyTask, taskName);
    if (category != null) {
      await prefs.setString(_keyCat, category);
    } else {
      await prefs.remove(_keyCat);
    }
  }

  Future<void> stop() async {
    _ticker?.cancel();
    state = null;
    try {
      await NotificationService.cancelTimerNotification();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyId);
    await prefs.remove(_keyStart);
    await prefs.remove(_keyTask);
    await prefs.remove(_keyCat);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}

final timerProvider =
    StateNotifierProvider<TimerNotifier, ActiveTimer?>((ref) => TimerNotifier());
