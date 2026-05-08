import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../providers/journal_provider.dart';

class ScheduleTab extends ConsumerWidget {
  final String date;
  const ScheduleTab({super.key, required this.date});

  static const _hourLabels = [
    '5 AM', '6 AM', '7 AM', '8 AM', '9 AM',
    '10 AM', '11 AM', '12 PM', '1 PM', '2 PM',
    '3 PM', '4 PM', '5 PM', '6 PM', '7 PM',
    '8 PM', '9 PM', '10 PM', '11 PM',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(journalDraftProvider(date));
    final notifier = ref.read(journalDraftProvider(date).notifier);

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: draft.hourlyBlocks.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final block = draft.hourlyBlocks[i];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 52,
                child: Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    _hourLabels[i],
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _BlockField(
                  label: 'Plan',
                  value: block.planText,
                  onChanged: (v) =>
                      notifier.updateBlock(block.hour, plan: v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _BlockField(
                  label: 'Actual',
                  value: block.actualText,
                  onChanged: (v) =>
                      notifier.updateBlock(block.hour, actual: v),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BlockField extends StatelessWidget {
  final String label;
  final String value;
  final void Function(String) onChanged;

  const _BlockField(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return TextField(
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      controller: TextEditingController(text: value)
        ..selection =
            TextSelection.collapsed(offset: value.length),
      onChanged: onChanged,
      minLines: 1,
      maxLines: 3,
    );
  }
}
