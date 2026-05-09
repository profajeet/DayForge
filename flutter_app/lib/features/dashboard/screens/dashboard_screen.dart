import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../features/study/providers/study_provider.dart';
import '../../../features/time_tracker/providers/timer_provider.dart';
import '../../../services/notification/notification_service.dart';
import '../../../services/python_bridge/python_bridge.dart';

// Provider that loads today's todo items directly from the DB
final _todayTodosProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
  final result = await bridge.invoke(
      command: 'get_todos_for_date', data: {'date': today});
  final items = result['items'] as List? ?? [];
  return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final todayLabel = DateFormat('EEEE, MMMM d').format(DateTime.now());
    final timer = ref.watch(timerProvider);
    final dueAsync = ref.watch(dueTopicsProvider);
    final bridgeAsync = ref.watch(pythonBridgeProvider);
    final todosAsync = ref.watch(_todayTodosProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('DayForge'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _showSettings(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Date header
          Text(todayLabel,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          bridgeAsync.when(
            data: (_) => const _StatusChip(ok: true, label: 'Backend ready'),
            loading: () =>
                const _StatusChip(ok: null, label: 'Initializing…'),
            error: (e, _) =>
                _StatusChip(ok: false, label: 'Backend error: $e'),
          ),
          const SizedBox(height: 20),

          // Active timer card
          if (timer != null) ...[
            _ActiveTimerCard(timer: timer),
            const SizedBox(height: 12),
          ],

          // Study reviews due
          dueAsync.when(
            data: (items) => items.isNotEmpty
                ? _AlertCard(
                    icon: Icons.school_outlined,
                    title:
                        '${items.length} study review${items.length == 1 ? '' : 's'} due today',
                    color: Theme.of(context).colorScheme.tertiary,
                    onTap: () => context.go(Routes.study),
                  )
                : const SizedBox.shrink(),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 8),

          // Today's todos
          todosAsync.when(
            data: (todos) {
              final pending =
                  todos.where((t) => (t['is_done'] as int? ?? 0) == 0).toList();
              if (pending.isEmpty) return const SizedBox.shrink();
              return _TodayTodosCard(
                todos: pending,
                today: today,
                onTap: () => context.go('${Routes.journal}/$today'),
              );
            },
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 8),

          // Quick actions
          Text('Quick Actions',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          _ActionGrid(today: today),
          const SizedBox(height: 24),

          // Rules reminder card
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'RULES: Keep it short · Finish small things · No guilt · '
                'Deep work = phone off · Learning/Reading → add to TO DO',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showSettings(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      builder: (_) => _SettingsSheet(ref: ref),
    );
  }
}

// ── Today's Todos card ────────────────────────────────────────────────────────

class _TodayTodosCard extends StatelessWidget {
  final List<Map<String, dynamic>> todos;
  final String today;
  final VoidCallback onTap;

  const _TodayTodosCard({
    required this.todos,
    required this.today,
    required this.onTap,
  });

  static const _priorityColors = {
    'p1': Colors.red,
    'p2': Colors.orange,
    'p3': Colors.blue,
  };

  @override
  Widget build(BuildContext context) {
    // Show at most 5 items on the dashboard
    final displayed = todos.take(5).toList();
    final overflow = todos.length - displayed.length;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.checklist_outlined,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 6),
                Text(
                  'Today\'s Tasks (${todos.length} pending)',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                const Icon(Icons.chevron_right, size: 18),
              ]),
              const SizedBox(height: 8),
              ...displayed.map((t) {
                final priority = t['priority'] as String? ?? 'none';
                final color = _priorityColors[priority];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    if (color != null) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                            color: color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                    ] else
                      const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        t['text'] as String? ?? '',
                        style: Theme.of(context).textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ]),
                );
              }),
              if (overflow > 0)
                Text(
                  '+ $overflow more…',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.outline),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Shared widgets ────────────────────────────────────────────────────────────

class _StatusChip extends StatelessWidget {
  final bool? ok;
  final String label;
  const _StatusChip({required this.ok, required this.label});

  @override
  Widget build(BuildContext context) {
    final color = ok == null
        ? Colors.orange
        : ok!
            ? Colors.green
            : Colors.red;
    return Row(children: [
      Icon(
        ok == null
            ? Icons.hourglass_empty
            : ok!
                ? Icons.check_circle_outline
                : Icons.error_outline,
        size: 14,
        color: color,
      ),
      const SizedBox(width: 4),
      Text(label,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: color)),
    ]);
  }
}

class _ActiveTimerCard extends StatelessWidget {
  final ActiveTimer timer;
  const _ActiveTimerCard({required this.timer});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: ListTile(
        leading: const Icon(Icons.timer),
        title: Text(timer.taskName,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(timer.category ?? ''),
        trailing: Text(
          timer.elapsedFormatted,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontFeatures: [const FontFeature.tabularFigures()],
              ),
        ),
        onTap: () => GoRouter.of(context).go(Routes.timeTracker),
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;

  const _AlertCard({
    required this.icon,
    required this.title,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color.withValues(alpha: 0.12),
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(title),
        trailing: Icon(Icons.chevron_right, color: color),
        onTap: onTap,
      ),
    );
  }
}

class _ActionGrid extends StatelessWidget {
  final String today;
  const _ActionGrid({required this.today});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.6,
      children: [
        _GridCard(
          icon: Icons.wb_sunny_outlined,
          label: 'Morning Journal',
          onTap: () => context.go('${Routes.journal}/$today'),
        ),
        _GridCard(
          icon: Icons.nights_stay_outlined,
          label: 'Evening Review',
          onTap: () => context.go('${Routes.journal}/$today'),
        ),
        _GridCard(
          icon: Icons.timer_outlined,
          label: 'Time Tracker',
          onTap: () => context.go(Routes.timeTracker),
        ),
        _GridCard(
          icon: Icons.school_outlined,
          label: 'Study Reviews',
          onTap: () => context.go(Routes.study),
        ),
        _GridCard(
          icon: Icons.notifications_outlined,
          label: 'Reminders',
          onTap: () => context.go(Routes.reminders),
        ),
        _GridCard(
          icon: Icons.history_outlined,
          label: 'Journal History',
          onTap: () => context.go(Routes.journalHistory),
        ),
        _GridCard(
          icon: Icons.bar_chart_outlined,
          label: 'Statistics',
          onTap: () => context.go(Routes.statistics),
        ),
      ],
    );
  }
}

class _GridCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _GridCard(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 28,
                  color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 6),
              Text(label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsSheet extends StatelessWidget {
  final WidgetRef ref;
  const _SettingsSheet({required this.ref});

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(appThemeModeProvider);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Settings', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          SwitchListTile(
            title: const Text('Dark Mode'),
            value: themeMode == ThemeMode.dark,
            onChanged: (_) =>
                ref.read(appThemeModeProvider.notifier).toggle(),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.cloud_upload_outlined),
            title: const Text('Google Drive Sync'),
            subtitle: const Text('Back up your data to Drive'),
            onTap: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text(
                        'Sign in with Google from the sync screen (coming soon)')),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Notification Permissions'),
            onTap: () async {
              await NotificationService.requestPermissions();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Permissions requested')),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
