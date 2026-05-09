import 'dart:async';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/python_bridge/python_bridge.dart';
import '../models/journal_models.dart';

// ── Global data-change signal ─────────────────────────────────────────────
// Increment this whenever todo/journal data changes so dashboard providers
// that watch it will automatically re-run their DB query.
final dataChangeProvider = StateProvider<int>((ref) => 0);

// ── Period definitions ────────────────────────────────────────────────────

final periodDefinitionsProvider = FutureProvider<List<PeriodDefinition>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result = await bridge.invoke(command: 'get_period_definitions', data: {});
  final items = result['items'] as List? ?? [];
  return items.map((e) => PeriodDefinition.fromMap(e as Map<String, dynamic>)).toList();
});

// ── Period check-ins for a date ───────────────────────────────────────────

final periodCheckinsProvider =
    FutureProvider.family<Map<String, String>, String>((ref, date) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result =
      await bridge.invoke(command: 'get_period_checkins', data: {'date': date});
  final items = result['items'] as List? ?? [];
  return {
    for (final item in items)
      (item as Map)['period_name'] as String: item['what_done'] as String? ?? ''
  };
});

// ── Habit definitions (cached, rarely change) ─────────────────────────────

final habitDefinitionsProvider = FutureProvider<List<HabitDefinition>>((ref) async {
  final bridgeAsync = ref.watch(pythonBridgeProvider);
  return bridgeAsync.when(
    data: (bridge) async {
      final result = await bridge.invoke(
          command: 'get_habit_definitions', data: {});
      final items = result['items'] as List? ?? [];
      return items.map((e) => HabitDefinition.fromMap(e as Map<String, dynamic>)).toList();
    },
    loading: () => Future.value([]),
    error: (_, __) => Future.value([]),
  );
});

// ── Journal list for a month ───────────────────────────────────────────────

final journalListProvider =
    FutureProvider.family<List<Map<String, dynamic>>, ({int year, int month})>(
        (ref, params) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result = await bridge.invoke(
    command: 'get_journal_list',
    data: {'year': params.year, 'month': params.month},
  );
  final items = result['items'] as List? ??
      (result.containsKey('entry_date') ? [result] : []);
  return items.cast<Map<String, dynamic>>();
});

// ── Single journal entry ───────────────────────────────────────────────────

final journalEntryProvider =
    FutureProvider.family<JournalDraft, String>((ref, date) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result = await bridge.invoke(command: 'get_journal', data: {'date': date});
  if (result.isEmpty) return JournalDraft.forDate(date);
  return JournalDraft.fromMap(result);
});

// ── Mutable draft notifier (in-memory editing state) ─────────────────────

class JournalDraftNotifier extends StateNotifier<JournalDraft> {
  final PythonBridge _bridge;
  Timer? _autoSaveTimer;

  JournalDraftNotifier(this._bridge, JournalDraft initial) : super(initial) {
    addListener((_) => _scheduleAutoSave(), fireImmediately: false);
  }

