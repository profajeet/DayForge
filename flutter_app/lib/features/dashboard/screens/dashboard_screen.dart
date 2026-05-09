import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../features/journal/providers/journal_provider.dart';
import '../../../features/study/providers/study_provider.dart';
import '../../../features/time_tracker/providers/timer_provider.dart';
import '../../../services/app_lock/app_lock_provider.dart';
import '../../../services/notification/notification_service.dart';
import '../../../services/python_bridge/python_bridge.dart';

// Provider that loads today's todo items directly from the DB
final _todayTodosProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.watch(dataChangeProvider); // re-run whenever a todo is toggled/added/removed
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

class _SettingsSheet extends ConsumerStatefulWidget {
  const _SettingsSheet();

  @override
  ConsumerState<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends ConsumerState<_SettingsSheet> {
  Map<String, bool> _permStatus = {};
  bool _loadingPerms = true;
  bool _testSent = false;

  @override
  void initState() {
    super.initState();
    _loadPermissions();
  }

  Future<void> _loadPermissions() async {
    final status = await NotificationService.checkPermissionStatus();
    if (mounted) setState(() { _permStatus = status; _loadingPerms = false; });
  }

  Future<void> _requestAll() async {
    setState(() => _loadingPerms = true);
    await NotificationService.requestPermissions();
    await _loadPermissions();
  }

  Future<void> _sendTest() async {
    await NotificationService.sendTestNotification();
    if (mounted) setState(() => _testSent = true);
    await Future.delayed(const Duration(seconds: 3));
    if (mounted) setState(() => _testSent = false);
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(appThemeModeProvider);
    final lockEnabled = ref.watch(appLockEnabledProvider);

    final notifOk  = _permStatus['notifications'] ?? true;
    final alarmOk  = _permStatus['exactAlarm'] ?? true;
    final battOk   = _permStatus['batteryOptimization'] ?? true;
    final allOk    = notifOk && alarmOk && battOk;

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 24, right: 24, top: 24,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Settings', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),

          // ── Appearance ──────────────────────────────────────────────────
          SwitchListTile(
            title: const Text('Dark Mode'),
            value: themeMode == ThemeMode.dark,
            onChanged: (_) => ref.read(appThemeModeProvider.notifier).toggle(),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.lock_outline),
            title: const Text('App Lock'),
            subtitle: const Text('Require biometrics / PIN on launch'),
            value: lockEnabled,
            onChanged: (v) =>
                ref.read(appLockEnabledProvider.notifier).setEnabled(v),
          ),
          const Divider(),

          // ── Notifications ───────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(
                  allOk ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                  size: 20,
                  color: allOk
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 10),
                Text('Notifications',
                    style: Theme.of(context).textTheme.titleSmall),
              ],
            ),
          ),

          if (_loadingPerms)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            )
          else ...[
            _PermRow(
              label: 'Allow notifications',
              granted: notifOk,
            ),
            _PermRow(
              label: 'Exact alarm scheduling',
              granted: alarmOk,
            ),
            _PermRow(
              label: 'Battery optimisation exempt',
              subtitle: 'Required on Samsung / Xiaomi / Huawei',
              granted: battOk,
            ),
            const SizedBox(height: 10),
            if (!allOk)
              FilledButton.icon(
                icon: const Icon(Icons.verified_user_outlined, size: 18),
                label: const Text('Grant Missing Permissions'),
                onPressed: _requestAll,
              ),
            if (!allOk) const SizedBox(height: 6),
            OutlinedButton.icon(
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: const Text('Open Notification Settings'),
              onPressed: NotificationService.openNotificationSettings,
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              icon: Icon(
                _testSent ? Icons.check_circle_outline : Icons.send_outlined,
                size: 18,
                color: _testSent ? Colors.green : null,
              ),
              label: Text(_testSent ? 'Test sent — check your bar!' : 'Send Test Notification'),
              onPressed: _testSent ? null : _sendTest,
            ),
          ],

          const Divider(),

          // ── Other ───────────────────────────────────────────────────────
          ListTile(
            leading: const Icon(Icons.cloud_upload_outlined),
            title: const Text('Google Drive Sync'),
            subtitle: const Text('Back up your data to Drive'),
            onTap: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('Coming soon')),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PermRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final bool granted;
  const _PermRow({required this.label, required this.granted, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            granted ? Icons.check_circle_outline : Icons.cancel_outlined,
            size: 16,
            color: granted ? Colors.green : Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodySmall),
                if (subtitle != null)
                  Text(subtitle!,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
