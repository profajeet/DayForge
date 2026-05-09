import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../services/python_bridge/python_bridge.dart';
import '../providers/timer_provider.dart';
import '../providers/time_entries_provider.dart';

class TimeTrackerScreen extends ConsumerStatefulWidget {
  const TimeTrackerScreen({super.key});

  @override
  ConsumerState<TimeTrackerScreen> createState() => _TimeTrackerScreenState();
}

class _TimeTrackerScreenState extends ConsumerState<TimeTrackerScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Time Tracker'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(icon: Icon(Icons.timer_outlined), text: 'Timer'),
            Tab(icon: Icon(Icons.list_outlined), text: 'Entries'),
            Tab(icon: Icon(Icons.bar_chart_outlined), text: 'Reports'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          _TimerTab(),
          _EntriesTab(),
          _ReportsTab(),
        ],
      ),
    );
  }
}

// ── Timer Tab ──────────────────────────────────────────────────────────────

class _TimerTab extends ConsumerStatefulWidget {
  const _TimerTab();

  @override
  ConsumerState<_TimerTab> createState() => _TimerTabState();
}

class _TimerTabState extends ConsumerState<_TimerTab> {
  final _taskController = TextEditingController();
  String _category = 'PhD';
  bool _loading = false;

  static const _categories = ['PhD', 'Startup', 'Personal', 'Learning', 'Other'];

  @override
  void dispose() {
    _taskController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final timer = ref.watch(timerProvider);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Live display
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  timer?.elapsedFormatted ?? '00:00:00',
                  style: Theme.of(context).textTheme.displayLarge?.copyWith(
                        fontFeatures: [const FontFeature.tabularFigures()],
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                ),
              ),
              if (timer != null) ...[
                const SizedBox(height: 8),
                Text(
                  timer.taskName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onPrimaryContainer),
                ),
                if (timer.category != null)
                  Text(timer.category!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onPrimaryContainer)),
              ],
            ]),
          ),
          const SizedBox(height: 32),

          if (timer == null) ...[
            TextField(
              controller: _taskController,
              decoration: const InputDecoration(
                labelText: 'Task name',
                prefixIcon: Icon(Icons.edit_outlined),
              ),
            ),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Category'),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _category,
                  isDense: true,
                  items: _categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _category = v ?? 'PhD'),
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start Timer'),
              style: FilledButton.styleFrom(
                  minimumSize: const Size(200, 48)),
              onPressed: _loading ? null : _startTimer,
            ),
          ] else
            OutlinedButton.icon(
              icon: const Icon(Icons.stop),
              label: const Text('Stop Timer'),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size(200, 48),
                  side: BorderSide(
                      color: Theme.of(context).colorScheme.error)),
              onPressed: _loading ? null : _stopTimer,
            ),
        ],
      ),
    );
  }

  Future<void> _startTimer() async {
    final task = _taskController.text.trim();
    if (task.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a task name first')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      final now = DateTime.now();
      final result = await bridge.invoke(
        command: 'start_time_entry',
        data: {
          'task_name': task,
          'category': _category,
          'start_time': now.millisecondsSinceEpoch,
        },
      );
      await ref.read(timerProvider.notifier).start(
            entryId: result['id'] as int,
            startTime: now,
            taskName: task,
            category: _category,
          );
      _taskController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _stopTimer() async {
    final timer = ref.read(timerProvider);
    if (timer == null) return;
    setState(() => _loading = true);
    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      final now = DateTime.now().millisecondsSinceEpoch;
      await bridge.invoke(command: 'stop_time_entry', data: {
        'id': timer.entryId,
        'end_time': now,
      });
      await ref.read(timerProvider.notifier).stop();
      ref.invalidate(recentEntriesProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

// ── Entries Tab ────────────────────────────────────────────────────────────

class _EntriesTab extends ConsumerWidget {
  const _EntriesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entriesAsync = ref.watch(recentEntriesProvider);

    return entriesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (entries) {
        if (entries.isEmpty) {
          return const Center(child: Text('No time entries yet.'));
        }
        return ListView.builder(
          itemCount: entries.length,
          itemBuilder: (context, i) {
            final e = entries[i];
            final start = e['start_time'] as int?;
            final end = e['end_time'] as int?;
            final dur = e['duration_ms'] as int? ?? 0;
            final startDt = start != null
                ? DateTime.fromMillisecondsSinceEpoch(start)
                : null;
            final durStr = _formatDuration(dur);
            return ListTile(
              leading: CircleAvatar(
                child: Text(
                  (e['category'] as String? ?? '?').substring(0, 1),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              title: Text(e['task_name'] as String? ?? ''),
              subtitle: Text(
                startDt != null
                    ? DateFormat('MMM d, HH:mm').format(startDt)
                    : '',
              ),
              trailing: Text(
                end == null ? 'Running…' : durStr,
                style: TextStyle(
                  color: end == null
                      ? Theme.of(context).colorScheme.primary
                      : null,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _formatDuration(int ms) {
    final d = Duration(milliseconds: ms);
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '${h}h ${m}m' : '${m}m ${s}s';
  }
}

// ── Reports Tab ────────────────────────────────────────────────────────────

class _ReportsTab extends ConsumerWidget {
  const _ReportsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(recentEntriesProvider);

    return statsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (entries) {
        // Aggregate by category
        final totals = <String, int>{};
        for (final e in entries) {
          if (e['end_time'] == null) continue;
          final cat = e['category'] as String? ?? 'Uncategorized';
          totals[cat] = (totals[cat] ?? 0) + (e['duration_ms'] as int? ?? 0);
        }
        final grandTotal = totals.values.fold(0, (a, b) => a + b);

        if (totals.isEmpty) {
          return const Center(child: Text('No completed entries to report.'));
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Time by Category',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ...totals.entries.map((entry) {
              final pct = grandTotal > 0
                  ? entry.value / grandTotal
                  : 0.0;
              final hrs = entry.value / 3600000;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(entry.key),
                        Text(
                          '${hrs.toStringAsFixed(1)}h  '
                          '(${(pct * 100).toStringAsFixed(0)}%)',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct,
                        minHeight: 8,
                      ),
                    ),
                  ],
                ),
              );
            }),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total', style: TextStyle(fontWeight: FontWeight.bold)),
                Text(
                  '${(grandTotal / 3600000).toStringAsFixed(1)}h',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
