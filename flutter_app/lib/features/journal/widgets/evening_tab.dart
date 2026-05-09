import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../providers/journal_provider.dart';

class EveningTab extends ConsumerWidget {
  final String date;
  const EveningTab({super.key, required this.date});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(journalDraftProvider(date));
    final notifier = ref.read(journalDraftProvider(date).notifier);
    final now = TimeOfDay.now();
    final isEvening = now.hour >= 17;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Capture / notes
        Text('Capture / Notes / Reflection',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
            '• Write freely — what happened, thoughts, progress, problems.\n'
            '• Idea / Thought → Next action (verb):',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.outline)),
        const SizedBox(height: 8),
        TextField(
          decoration: const InputDecoration(
            hintText: 'Start writing…',
            border: OutlineInputBorder(),
          ),
          maxLines: 8,
          controller: TextEditingController(text: draft.captureNotes)
            ..selection =
                TextSelection.collapsed(offset: draft.captureNotes.length),
          onChanged: notifier.setCaptureNotes,
        ),
        const SizedBox(height: 24),

        // Next Day Planning
        Text('Next Day Planning',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
            'Plan your most important tasks and intentions for tomorrow.',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.outline)),
        const SizedBox(height: 8),
        TextField(
          decoration: const InputDecoration(
            hintText: 'What are the top priorities for tomorrow?',
            border: OutlineInputBorder(),
          ),
          maxLines: 4,
          controller: TextEditingController(text: draft.tomorrowPlan)
            ..selection =
                TextSelection.collapsed(offset: draft.tomorrowPlan.length),
          onChanged: notifier.setTomorrowPlan,
        ),
        const SizedBox(height: 24),

        // EOD review — gated after 5 PM
        Text('End-of-Day Review',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        if (!isEvening)
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              const Icon(Icons.lock_clock_outlined, size: 18),
              const SizedBox(width: 8),
              Text('Available after 5:00 PM',
                  style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        if (isEvening) ...[
          const SizedBox(height: 12),
          _ReviewRow(
            label: 'PhD Goals',
            value: draft.eodPhdStatus,
            onChanged: notifier.setEodPhd,
          ),
          const SizedBox(height: 12),
          _ReviewRow(
            label: 'Startup Goals',
            value: draft.eodStartupStatus,
            onChanged: notifier.setEodStartup,
          ),
          const SizedBox(height: 24),
          if (draft.eodPhdStatus != null || draft.eodStartupStatus != null)
            FilledButton.icon(
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Save Evening Review'),
              onPressed: () async {
                await notifier.saveEod();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Evening review saved!')),
                  );
                }
              },
            ),
        ],
        const SizedBox(height: 24),

        // Rules reminder
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'RULES: Keep it short · Finish small things · No guilt · '
            'Deep work = phone off · Learning/Reading add in TO DO',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _ReviewRow extends StatelessWidget {
  final String label;
  final String? value;
  final void Function(String?) onChanged;

  const _ReviewRow(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'yes', label: Text('Yes')),
            ButtonSegment(value: 'partial', label: Text('Partial')),
            ButtonSegment(value: 'no', label: Text('No')),
          ],
          selected: value != null ? {value!} : {},
          emptySelectionAllowed: true,
          onSelectionChanged: (s) =>
              onChanged(s.isEmpty ? null : s.first),
        ),
      ],
    );
  }
}
