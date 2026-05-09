import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/router/route_names.dart';
import '../../../services/python_bridge/python_bridge.dart';
import '../providers/journal_provider.dart';

class JournalHistoryScreen extends ConsumerWidget {
  const JournalHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final listAsync = ref.watch(
      journalListProvider((year: now.year, month: now.month)),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Journal History'),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_outlined),
            tooltip: 'Export to Excel',
            onPressed: () => _exportToExcel(context, ref),
          ),
        ],
      ),
      body: _HistoryList(listAsync: listAsync, ref: ref),
    );
  }

  Future<void> _exportToExcel(BuildContext context, WidgetRef ref) async {
    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      final result =
          await bridge.invoke(command: 'export_journals', data: {});
      final entries = (result['items'] as List? ?? [])
          .cast<Map<String, dynamic>>();

      final excel = Excel.createExcel();
      final sheet = excel['Journal Entries'];

      // Header row
      final headers = [
        'Date', 'Day', 'Wake Time', 'Sleep Time', 'Energy Level',
        'Mental State', 'Wins', 'Improvement', 'Tomorrow Plan', 'Blockers',
        'PhD Hours', 'Startup Hours', 'Other Hours', 'Capture Notes',
        'EOD PhD', 'EOD Startup', 'EOD Filled',
        'Todos (P1)', 'Todos (P2)', 'Todos (P3)', 'Todos (None)',
        'Habit: Exercise', 'Habit: Meditation', 'Habit: Reading',
        'Habit: Learning', 'Habit: IgniteRD', 'Habit: 8hr Sleep',
        'Habit: No Social Media',
        'Period: Morning', 'Period: Afternoon', 'Period: Evening',
      ];
      for (int i = 0; i < headers.length; i++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0))
          ..value = TextCellValue(headers[i])
          ..cellStyle = CellStyle(bold: true);
      }

      // Data rows
      for (int rowIdx = 0; rowIdx < entries.length; rowIdx++) {
        final e = entries[rowIdx];
        final todos = (e['todo_items'] as List? ?? [])
            .cast<Map<String, dynamic>>();
        final habits = (e['habit_completions'] as List? ?? [])
            .cast<Map<String, dynamic>>();
        final checkins = (e['period_checkins'] as List? ?? [])
            .cast<Map<String, dynamic>>();

        String todosByPriority(String priority) => todos
            .where((t) =>
                (t['priority'] as String? ?? 'none') == priority &&
                (t['is_done'] as int? ?? 0) == 0)
            .map((t) => t['text'] as String? ?? '')
            .join('; ');

        bool habitDone(String key) => habits
            .any((h) => h['habit_key'] == key && (h['is_done'] as int?) == 1);

        String checkinText(String name) => checkins
            .firstWhere((c) => c['period_name'] == name,
                orElse: () => {'what_done': ''})['what_done'] as String? ?? '';

        final row = rowIdx + 1;
        void cell(int col, CellValue val) => sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row))
            .value = val;

        cell(0, TextCellValue(e['entry_date'] as String? ?? ''));
        cell(1, TextCellValue(e['day_of_week'] as String? ?? ''));
        cell(2, TextCellValue(e['wake_time'] as String? ?? ''));
        cell(3, TextCellValue(e['sleep_time'] as String? ?? ''));
        cell(4, IntCellValue((e['energy_level'] as int?) ?? 0));
        cell(5, TextCellValue(e['mental_state'] as String? ?? ''));
        cell(6, TextCellValue(e['wins'] as String? ?? ''));
        cell(7, TextCellValue(e['improvement'] as String? ?? ''));
        cell(8, TextCellValue(e['tomorrow_plan'] as String? ?? ''));
        cell(9, TextCellValue(e['blockers'] as String? ?? ''));
        cell(10, DoubleCellValue((e['phd_hours_est'] as num?)?.toDouble() ?? 0));
        cell(11, DoubleCellValue((e['startup_hours_est'] as num?)?.toDouble() ?? 0));
        cell(12, DoubleCellValue((e['other_hours_est'] as num?)?.toDouble() ?? 0));
        cell(13, TextCellValue(e['capture_notes'] as String? ?? ''));
        cell(14, TextCellValue(e['eod_phd_status'] as String? ?? ''));
        cell(15, TextCellValue(e['eod_startup_status'] as String? ?? ''));
        cell(16, TextCellValue((e['eod_filled'] as int?) == 1 ? 'Yes' : 'No'));
        cell(17, TextCellValue(todosByPriority('p1')));
        cell(18, TextCellValue(todosByPriority('p2')));
        cell(19, TextCellValue(todosByPriority('p3')));
        cell(20, TextCellValue(todosByPriority('none')));
        cell(21, TextCellValue(habitDone('exercise') ? 'Yes' : 'No'));
        cell(22, TextCellValue(habitDone('meditation') ? 'Yes' : 'No'));
        cell(23, TextCellValue(habitDone('reading') ? 'Yes' : 'No'));
        cell(24, TextCellValue(habitDone('learning') ? 'Yes' : 'No'));
        cell(25, TextCellValue(habitDone('ignite_rd') ? 'Yes' : 'No'));
        cell(26, TextCellValue(habitDone('sleep_8hr') ? 'Yes' : 'No'));
        cell(27, TextCellValue(habitDone('no_social_media') ? 'Yes' : 'No'));
        cell(28, TextCellValue(checkinText('Morning')));
        cell(29, TextCellValue(checkinText('Afternoon')));
        cell(30, TextCellValue(checkinText('Evening')));
      }

      // Save file
      final dir = await getApplicationDocumentsDirectory();
      final fileName =
          'dayforge_journals_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx';
      final file = File('${dir.path}/$fileName');
      final bytes = excel.save();
      if (bytes != null) {
        await file.writeAsBytes(bytes);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Exported to ${file.path}'),
              action: SnackBarAction(label: 'OK', onPressed: () {}),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Export failed: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }
}

