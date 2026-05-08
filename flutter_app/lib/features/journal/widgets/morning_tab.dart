import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../providers/journal_provider.dart';

class MorningTab extends ConsumerWidget {
  final String date;
  const MorningTab({super.key, required this.date});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habitsAsync = ref.watch(habitDefinitionsProvider);
    final notifier = ref.read(journalDraftProvider(date).notifier);
    final draft = ref.watch(journalDraftProvider(date));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Wake / Sleep times
        Row(children: [
          Expanded(
            child: _TimeField(
              label: 'Wake-up time',
              value: draft.wakeTime,
              onChanged: notifier.setWakeTime,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _TimeField(
              label: 'Sleep at',
              value: draft.sleepTime,
              onChanged: notifier.setSleepTime,
            ),
          ),
        ]),
        const SizedBox(height: 20),

        // Habits
        Text('Habits', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        habitsAsync.when(
          data: (habits) => Column(
            children: habits
                .map((h) => CheckboxListTile(
                      title: Text(h.label),
                      value: draft.habitCompletions[h.key] ?? false,
                      onChanged: (v) => notifier.toggleHabit(h.key, v ?? false),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ))
                .toList(),
          ),
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text('Error loading habits: $e'),
        ),
        const SizedBox(height: 20),

        // Energy
        Text('Energy Level: ${draft.energyLevel ?? 0}/10',
            style: Theme.of(context).textTheme.titleMedium),
        Slider(
          value: (draft.energyLevel ?? 0).toDouble(),
          min: 0,
          max: 10,
          divisions: 10,
          label: '${draft.energyLevel ?? 0}',
          onChanged: (v) => notifier.setEnergy(v.toInt()),
        ),
        const SizedBox(height: 12),

        // Mental state
        TextField(
          decoration: const InputDecoration(
            labelText: 'Mental state (~1 word)',
            hintText: 'Focused, Tired, Excited…',
          ),
          controller:
              TextEditingController(text: draft.mentalState)
                ..selection = TextSelection.collapsed(
                    offset: draft.mentalState.length),
          onChanged: notifier.setMentalState,
        ),
        const SizedBox(height: 20),

        // Planning fields
        Text('Planning', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        _PlanField(
            label: 'Today Wins',
            value: draft.wins,
            onChanged: notifier.setWins),
        const SizedBox(height: 10),
        _PlanField(
            label: 'One Improvement',
            value: draft.improvement,
            onChanged: notifier.setImprovement),
        const SizedBox(height: 10),
        _PlanField(
            label: "Tomorrow's Plan",
            value: draft.tomorrowPlan,
            onChanged: notifier.setTomorrowPlan),
        const SizedBox(height: 10),
        _PlanField(
            label: 'Blockers / Distractions',
            value: draft.blockers,
            onChanged: notifier.setBlockers),
        const SizedBox(height: 20),

        // Estimated hours
        Text('Estimated Hours',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: _HoursField(
                  label: 'PhD',
                  value: draft.phdHoursEst,
                  onChanged: notifier.setPhdHours)),
          const SizedBox(width: 8),
          Expanded(
              child: _HoursField(
                  label: 'Startup',
                  value: draft.startupHoursEst,
                  onChanged: notifier.setStartupHours)),
          const SizedBox(width: 8),
          Expanded(
              child: _HoursField(
                  label: 'Other',
                  value: draft.otherHoursEst,
                  onChanged: notifier.setOtherHours)),
        ]),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _TimeField extends StatelessWidget {
  final String label;
  final String? value;
  final void Function(String?) onChanged;

  const _TimeField(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final parts = value?.split(':');
        final initial = parts != null && parts.length == 2
            ? TimeOfDay(
                hour: int.tryParse(parts[0]) ?? 0,
                minute: int.tryParse(parts[1]) ?? 0)
            : null;
        final picked = await showTimePicker(
            context: context,
            initialTime: initial ?? TimeOfDay.now());
        if (picked != null) {
          onChanged(
              '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
        }
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.access_time),
        ),
        child: Text(value ?? '--:--'),
      ),
    );
  }
}

class _PlanField extends StatelessWidget {
  final String label;
  final String value;
  final void Function(String) onChanged;

  const _PlanField(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return TextField(
      decoration: InputDecoration(labelText: label),
      maxLines: 2,
      controller: TextEditingController(text: value)
        ..selection =
            TextSelection.collapsed(offset: value.length),
      onChanged: onChanged,
    );
  }
}

class _HoursField extends StatelessWidget {
  final String label;
  final double? value;
  final void Function(double?) onChanged;

  const _HoursField(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return TextField(
      decoration: InputDecoration(labelText: label, suffixText: 'hr'),
      keyboardType:
          const TextInputType.numberWithOptions(decimal: true),
      controller: TextEditingController(
          text: value != null ? value.toString() : '')
        ..selection = TextSelection.collapsed(
            offset: value != null ? value.toString().length : 0),
      onChanged: (v) => onChanged(double.tryParse(v)),
    );
  }
}
