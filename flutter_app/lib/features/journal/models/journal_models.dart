class HabitDefinition {
  final String key;
  final String label;
  final int sortOrder;

  const HabitDefinition({
    required this.key,
    required this.label,
    required this.sortOrder,
  });

  factory HabitDefinition.fromMap(Map<String, dynamic> m) => HabitDefinition(
        key: m['key'] as String,
        label: m['label'] as String,
        sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
      );
}

class HourlyBlock {
  final int hour;
  String planText;
  String actualText;

  HourlyBlock({required this.hour, this.planText = '', this.actualText = ''});

  Map<String, dynamic> toMap() => {
        'hour': hour,
        'plan_text': planText.isEmpty ? null : planText,
        'actual_text': actualText.isEmpty ? null : actualText,
      };
}

class TodoItem {
  final String priority; // 'p1' | 'p2' | 'p3'
  String text;
  bool isDone;

  TodoItem({required this.priority, required this.text, this.isDone = false});

  Map<String, dynamic> toMap() => {
        'priority': priority,
        'text': text,
        'is_done': isDone,
      };
}

class JournalDraft {
  // Header / Morning
  String entryDate;
  String? wakeTime;
  String? sleepTime;
  Map<String, bool> habitCompletions;
  int? energyLevel;
  String mentalState;

  // Planning
  String wins;
  String improvement;
  String tomorrowPlan;
  String blockers;
  double? phdHoursEst;
  double? startupHoursEst;
  double? otherHoursEst;

  // Schedule
  List<HourlyBlock> hourlyBlocks;

  // Todo
  List<TodoItem> todoItems;

  // Notes / Evening
  String captureNotes;
  String? eodPhdStatus;
  String? eodStartupStatus;
  bool eodFilled;

  JournalDraft({
    required this.entryDate,
    this.wakeTime,
    this.sleepTime,
    Map<String, bool>? habitCompletions,
    this.energyLevel,
    this.mentalState = '',
    this.wins = '',
    this.improvement = '',
    this.tomorrowPlan = '',
    this.blockers = '',
    this.phdHoursEst,
    this.startupHoursEst,
    this.otherHoursEst,
    List<HourlyBlock>? hourlyBlocks,
    List<TodoItem>? todoItems,
    this.captureNotes = '',
    this.eodPhdStatus,
    this.eodStartupStatus,
    this.eodFilled = false,
  })  : habitCompletions = habitCompletions ?? {},
        hourlyBlocks = hourlyBlocks ??
            List.generate(
                19, (i) => HourlyBlock(hour: i + 5)),
        todoItems = todoItems ?? [];

  factory JournalDraft.forDate(String date) => JournalDraft(entryDate: date);

  factory JournalDraft.fromMap(Map<String, dynamic> m) {
    final blocks = (m['hourly_blocks'] as List? ?? [])
        .map((b) => HourlyBlock(
              hour: (b['hour'] as num).toInt(),
              planText: b['plan_text'] as String? ?? '',
              actualText: b['actual_text'] as String? ?? '',
            ))
        .toList();

    // Fill missing hours
    final blockMap = {for (final b in blocks) b.hour: b};
    final fullBlocks =
        List.generate(19, (i) => blockMap[i + 5] ?? HourlyBlock(hour: i + 5));

    final todos = (m['todo_items'] as List? ?? [])
        .map((t) => TodoItem(
              priority: t['priority'] as String? ?? 'p3',
              text: t['text'] as String? ?? '',
              isDone: (t['is_done'] as int? ?? 0) == 1,
            ))
        .toList();

    final habits = (m['habit_completions'] as Map?)?.cast<String, dynamic>() ?? {};

    return JournalDraft(
      entryDate: m['entry_date'] as String,
      wakeTime: m['wake_time'] as String?,
      sleepTime: m['sleep_time'] as String?,
      habitCompletions:
          habits.map((k, v) => MapEntry(k, v == true || v == 1)),
      energyLevel: (m['energy_level'] as num?)?.toInt(),
      mentalState: m['mental_state'] as String? ?? '',
      wins: m['wins'] as String? ?? '',
      improvement: m['improvement'] as String? ?? '',
      tomorrowPlan: m['tomorrow_plan'] as String? ?? '',
      blockers: m['blockers'] as String? ?? '',
      phdHoursEst: (m['phd_hours_est'] as num?)?.toDouble(),
      startupHoursEst: (m['startup_hours_est'] as num?)?.toDouble(),
      otherHoursEst: (m['other_hours_est'] as num?)?.toDouble(),
      hourlyBlocks: fullBlocks,
      todoItems: todos,
      captureNotes: m['capture_notes'] as String? ?? '',
      eodPhdStatus: m['eod_phd_status'] as String?,
      eodStartupStatus: m['eod_startup_status'] as String?,
      eodFilled: (m['eod_filled'] as int? ?? 0) == 1,
    );
  }

  Map<String, dynamic> toMap() => {
        'entry_date': entryDate,
        'day_of_week': _dayName(),
        'wake_time': wakeTime,
        'sleep_time': sleepTime,
        'energy_level': energyLevel,
        'mental_state': mentalState.isEmpty ? null : mentalState,
        'wins': wins.isEmpty ? null : wins,
        'improvement': improvement.isEmpty ? null : improvement,
        'tomorrow_plan': tomorrowPlan.isEmpty ? null : tomorrowPlan,
        'blockers': blockers.isEmpty ? null : blockers,
        'phd_hours_est': phdHoursEst,
        'startup_hours_est': startupHoursEst,
        'other_hours_est': otherHoursEst,
        'capture_notes': captureNotes.isEmpty ? null : captureNotes,
        'eod_phd_status': eodPhdStatus,
        'eod_startup_status': eodStartupStatus,
        'eod_filled': eodFilled ? 1 : 0,
        'hourly_blocks': hourlyBlocks.map((b) => b.toMap()).toList(),
        'todo_items': todoItems.map((t) => t.toMap()).toList(),
      };

  String _dayName() {
    const days = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday',
      'Friday', 'Saturday', 'Sunday'
    ];
    return days[DateTime.parse(entryDate).weekday - 1];
  }
}
