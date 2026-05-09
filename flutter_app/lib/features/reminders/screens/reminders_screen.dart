import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/notification/notification_service.dart';
import '../../../services/python_bridge/python_bridge.dart';
import '../providers/reminders_provider.dart';

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remindersAsync = ref.watch(remindersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      floatingActionButton: FloatingActionButton(
        child: const Icon(Icons.add),
        onPressed: () => _showEditSheet(context, ref, null),
      ),
      body: remindersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (reminders) {
          if (reminders.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_none_outlined, size: 64),
                  SizedBox(height: 12),
                  Text('No reminders yet.\nTap + to add one.'),
                ],
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 80),
            itemCount: reminders.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final r = reminders[i];
              return _ReminderTile(
                key: ValueKey(r['id']),
                reminder: r,
                onEdit: () => _showEditSheet(context, ref, r),
              );
            },
          );
        },
      ),
    );
  }

  void _showEditSheet(BuildContext context, WidgetRef ref,
      Map<String, dynamic>? existing) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ReminderEditSheet(
        existing: existing,
        onSaved: () => ref.invalidate(remindersProvider),
      ),
    );
  }
}

// ── Reminder tile with optimistic toggle ──────────────────────────────────

class _ReminderTile extends ConsumerStatefulWidget {
  final Map<String, dynamic> reminder;
  final VoidCallback onEdit;

  const _ReminderTile({super.key, required this.reminder, required this.onEdit});

  @override
  ConsumerState<_ReminderTile> createState() => _ReminderTileState();
}

class _ReminderTileState extends ConsumerState<_ReminderTile> {
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    _enabled = (widget.reminder['is_enabled'] as int? ?? 1) == 1;
  }

  @override
  void didUpdateWidget(_ReminderTile old) {
    super.didUpdateWidget(old);
    if (old.reminder['is_enabled'] != widget.reminder['is_enabled']) {
      _enabled = (widget.reminder['is_enabled'] as int? ?? 1) == 1;
    }
  }

  Future<void> _toggle(bool v) async {
    setState(() => _enabled = v);
    final r = widget.reminder;
    final id = r['id'] as int;
    Map<String, dynamic>? scheduleResult;
    try {
      if (v) {
        scheduleResult = await NotificationService.scheduleRepeatingReminder(
          id: id,
          title: r['title'] as String? ?? '',
          message: r['message'] as String?,
          intervalHours: (r['interval_hours'] as num? ?? 2).toDouble(),
          startTime: r['start_time'] as String?,
          endTime: r['end_time'] as String?,
        );
      } else {
        await NotificationService.cancelReminder(id);
      }
    } catch (_) {}
    try {
      final updated = Map<String, dynamic>.from(r)..['is_enabled'] = v ? 1 : 0;
      final bridge = await ref.read(pythonBridgeProvider.future);
      await bridge.invoke(command: 'save_reminder', data: updated);
    } catch (_) {
      if (mounted) setState(() => _enabled = !v);
      return;
    }
    if (v && mounted && scheduleResult != null) {
      _showScheduleResult(scheduleResult);
    }
  }

  void _showScheduleResult(Map<String, dynamic> result) {
    final mode = result['mode'] as String? ?? 'failed';
    final scheduled = result['scheduled'] as int? ?? 0;
    final firstAt = result['firstAt'] as DateTime?;
    final error = result['error'] as String?;

    String msg;
    Color? bg;
    if (mode == 'failed' || scheduled == 0) {
      msg = 'Reminder enabled, but no notifications could be scheduled.'
          '${error != null ? '\n$error' : ''}'
          '\nGrant "Alarms & reminders" in app settings.';
      bg = Colors.red.shade700;
    } else if (mode == 'inexact') {
      msg = 'Scheduled $scheduled (inexact mode — may be delayed by Doze). '
          'Enable "Alarms & reminders" in app settings for exact firing.';
      bg = Colors.orange.shade800;
    } else {
      final whenStr = firstAt != null
          ? '${firstAt.hour.toString().padLeft(2, '0')}:${firstAt.minute.toString().padLeft(2, '0')}'
          : 'soon';
      msg = 'Scheduled. First notification at $whenStr.';
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: bg,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  Future<void> _testNow() async {
    final result = await NotificationService.scheduleTestInSeconds(30);
    if (!mounted) return;
    final mode = result['mode'] as String? ?? 'failed';
    final error = result['error'] as String?;
    final msg = mode == 'failed'
        ? 'Test scheduling failed.${error != null ? "\n$error" : ""}'
        : mode == 'inexact'
            ? 'Test scheduled (inexact). May fire in 1–15 min.'
            : 'Test scheduled. Should fire in 30 seconds.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: mode == 'failed' ? Colors.red.shade700 : null,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reminder;
    final interval = r['interval_hours'] as num;
    final intervalStr =
        interval == interval.toInt() ? '${interval.toInt()}h' : '${interval}h';
    return ListTile(
      leading: const Icon(Icons.notifications_outlined),
      title: Text(r['title'] as String? ?? ''),
      subtitle: Text('Every $intervalStr'
          '${r['start_time'] != null ? '  ·  ${r['start_time']} – ${r['end_time']}' : ''}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Send a test notification 30s from now',
            icon: const Icon(Icons.science_outlined),
            onPressed: _testNow,
          ),
          Switch(value: _enabled, onChanged: _toggle),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: widget.onEdit,
          ),
        ],
      ),
    );
  }
}

