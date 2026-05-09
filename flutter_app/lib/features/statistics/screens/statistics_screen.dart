import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/python_bridge/python_bridge.dart';

final _habitsStatsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  return bridge
      .invoke(command: 'get_stats', data: {'stat_type': 'habit_streaks'});
});

final _timeStatsProvider =
    FutureProvider.autoDispose<List<dynamic>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final now = DateTime.now();
  final from =
      DateTime(now.year, now.month, 1).toIso8601String().substring(0, 10);
  final result = await bridge.invoke(
    command: 'get_stats',
    data: {'stat_type': 'time_distribution', 'date_from': from},
  );
  return result['distribution'] as List? ?? [];
});

final _energyTrendProvider =
    FutureProvider.autoDispose<List<dynamic>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result = await bridge.invoke(
    command: 'get_stats',
    data: {'stat_type': 'energy_trend', 'days': 30},
  );
  return result['items'] as List? ?? [];
});

final _todoCompletionProvider =
    FutureProvider.autoDispose<List<dynamic>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result = await bridge.invoke(
    command: 'get_stats',
    data: {'stat_type': 'todo_completion', 'days': 30},
  );
  return result['items'] as List? ?? [];
});

class StatisticsScreen extends ConsumerWidget {
  const StatisticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Statistics'),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh),
              onPressed: () {
                ref.invalidate(_habitsStatsProvider);
                ref.invalidate(_timeStatsProvider);
                ref.invalidate(_energyTrendProvider);
                ref.invalidate(_todoCompletionProvider);
              },
            ),
          ],
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(icon: Icon(Icons.repeat_outlined), text: 'Habits'),
            Tab(icon: Icon(Icons.timer_outlined), text: 'Time'),
            Tab(icon: Icon(Icons.bolt_outlined), text: 'Energy'),
            Tab(icon: Icon(Icons.checklist_outlined), text: 'Tasks'),
          ]),
        ),
        body: const TabBarView(
          children: [_HabitsStats(), _TimeStats(), _EnergyStats(), _TodoStats()],
        ),
      ),
    );
  }
}

// ── Habits ────────────────────────────────────────────────────────────────

