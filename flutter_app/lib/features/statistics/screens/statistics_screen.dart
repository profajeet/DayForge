import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/python_bridge/python_bridge.dart';

final _habitsStatsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  return bridge.invoke(command: 'get_stats', data: {'stat_type': 'habit_streaks'});
});

final _timeStatsProvider = FutureProvider<List<dynamic>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final now = DateTime.now();
  final from = DateTime(now.year, now.month, 1).toIso8601String().substring(0, 10);
  final result = await bridge.invoke(
    command: 'get_stats',
    data: {'stat_type': 'time_distribution', 'date_from': from},
  );
  return result['distribution'] as List? ?? [];
});

class StatisticsScreen extends ConsumerWidget {
  const StatisticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Statistics'),
          bottom: const TabBar(tabs: [
            Tab(icon: Icon(Icons.repeat_outlined), text: 'Habits'),
            Tab(icon: Icon(Icons.timer_outlined), text: 'Time'),
          ]),
        ),
        body: const TabBarView(
          children: [_HabitsStats(), _TimeStats()],
        ),
      ),
    );
  }
}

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
          return const Center(child: Text('No habit data yet.\nStart journaling to see streaks.'));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Habit Streaks',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ...data.entries.map((entry) {
              final key = entry.key;
              final val = entry.value as Map<String, dynamic>;
              final current = val['current'] as int? ?? 0;
              final longest = val['longest'] as int? ?? 0;
              return Card(
                child: ListTile(
                  title: Text(key.replaceAll('_', ' ').toUpperCase(),
                      style: const TextStyle(fontSize: 13)),
                  subtitle: Text('Longest: $longest days'),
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
              child: Text('No time data for this month yet.'));
        }
        final total = items.fold<int>(
            0, (sum, e) => sum + ((e['total_ms'] as int?) ?? 0));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('This Month by Category',
                style: Theme.of(context).textTheme.titleMedium),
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
                        Text('${hrs.toStringAsFixed(1)}h',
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