// ── Edit / create sheet ───────────────────────────────────────────────────

class _ReminderEditSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? existing;
  final VoidCallback onSaved;

  const _ReminderEditSheet({required this.existing, required this.onSaved});

  @override
  ConsumerState<_ReminderEditSheet> createState() => _ReminderEditSheetState();
}

class _ReminderEditSheetState extends ConsumerState<_ReminderEditSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _msgCtrl;
  late final TextEditingController _intervalCtrl;
  String? _startTime;
  String? _endTime;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl =
        TextEditingController(text: e?['title'] as String? ?? '');
    _msgCtrl =
        TextEditingController(text: e?['message'] as String? ?? '');
    _intervalCtrl = TextEditingController(
        text: e?['interval_hours']?.toString() ?? '2');
    _startTime = e?['start_time'] as String?;
    _endTime = e?['end_time'] as String?;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _msgCtrl.dispose();
    _intervalCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24, right: 24, top: 24,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.existing == null ? 'New Reminder' : 'Edit Reminder',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(labelText: 'Title *'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _msgCtrl,
            decoration: const InputDecoration(labelText: 'Message (optional)'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _intervalCtrl,
            decoration: const InputDecoration(
              labelText: 'Repeat every (hours)',
              hintText: 'e.g. 2 for every 2 hours',
            ),
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: _TimePickerField(
                label: 'Active from',
                value: _startTime,
                onChanged: (v) => setState(() => _startTime = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _TimePickerField(
                label: 'Active until',
                value: _endTime,
                onChanged: (v) => setState(() => _endTime = v),
              ),
            ),
          ]),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (widget.existing != null)
              TextButton(
                style:
                    TextButton.styleFrom(foregroundColor: Colors.red),
                onPressed: _delete,
                child: const Text('Delete'),
              ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('Save'),
            ),
          ]),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    setState(() => _saving = true);
    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      final result = await bridge.invoke(command: 'save_reminder', data: {
        if (widget.existing?['id'] != null) 'id': widget.existing!['id'],
        'title': title,
        'message': _msgCtrl.text.trim().isEmpty ? null : _msgCtrl.text.trim(),
        'interval_hours': double.tryParse(_intervalCtrl.text.trim()) ?? 2.0,
        'is_enabled': true,
        'start_time': _startTime,
        'end_time': _endTime,
      });
      final savedId = result['id'] as int;
      // Schedule OS notification — isolated so a permission/timezone failure
      // on real devices never prevents the DB save from completing.
      try {
        await NotificationService.scheduleRepeatingReminder(
          id: savedId,
          title: title,
          message: _msgCtrl.text.trim().isEmpty ? null : _msgCtrl.text.trim(),
          intervalHours: double.tryParse(_intervalCtrl.text.trim()) ?? 2.0,
          startTime: _startTime,
          endTime: _endTime,
        );
      } catch (_) {}
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final id = widget.existing?['id'] as int?;
    if (id == null) return;
    try {
      await NotificationService.cancelReminder(id);
    } catch (_) {}
    final bridge = await ref.read(pythonBridgeProvider.future);
    await bridge.invoke(command: 'delete_reminder', data: {'id': id});
    widget.onSaved();
    if (mounted) Navigator.pop(context);
  }
}

class _TimePickerField extends StatelessWidget {
  final String label;
  final String? value;
  final void Function(String?) onChanged;

  const _TimePickerField(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final parts = value?.split(':');
        final initial = parts?.length == 2
            ? TimeOfDay(
                hour: int.tryParse(parts![0]) ?? 9,
                minute: int.tryParse(parts[1]) ?? 0)
            : const TimeOfDay(hour: 9, minute: 0);
        final picked =
            await showTimePicker(context: context, initialTime: initial);
        if (picked != null) {
          onChanged(
              '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
        }
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Text(value ?? 'Any time'),
      ),
    );
  }
}
