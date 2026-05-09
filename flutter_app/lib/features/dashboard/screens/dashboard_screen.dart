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
import '../../../services/sync_service.dart';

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
    final todosAsync = ref.watch(_todayTodosProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.notifications_outlined),
          tooltip: 'Status & Notifications',
          onPressed: () => _showNotifications(context),
        ),
        title: const Text('DayForge'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _showSettings(context),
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
        ],
      ),
    );
  }

  void _showNotifications(BuildContext context) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      builder: (_) => const _NotificationPanel(),
    );
  }

  void _showSettings(BuildContext context) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      builder: (_) => const _SettingsSheet(),
    );
  }
}

// ── Notification / Status Panel ───────────────────────────────────────────────

class _NotificationPanel extends ConsumerWidget {
  const _NotificationPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bridgeAsync = ref.watch(pythonBridgeProvider);
    final timer = ref.watch(timerProvider);
    final dueAsync = ref.watch(dueTopicsProvider);
    final todosAsync = ref.watch(_todayTodosProvider);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Status', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),

          // Backend status
          _StatusRow(
            icon: bridgeAsync.when(
              data: (_) => Icons.check_circle_outline,
              loading: () => Icons.hourglass_empty,
              error: (_, __) => Icons.error_outline,
            ),
            iconColor: bridgeAsync.when(
              data: (_) => Colors.green,
              loading: () => Colors.orange,
              error: (_, __) => Colors.red,
            ),
            label: bridgeAsync.when(
              data: (_) => 'Backend ready',
              loading: () => 'Backend initializing…',
              error: (e, _) => 'Backend error: $e',
            ),
          ),
          const SizedBox(height: 12),

          // Active timer
          _StatusRow(
            icon: timer != null ? Icons.timer : Icons.timer_off_outlined,
            iconColor: timer != null
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline,
            label: timer != null
                ? 'Timer running: ${timer.taskName} (${timer.elapsedFormatted})'
                : 'No active timer',
          ),
          const SizedBox(height: 12),

          // Study reviews
          dueAsync.when(
            data: (items) => _StatusRow(
              icon: items.isNotEmpty
                  ? Icons.school_outlined
                  : Icons.check_circle_outline,
              iconColor: items.isNotEmpty
                  ? Theme.of(context).colorScheme.tertiary
                  : Colors.green,
              label: items.isNotEmpty
                  ? '${items.length} study review${items.length == 1 ? '' : 's'} due today'
                  : 'No study reviews due',
            ),
            loading: () => const _StatusRow(
              icon: Icons.hourglass_empty,
              iconColor: Colors.orange,
              label: 'Loading study reviews…',
            ),
            error: (_, __) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 12),

          // Pending todos
          todosAsync.when(
            data: (todos) {
              final pending =
                  todos.where((t) => (t['is_done'] as int? ?? 0) == 0).length;
              return _StatusRow(
                icon: pending > 0
                    ? Icons.checklist_outlined
                    : Icons.check_circle_outline,
                iconColor: pending > 0
                    ? Theme.of(context).colorScheme.primary
                    : Colors.green,
                label: pending > 0
                    ? '$pending pending task${pending == 1 ? '' : 's'} today'
                    : 'All tasks done for today',
              );
            },
            loading: () => const _StatusRow(
              icon: Icons.hourglass_empty,
              iconColor: Colors.orange,
              label: 'Loading tasks…',
            ),
            error: (_, __) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;

  const _StatusRow({
    required this.icon,
    required this.iconColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Icon(icon, size: 20, color: iconColor),
      const SizedBox(width: 10),
      Expanded(
        child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
      ),
    ]);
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
          icon: Icons.calendar_today_outlined,
          label: 'Daily Journal',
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

class _SettingsSheet extends ConsumerWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          const _SyncSection(),
          const Divider(),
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

// ── Sync Section ──────────────────────────────────────────────────────────────

class _SyncSection extends ConsumerStatefulWidget {
  const _SyncSection();

  @override
  ConsumerState<_SyncSection> createState() => _SyncSectionState();
}

class _SyncSectionState extends ConsumerState<_SyncSection> {
  bool _loading = false;

  SyncService get _sync => ref.read(syncServiceProvider);

  @override
  void initState() {
    super.initState();
    _sync.tryRestoreSession();
    setState(() {}); // refresh sign-in state after session check
  }

  Future<void> _signIn() async {
    setState(() => _loading = true);
    try {
      final ok = await _sync.signIn();
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign-in cancelled')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _backup() async {
    setState(() => _loading = true);
    try {
      final time = await _sync.pushToCloud();
      ref.invalidate(lastSyncTimeProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Backed up at ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _restore() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Restore from Cloud?'),
        content: const Text(
            'This replaces your current local data with the cloud backup. '
            'A local .bak file will be kept. Continue?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Restore')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _loading = true);
    try {
      await _sync.pullFromCloud();
      // Reopen bridge with the restored DB
      ref.invalidate(pythonBridgeProvider);
      ref.invalidate(lastSyncTimeProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Data restored — reloading…')),
        );
        Navigator.pop(context); // close settings sheet
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Restore failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSignedIn = _sync.isSignedIn;
    final lastSyncAsync = ref.watch(lastSyncTimeProvider);

    if (!isSignedIn) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.cloud_outlined, size: 20),
            const SizedBox(width: 10),
            Text('Cloud Sync',
                style: Theme.of(context).textTheme.titleSmall),
          ]),
          const SizedBox(height: 4),
          Text('Sign in to sync your data across devices.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.outline)),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: _loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.login),
            label: const Text('Sign in with Google'),
            onPressed: _loading ? null : _signIn,
          ),
        ],
      );
    }

    final email = _sync.currentUser?.email ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Icon(Icons.cloud_done_outlined, size: 20,
              color: Colors.green),
          const SizedBox(width: 10),
          Expanded(
            child: Text(email,
                style: Theme.of(context).textTheme.bodyMedium,
                overflow: TextOverflow.ellipsis),
          ),
        ]),
        const SizedBox(height: 4),
        lastSyncAsync.when(
          data: (t) => Text(
            t == null
                ? 'Never synced'
                : 'Last synced: ${_timeAgo(t)}',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.outline),
          ),
          loading: () => const SizedBox.shrink(),
          error: (_, __) => const SizedBox.shrink(),
        ),
        const SizedBox(height: 10),
        Row(children: [
          FilledButton.tonal(
            onPressed: _loading ? null : _backup,
            child: _loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Back Up Now'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: _loading ? null : _restore,
            child: const Text('Restore'),
          ),
        ]),
        const SizedBox(height: 4),
        TextButton(
          onPressed: () async {
            await _sync.signOut();
            if (mounted) setState(() {});
          },
          style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact),
          child: Text('Sign out',
              style: TextStyle(
                  color: Theme.of(context).colorScheme.outline,
                  fontSize: 12)),
        ),
      ],
    );
  }

  String _timeAgo(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
