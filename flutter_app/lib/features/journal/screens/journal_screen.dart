import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../services/python_bridge/python_bridge.dart';
import '../providers/journal_provider.dart';
import '../widgets/morning_tab.dart';
import '../widgets/schedule_tab.dart';
import '../widgets/todo_tab.dart';
import '../widgets/evening_tab.dart';

class JournalScreen extends ConsumerWidget {
  final String? date;
  const JournalScreen({super.key, this.date});

  String get _today => DateFormat('yyyy-MM-dd').format(DateTime.now());

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entryDate = date ?? _today;
    return _JournalEditor(date: entryDate);
  }
}

class _JournalEditor extends ConsumerStatefulWidget {
  final String date;
  const _JournalEditor({required this.date});

  @override
  ConsumerState<_JournalEditor> createState() => _JournalEditorState();
}

class _JournalEditorState extends ConsumerState<_JournalEditor>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      final draft = ref.read(journalDraftProvider(widget.date));
      await bridge.invoke(command: 'save_journal', data: draft.toMap());
      ref.invalidate(journalEntryProvider(widget.date));
      ref.invalidate(journalListProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Journal saved')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Eagerly initialize draft (loads existing entry if any)
    final bridgeAsync = ref.watch(pythonBridgeProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Daily Journal'),
            Text(
              DateFormat('EEEE, MMM d yyyy').format(DateTime.parse(widget.date)),
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(icon: Icon(Icons.wb_sunny_outlined), text: 'Morning'),
            Tab(icon: Icon(Icons.calendar_view_day_outlined), text: 'Schedule'),
            Tab(icon: Icon(Icons.checklist_outlined), text: 'Todo'),
            Tab(icon: Icon(Icons.nights_stay_outlined), text: 'Evening'),
          ],
        ),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            IconButton(
              icon: const Icon(Icons.save_outlined),
              tooltip: 'Save journal',
              onPressed: _save,
            ),
        ],
      ),
      body: bridgeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Bridge error: $e')),
        data: (_) => Consumer(
          builder: (context, ref, _) {
            // Try to watch the draft — it throws StateError if bridge not ready
            try {
              ref.watch(journalDraftProvider(widget.date));
            } catch (_) {
              return const Center(child: CircularProgressIndicator());
            }
            return TabBarView(
              controller: _tabs,
              children: [
                MorningTab(date: widget.date),
                ScheduleTab(date: widget.date),
                TodoTab(date: widget.date),
                EveningTab(date: widget.date),
              ],
            );
          },
        ),
      ),
    );
  }
}