  void _scheduleAutoSave() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(seconds: 3), () async {
      try {
        await save();
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    // Fire-and-forget final save so any pending changes are persisted
    // even when the user navigates away before the 3-second debounce fires.
    _bridge.invoke(command: 'save_journal', data: state.toMap());
    super.dispose();
  }

  void update(JournalDraft Function(JournalDraft) updater) {
    state = updater(state);
  }

  void setWakeTime(String? v) => state = _copy(wakeTime: v);
  void setSleepTime(String? v) => state = _copy(sleepTime: v);
  void setEnergy(int v) => state = _copy(energyLevel: v);
  void setMentalState(String v) => state = _copy(mentalState: v);
  void setWins(String v) => state = _copy(wins: v);
  void setImprovement(String v) => state = _copy(improvement: v);
  void setTomorrowPlan(String v) => state = _copy(tomorrowPlan: v);
  void setBlockers(String v) => state = _copy(blockers: v);
  void setPhdHours(double? v) => state = _copy(phdHoursEst: v);
  void setStartupHours(double? v) => state = _copy(startupHoursEst: v);
  void setOtherHours(double? v) => state = _copy(otherHoursEst: v);
  void setCaptureNotes(String v) => state = _copy(captureNotes: v);
  void setEodPhd(String? v) => state = _copy(eodPhdStatus: v);
  void setEodStartup(String? v) => state = _copy(eodStartupStatus: v);

  void toggleHabit(String key, bool value) {
    final updated = Map<String, bool>.from(state.habitCompletions);
    updated[key] = value;
    state = _copy(habitCompletions: updated);
    _bridge.invoke(command: 'toggle_habit', data: {
      'habit_key': key,
      'date': state.entryDate,
      'value': value,
    });
  }

  void updateBlock(int hour, {String? plan, String? actual}) {
    final blocks = List<HourlyBlock>.from(state.hourlyBlocks);
    final idx = blocks.indexWhere((b) => b.hour == hour);
    if (idx >= 0) {
      if (plan != null) blocks[idx].planText = plan;
      if (actual != null) blocks[idx].actualText = actual;
      state = _copy(hourlyBlocks: blocks);
    }
  }

  void addTodo(String text, String priority) {
    final todos = List<TodoItem>.from(state.todoItems)
      ..add(TodoItem(priority: priority, text: text));
    state = _copy(todoItems: todos);
  }

  void toggleTodo(int index) {
    final todos = List<TodoItem>.from(state.todoItems);
    todos[index].isDone = !todos[index].isDone;
    state = _copy(todoItems: todos);
    // Save immediately so dashboard reflects the change without waiting for debounce.
    _autoSaveTimer?.cancel();
    _bridge.invoke(command: 'save_journal', data: state.toMap());
  }

  void removeTodo(int index) {
    final todos = List<TodoItem>.from(state.todoItems)..removeAt(index);
    state = _copy(todoItems: todos);
  }

  Future<void> save() async {
    await _bridge.invoke(command: 'save_journal', data: state.toMap());
  }

  Future<void> saveEod() async {
    final updated = _copy(eodFilled: true);
    state = updated;
    await _bridge.invoke(command: 'save_journal', data: state.toMap());
  }

  JournalDraft _copy({
    String? wakeTime,
    String? sleepTime,
    Map<String, bool>? habitCompletions,
    int? energyLevel,
    String? mentalState,
    String? wins,
    String? improvement,
    String? tomorrowPlan,
    String? blockers,
    double? phdHoursEst,
    double? startupHoursEst,
    double? otherHoursEst,
    List<HourlyBlock>? hourlyBlocks,
    List<TodoItem>? todoItems,
    String? captureNotes,
    String? eodPhdStatus,
    String? eodStartupStatus,
    bool? eodFilled,
  }) {
    return JournalDraft(
      entryDate: state.entryDate,
      wakeTime: wakeTime ?? state.wakeTime,
      sleepTime: sleepTime ?? state.sleepTime,
      habitCompletions: habitCompletions ?? state.habitCompletions,
      energyLevel: energyLevel ?? state.energyLevel,
      mentalState: mentalState ?? state.mentalState,
      wins: wins ?? state.wins,
      improvement: improvement ?? state.improvement,
      tomorrowPlan: tomorrowPlan ?? state.tomorrowPlan,
      blockers: blockers ?? state.blockers,
      phdHoursEst: phdHoursEst ?? state.phdHoursEst,
      startupHoursEst: startupHoursEst ?? state.startupHoursEst,
      otherHoursEst: otherHoursEst ?? state.otherHoursEst,
      hourlyBlocks: hourlyBlocks ?? state.hourlyBlocks,
      todoItems: todoItems ?? state.todoItems,
      captureNotes: captureNotes ?? state.captureNotes,
      eodPhdStatus: eodPhdStatus ?? state.eodPhdStatus,
      eodStartupStatus: eodStartupStatus ?? state.eodStartupStatus,
      eodFilled: eodFilled ?? state.eodFilled,
    );
  }
}

final journalDraftProvider = StateNotifierProvider.family
    .autoDispose<JournalDraftNotifier, JournalDraft, String>(
  (ref, date) {
    // Bridge must be available; if not, we use a no-op placeholder
    final bridgeAsync = ref.watch(pythonBridgeProvider);
    final bridge = bridgeAsync.valueOrNull;
    if (bridge == null) {
      throw StateError('Bridge not initialized');
    }
    final existingAsync = ref.watch(journalEntryProvider(date));
    final initial = existingAsync.valueOrNull ?? JournalDraft.forDate(date);
    return JournalDraftNotifier(bridge, initial);
  },
);