class _HabitsStats extends ConsumerWidget {
  const _HabitsStats();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(_habitsStatsProvider);
    return statsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (data) {
        if (data.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'No habits configured.\nDefine habits in the journal to see streaks.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final entries = data.entries.toList();
        final hasAnyData = entries.any((e) {
          final v = e.value as Map<String, dynamic>;
          return ((v['total'] as int?) ?? 0) > 0;
        });
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Habit Streaks',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (!hasAnyData)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No completions logged yet. Tick habits in the daily journal to start tracking streaks.',
                  ),
                ),
              ),
            ...entries.map((entry) {
              final key = entry.key;
              final val = entry.value as Map<String, dynamic>;
              final label = val['label'] as String? ??
                  key.replaceAll('_', ' ').toUpperCase();
              final current = val['current'] as int? ?? 0;
              final longest = val['longest'] as int? ?? 0;
              final total = val['total'] as int? ?? 0;
              final lastDone = val['last_done'] as String?;

              String? lastSeenText;
              if (current == 0 && lastDone != null) {
                try {
                  final last = DateTime.parse(lastDone);
                  final today = DateTime.now();
                  final daysAgo = DateTime(today.year, today.month, today.day)
                      .difference(DateTime(last.year, last.month, last.day))
                      .inDays;
                  lastSeenText = daysAgo == 0
                      ? 'Last done: today'
                      : daysAgo == 1
                          ? 'Last done: yesterday'
                          : 'Last done: $daysAgo days ago';
                } catch (_) {}
              }

              return Card(
                child: ListTile(
                  title: Text(label,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Longest: $longest days  ·  Total: $total'),
                      if (lastSeenText != null)
                        Text(lastSeenText,
                            style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            )),
                    ],
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('$current',
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary,
                                  fontWeight: FontWeight.bold)),
                      const Text('day streak',
                          style: TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

// ── Time ──────────────────────────────────────────────────────────────────

class _TimeStats extends ConsumerWidget {
  const _TimeStats();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(_timeStatsProvider);
    return statsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (items) {
        if (items.isEmpty) {
          return const Center(
              child: Text('No time entries logged this month yet.'));
        }
        final total = items.fold<int>(
            0, (sum, e) => sum + ((e['total_ms'] as int?) ?? 0));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('This Month by Category',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Total: ${(total / 3600000).toStringAsFixed(1)} hours',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            ...items.map((e) {
              final cat = e['category'] as String? ?? 'Uncategorized';
              final ms = e['total_ms'] as int? ?? 0;
              final pct = total > 0 ? ms / total : 0.0;
              final hrs = ms / 3600000;
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(cat),
                        Text(
                            '${hrs.toStringAsFixed(1)}h  ·  ${(pct * 100).toStringAsFixed(0)}%',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                          value: pct, minHeight: 8),
                    ),
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

// ── Energy trend ──────────────────────────────────────────────────────────

class _EnergyStats extends ConsumerWidget {
  const _EnergyStats();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(_energyTrendProvider);
    return statsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (items) {
        if (items.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'No energy data yet.\nLog your daily energy level in the journal to see trends.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final spots = <FlSpot>[];
        for (int i = 0; i < items.length; i++) {
          final e = items[i] as Map<String, dynamic>;
          final lvl = (e['energy_level'] as num?)?.toDouble();
          if (lvl != null) spots.add(FlSpot(i.toDouble(), lvl));
        }
        if (spots.isEmpty) {
          return const Center(child: Text('No energy data logged.'));
        }
        final avg = spots.fold<double>(0, (s, p) => s + p.y) / spots.length;
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Energy — Last 30 days',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                  'Average: ${avg.toStringAsFixed(1)}  ·  ${spots.length} entries',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 16),
              SizedBox(
                height: 240,
                child: LineChart(
                  LineChartData(
                    minY: 0,
                    maxY: 10,
                    gridData: const FlGridData(show: true),
                    titlesData: FlTitlesData(
                      leftTitles: const AxisTitles(
                        sideTitles: SideTitles(
                            showTitles: true, interval: 2, reservedSize: 28),
                      ),
                      rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          interval: (items.length / 5).clamp(1, 100).toDouble(),
                          getTitlesWidget: (v, _) {
                            final idx = v.toInt();
                            if (idx < 0 || idx >= items.length) {
                              return const SizedBox.shrink();
                            }
                            final d = (items[idx]
                                as Map<String, dynamic>)['entry_date'] as String?;
                            if (d == null) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(d.substring(5),
                                  style: const TextStyle(fontSize: 10)),
                            );
                          },
                        ),
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots: spots,
                        isCurved: true,
                        barWidth: 2.5,
                        color: Theme.of(context).colorScheme.primary,
                        belowBarData: BarAreaData(
                          show: true,
                          color: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.15),
                        ),
                        dotData: const FlDotData(show: true),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Tasks completion ──────────────────────────────────────────────────────

class _TodoStats extends ConsumerWidget {
  const _TodoStats();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(_todoCompletionProvider);
    return statsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (items) {
        if (items.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'No tasks logged in the last 30 days.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final totalTasks = items.fold<int>(
            0, (s, e) => s + ((e['total'] as int?) ?? 0));
        final doneTasks = items.fold<int>(
            0, (s, e) => s + ((e['done'] as int?) ?? 0));
        final pct = totalTasks > 0 ? doneTasks / totalTasks : 0.0;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Tasks — Last 30 days',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Completion rate'),
                        Text('${(pct * 100).toStringAsFixed(0)}%',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 18)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child:
                          LinearProgressIndicator(value: pct, minHeight: 10),
                    ),
                    const SizedBox(height: 8),
                    Text('$doneTasks of $totalTasks tasks completed',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Daily breakdown',
                style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            ...items.reversed.map((e) {
              final m = e as Map<String, dynamic>;
              final date = m['journal_date'] as String? ?? '';
              final t = m['total'] as int? ?? 0;
              final d = m['done'] as int? ?? 0;
              final p = t > 0 ? d / t : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(date,
                            style: const TextStyle(fontSize: 13)),
                        Text('$d / $t',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(value: p, minHeight: 6),
                    ),
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }
}
