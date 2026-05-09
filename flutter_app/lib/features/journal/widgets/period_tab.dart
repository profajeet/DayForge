import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/notification/notification_service.dart';
import '../../../services/python_bridge/python_bridge.dart';
import '../models/journal_models.dart';
import '../providers/journal_provider.dart';

class PeriodTab extends ConsumerStatefulWidget {
  final String date;
  const PeriodTab({super.key, required this.date});

  @override
  ConsumerState<PeriodTab> createState() => _PeriodTabState();
}

class _PeriodTabState extends ConsumerState<PeriodTab> {
  // Local edits keyed by period name
  final Map<String, TextEditingController> _controllers = {};

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(String periodName, String initialText) {
    return _controllers.putIfAbsent(
      periodName,
      () => TextEditingController(text: initialText),
    );
  }

  Future<void> _saveCheckin(
      String periodName, String whatDone, WidgetRef ref) async {
    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      await bridge.invoke(command: 'save_period_checkin', data: {
        'journal_date': widget.date,
        'period_name': periodName,
        'what_done': whatDone,
      });
      ref.invalidate(periodCheckinsProvider(widget.date));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final periodsAsync = ref.watch(periodDefinitionsProvider);
    final checkinsAsync = ref.watch(periodCheckinsProvider(widget.date));

    return periodsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (periods) {
        if (periods.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.schedule_outlined, size: 48),
                const SizedBox(height: 12),
                const Text('No periods configured.'),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add Period'),
                  onPressed: () => _showManageSheet(context, ref, null),
                ),
              ],
            ),
          );
        }

        final checkins = checkinsAsync.valueOrNull ?? {};

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Period check-in cards
            ...periods.map((period) {
              final savedText = checkins[period.name] ?? '';
              final ctrl = _controllerFor(period.name, savedText);
              // Sync controller if external reload changed text
              if (ctrl.text != savedText && ctrl.text.isEmpty) {
                ctrl.text = savedText;
                ctrl.selection =
                    TextSelection.collapsed(offset: savedText.length);
              }
              return _PeriodCard(
                period: period,
                controller: ctrl,
                onSave: () => _saveCheckin(period.name, ctrl.text, ref),
                onEdit: () => _showManageSheet(context, ref, period),
              );
            }),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.tune_outlined),
              label: const Text('Manage Periods'),
              onPressed: () => _showManageSheet(context, ref, null),
            ),
          ],
        );
      },
    );
  }

  void _showManageSheet(
      BuildContext context, WidgetRef ref, PeriodDefinition? existing) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PeriodEditSheet(
        existing: existing,
        onSaved: () {
          ref.invalidate(periodDefinitionsProvider);
          _rescheduleNotifications(ref);
        },
        onDeleted: existing != null
            ? () {
                ref.invalidate(periodDefinitionsProvider);
                NotificationService.cancelPeriodReminder(existing.id);
              }
            : null,
      ),
    );
  }

  Future<void> _rescheduleNotifications(WidgetRef ref) async {
    final periodsAsync = ref.read(periodDefinitionsProvider);
    periodsAsync.whenData((periods) async {
      for (final p in periods) {
        final endParts = p.endTime.split(':');
        final hour = int.tryParse(endParts[0]) ?? 0;
        final minute = int.tryParse(endParts.length > 1 ? endParts[1] : '0') ?? 0;
        await NotificationService.schedulePeriodReminder(
          id: p.id,
          periodName: p.name,
          hour: hour,
          minute: minute,
        );
      }
    });
  }
}

// ── Period card ───────────────────────────────────────────────────────────────

class _PeriodCard extends StatelessWidget {
  final PeriodDefinition period;
  final TextEditingController controller;
  final VoidCallback onSave;
  final VoidCallback onEdit;

  const _PeriodCard({
    required this.period,
    required this.controller,
    required this.onSave,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(period.name,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            )),
                    Text(
                      '${period.startTime} – ${period.endTime}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.outline,
                          ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: onEdit,
                visualDensity: VisualDensity.compact,
              ),
            ]),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                hintText: 'What did you accomplish during ${period.name}?',
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              maxLines: 3,
              onEditingComplete: onSave,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.save_outlined, size: 16),
                label: const Text('Save'),
                onPressed: onSave,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Period edit sheet ─────────────────────────────────────────────────────────

class _PeriodEditSheet extends ConsumerStatefulWidget {
  final PeriodDefinition? existing;
  final VoidCallback onSaved;
  final VoidCallback? onDeleted;

  const _PeriodEditSheet({
    required this.existing,
    required this.onSaved,
    this.onDeleted,
  });

  @override
  ConsumerState<_PeriodEditSheet> createState() => _PeriodEditSheetState();
}

class _PeriodEditSheetState extends ConsumerState<_PeriodEditSheet> {
  late final TextEditingController _nameCtrl;
  String _startTime = '09:00';
  String _endTime = '17:00';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _startTime = e?.startTime ?? '09:00';
    _endTime = e?.endTime ?? '17:00';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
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
          Text(
            widget.existing == null ? 'Add Period' : 'Edit Period',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Period name *',
              hintText: 'e.g. Morning, Deep Work, Evening',
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: _TimePickerField(
                label: 'Start time',
                value: _startTime,
                onChanged: (v) => setState(() => _startTime = v ?? '09:00'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _TimePickerField(
                label: 'End time (notification)',
                value: _endTime,
                onChanged: (v) => setState(() => _endTime = v ?? '17:00'),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            'A check-in notification fires at the end time each day.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.outline,
                ),
          ),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (widget.existing != null && widget.onDeleted != null)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.red),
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
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      await bridge.invoke(command: 'save_period_definition', data: {
        if (widget.existing != null) 'id': widget.existing!.id,
        'name': _nameCtrl.text.trim(),
        'start_time': _startTime,
        'end_time': _endTime,
        'is_active': 1,
      });
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final id = widget.existing?.id;
    if (id == null) return;
    final bridge = await ref.read(pythonBridgeProvider.future);
    await bridge.invoke(command: 'delete_period_definition', data: {'id': id});
    widget.onDeleted?.call();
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
        child: Text(value ?? '--:--'),
      ),
    );
  }
}