// ── History list ──────────────────────────────────────────────────────────────

class _HistoryList extends ConsumerStatefulWidget {
  final AsyncValue<List<Map<String, dynamic>>> listAsync;
  final WidgetRef ref;
  const _HistoryList({required this.listAsync, required this.ref});

  @override
  ConsumerState<_HistoryList> createState() => _HistoryListState();
}

class _HistoryListState extends ConsumerState<_HistoryList> {
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;

  @override
  Widget build(BuildContext context) {
    final listAsync = ref.watch(
      journalListProvider((year: _selectedYear, month: _selectedMonth)),
    );

    return Column(
      children: [
        // Month/Year selector
        _MonthSelector(
          year: _selectedYear,
          month: _selectedMonth,
          onChanged: (y, m) => setState(() {
            _selectedYear = y;
            _selectedMonth = m;
          }),
        ),
        const Divider(height: 1),
        Expanded(
          child: listAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (entries) {
              if (entries.isEmpty) {
                return const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.book_outlined, size: 48),
                      SizedBox(height: 12),
                      Text('No journal entries for this month.'),
                    ],
                  ),
                );
              }
              return ListView.separated(
                itemCount: entries.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final entry = entries[i];
                  final dateStr = entry['entry_date'] as String;
                  final hasEod = entry['has_eod'] == true;
                  final energy = entry['energy_level'] as int?;
                  final wins = entry['wins'] as String?;

                  DateTime date;
                  try {
                    date = DateTime.parse(dateStr);
                  } catch (_) {
                    date = DateTime.now();
                  }

                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: hasEod
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.surfaceContainerHighest,
                      foregroundColor: hasEod
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                      child: Text(DateFormat('d').format(date)),
                    ),
                    title: Text(DateFormat('EEEE, MMM d').format(date)),
                    subtitle: wins != null && wins.isNotEmpty
                        ? Text(wins,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis)
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (energy != null) ...[
                          Icon(Icons.bolt,
                              size: 14,
                              color: Theme.of(context).colorScheme.primary),
                          Text('$energy',
                              style:
                                  Theme.of(context).textTheme.bodySmall),
                          const SizedBox(width: 8),
                        ],
                        if (hasEod)
                          const Icon(Icons.check_circle,
                              size: 16, color: Colors.green),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                    onTap: () => context.go('${Routes.journal}/$dateStr'),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MonthSelector extends StatelessWidget {
  final int year;
  final int month;
  final void Function(int year, int month) onChanged;

  const _MonthSelector({
    required this.year,
    required this.month,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final label = DateFormat('MMMM yyyy').format(DateTime(year, month));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () {
              final prev = DateTime(year, month - 1);
              onChanged(prev.year, prev.month);
            },
          ),
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () {
              final next = DateTime(year, month + 1);
              if (next.isBefore(DateTime.now().add(const Duration(days: 1)))) {
                onChanged(next.year, next.month);
              }
            },
          ),
        ],
      ),
    );
  }
}
