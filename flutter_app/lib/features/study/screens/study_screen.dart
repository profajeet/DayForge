import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../services/notification/notification_service.dart';
import '../../../services/python_bridge/python_bridge.dart';
import '../providers/study_provider.dart';

class StudyScreen extends ConsumerWidget {
  const StudyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Study Tracker'),
          bottom: const TabBar(tabs: [
            Tab(icon: Icon(Icons.today_outlined), text: 'Due Today'),
            Tab(icon: Icon(Icons.list_alt_outlined), text: 'All Topics'),
          ]),
        ),
        floatingActionButton: FloatingActionButton(
          child: const Icon(Icons.add),
          onPressed: () => _showAddSheet(context, ref),
        ),
        body: const TabBarView(
          children: [_DueToday(), _AllTopics()],
        ),
      ),
    );
  }

  void _showAddSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          _AddTopicSheet(onAdded: () => ref.invalidate(studyTopicsProvider)),
    );
  }
}

// ── Due Today ─────────────────────────────────────────────────────────────────

class _DueToday extends ConsumerWidget {
  const _DueToday();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dueAsync = ref.watch(dueTopicsProvider);

    return dueAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (items) {
        if (items.isEmpty) {
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle_outline, size: 64),
                SizedBox(height: 12),
                Text('All caught up! No reviews due today.'),
              ],
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: items.length,
          itemBuilder: (context, i) =>
              _ReviewCard(item: items[i], ref: ref),
        );
      },
    );
  }
}

class _ReviewCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final WidgetRef ref;
  const _ReviewCard({required this.item, required this.ref});

  @override
  Widget build(BuildContext context) {
    final stage = item['review_stage'] as int? ?? 1;
    final scheduled = item['scheduled_date'] as String? ?? '';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              CircleAvatar(radius: 16, child: Text('R$stage')),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item['name'] as String? ?? '',
                        style: Theme.of(context).textTheme.titleMedium),
                    if (scheduled.isNotEmpty)
                      Text('Scheduled: $scheduled',
                          style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ]),
            if ((item['description'] as String?)?.isNotEmpty ?? false) ...[
              const SizedBox(height: 8),
              Text(item['description'] as String,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => _markReview(context, 'done'),
                  child: const Text('Done'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _markReview(context, 'skip_today'),
                  child: const Text('Skip Today'),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _markReview(context, 'skip_all'),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Skip All'),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Future<void> _markReview(BuildContext context, String action) async {
    final topicId = item['topic_id'] as int? ?? 0;
    final stage = item['review_stage'] as int? ?? 1;
    final notifId = topicId * 100 + stage;
    final topicName = item['name'] as String? ?? '';

    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      final result = await bridge.invoke(command: 'mark_review', data: {
        'review_id': item['review_id'],
        'action': action,
      });

      // Sync OS notifications — isolated so failures don't break the review.
      try {
        if (action == 'done') {
          await NotificationService.cancelById(notifId);
        } else if (action == 'skip_today') {
          await NotificationService.cancelById(notifId);
          final nextStr = result['next_review_date'] as String?;
          if (nextStr != null) {
            await NotificationService.scheduleStudyReview(
              id: notifId,
              topicName: topicName,
              scheduledDate: DateTime.parse(nextStr),
            );
          }
        } else if (action == 'skip_all') {
          for (int s = 1; s <= 20; s++) {
            await NotificationService.cancelById(topicId * 100 + s);
          }
        }
      } catch (_) {}

      ref.invalidate(dueTopicsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_actionLabel(action))),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  String _actionLabel(String action) => switch (action) {
        'done' => 'Marked as reviewed!',
        'skip_today' => 'Skipped for today.',
        'skip_all' => 'Skipped all future reviews.',
        _ => 'Done',
      };
}

// ── All Topics ────────────────────────────────────────────────────────────────

class _AllTopics extends ConsumerWidget {
  const _AllTopics();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topicsAsync = ref.watch(studyTopicsProvider);

    return topicsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (topics) {
        if (topics.isEmpty) {
          return const Center(child: Text('No topics added yet.'));
        }
        return ListView.separated(
          padding: const EdgeInsets.only(bottom: 80),
          itemCount: topics.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final t = topics[i];
            final pending = t['pending_reviews'] as int? ?? 0;
            final started = t['started_date'] as String? ?? '';
            final isActive = (t['is_active'] as int? ?? 1) == 1;
            return Opacity(
              opacity: isActive ? 1.0 : 0.55,
              child: ListTile(
                title: Text(t['name'] as String? ?? ''),
                subtitle: Text(started.isNotEmpty
                    ? 'Started ${DateFormat.yMMMd().format(DateTime.parse(started))}'
                    : ''),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isActive)
                      _StatusBadge(
                          label: 'Archived',
                          color: Theme.of(context).colorScheme.outline)
                    else if (pending > 0)
                      Badge(
                          label: Text('$pending'),
                          child: const Icon(Icons.book_outlined))
                    else
                      const Icon(Icons.check_circle_outline,
                          color: Colors.green),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () => _showDetailSheet(context, ref, t),
              ),
            );
          },
        );
      },
    );
  }

  void _showDetailSheet(
      BuildContext context, WidgetRef ref, Map<String, dynamic> topic) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TopicDetailSheet(
        topic: topic,
        onUpdated: () {
          ref.invalidate(studyTopicsProvider);
          ref.invalidate(dueTopicsProvider);
        },
      ),
    );
  }
}

// ── Topic detail / edit sheet ─────────────────────────────────────────────────

class _TopicDetailSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> topic;
  final VoidCallback onUpdated;

  const _TopicDetailSheet({required this.topic, required this.onUpdated});

  @override
  ConsumerState<_TopicDetailSheet> createState() => _TopicDetailSheetState();
}

class _TopicDetailSheetState extends ConsumerState<_TopicDetailSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _intervalsCtrl;
  bool _editing = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
        text: widget.topic['name'] as String? ?? '');
    _descCtrl = TextEditingController(
        text: widget.topic['description'] as String? ?? '');
    _intervalsCtrl = TextEditingController(
        text: widget.topic['intervals_display'] as String? ?? '3,7,15');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _intervalsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topicId = widget.topic['id'] as int;
    final started = widget.topic['started_date'] as String? ?? '';
    final pending = widget.topic['pending_reviews'] as int? ?? 0;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scrollCtrl) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Title bar
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(children: [
                Expanded(
                  child: Text(
                    _editing ? 'Edit Topic' : 'Topic Details',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (!_editing)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Edit',
                    onPressed: () => setState(() => _editing = true),
                  ),
              ]),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(20),
                children: [
                  if (_editing) ...[
                    TextField(
                      controller: _nameCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Topic name *'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _descCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Description (optional)'),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _intervalsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Review intervals (days)',
                        hintText: 'e.g. 3, 7, 15, 30',
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Note: changing intervals does not reschedule existing reviews.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline),
                    ),
                    const SizedBox(height: 20),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      TextButton(
                        onPressed: () => setState(() => _editing = false),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        child: const Text('Save Changes'),
                      ),
                    ]),
                  ] else ...[
                    _DetailRow(label: 'Name', value: _nameCtrl.text),
                    if (_descCtrl.text.isNotEmpty)
                      _DetailRow(
                          label: 'Description', value: _descCtrl.text),
                    if (started.isNotEmpty)
                      _DetailRow(
                        label: 'Started',
                        value: DateFormat.yMMMd()
                            .format(DateTime.parse(started)),
                      ),
                    _DetailRow(
                        label: 'Review intervals',
                        value: '${_intervalsCtrl.text} days'),
                    _DetailRow(
                        label: 'Pending reviews', value: '$pending'),
                    if ((widget.topic['is_active'] as int? ?? 1) == 0) ...[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Reactivate Topic'),
                        onPressed: _saving ? null : _reactivate,
                      ),
                    ],
                    const SizedBox(height: 20),
                    Text('Review Schedule',
                        style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 8),
                    _ReviewSchedule(topicId: topicId),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final intervals = _intervalsCtrl.text
          .split(',')
          .map((s) => int.tryParse(s.trim()))
          .whereType<int>()
          .toList();

      final bridge = await ref.read(pythonBridgeProvider.future);
      await bridge.invoke(command: 'update_study_topic', data: {
        'id': widget.topic['id'],
        'name': _nameCtrl.text.trim(),
        'description':
            _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        'custom_intervals': intervals.isEmpty ? [3, 7, 15] : intervals,
      });
      widget.onUpdated();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _reactivate() async {
    setState(() => _saving = true);
    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      await bridge.invoke(command: 'update_study_topic', data: {
        'id': widget.topic['id'],
        'is_active': 1,
      });
      widget.onUpdated();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.outline)),
          ),
          Expanded(
              child: Text(value,
                  style: Theme.of(context).textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _ReviewSchedule extends ConsumerWidget {
  final int topicId;
  const _ReviewSchedule({required this.topicId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewsAsync = ref.watch(topicReviewsProvider(topicId));

    return reviewsAsync.when(
      loading: () => const LinearProgressIndicator(),
      error: (e, _) => Text('Error: $e',
          style: const TextStyle(color: Colors.red)),
      data: (reviews) {
        if (reviews.isEmpty) {
          return Text('No reviews scheduled.',
              style: Theme.of(context).textTheme.bodySmall);
        }
        return Column(
          children: reviews.map((r) {
            final status = r['status'] as String? ?? 'pending';
            final date = r['scheduled_date'] as String? ?? '';
            final stage = r['review_stage'] as int? ?? 1;
            final isDone = status == 'done';
            final isSkipped = status.startsWith('skipped');
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: isDone
                    ? Colors.green.withValues(alpha: 0.15)
                    : isSkipped
                        ? Colors.grey.withValues(alpha: 0.15)
                        : Theme.of(context)
                            .colorScheme
                            .primaryContainer,
                child: Text('R$stage',
                    style: TextStyle(
                        fontSize: 10,
                        color: isDone
                            ? Colors.green
                            : isSkipped
                                ? Colors.grey
                                : Theme.of(context)
                                    .colorScheme
                                    .primary)),
              ),
              title: Text(date.isNotEmpty
                  ? DateFormat.yMMMd().format(DateTime.parse(date))
                  : '—'),
              trailing: _statusChip(context, status),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _statusChip(BuildContext context, String status) {
    Color color;
    String label;
    switch (status) {
      case 'done':
        color = Colors.green;
        label = 'Done';
        break;
      case 'skipped_all':
        color = Colors.grey;
        label = 'Skipped';
        break;
      default:
        color = Theme.of(context).colorScheme.primary;
        label = 'Pending';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

// ── Add Topic Sheet ───────────────────────────────────────────────────────────

class _AddTopicSheet extends ConsumerStatefulWidget {
  final VoidCallback onAdded;
  const _AddTopicSheet({required this.onAdded});

  @override
  ConsumerState<_AddTopicSheet> createState() => _AddTopicSheetState();
}

class _AddTopicSheetState extends ConsumerState<_AddTopicSheet> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _intervalsCtrl = TextEditingController(text: '3, 7, 15');
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _intervalsCtrl.dispose();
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
          Text('Add Study Topic',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
                labelText: 'Topic name *',
                hintText: 'e.g. Reinforcement Learning'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descCtrl,
            decoration:
                const InputDecoration(labelText: 'Description (optional)'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _intervalsCtrl,
            decoration: const InputDecoration(
              labelText: 'Review intervals (days)',
              hintText: 'e.g. 3, 7, 15, 30',
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'You will be reminded to review this topic after each interval.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _saving ? null : _add,
              child: const Text('Add Topic'),
            ),
          ]),
        ],
      ),
    );
  }

  Future<void> _add() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final intervals = _intervalsCtrl.text
          .split(',')
          .map((s) => int.tryParse(s.trim()))
          .whereType<int>()
          .toList();

      final bridge = await ref.read(pythonBridgeProvider.future);
      final result = await bridge.invoke(command: 'add_study_topic', data: {
        'name': _nameCtrl.text.trim(),
        'description': _descCtrl.text.trim().isEmpty
            ? null
            : _descCtrl.text.trim(),
        'started_date': DateTime.now().toIso8601String().substring(0, 10),
        'custom_intervals': intervals.isEmpty ? [3, 7, 15] : intervals,
      });
      // Schedule notifications — isolated so a device permission failure
      // never prevents the topic from being saved and the sheet from closing.
      try {
        final topicId = result['id'] as int? ?? 0;
        final reviewDates =
            (result['review_dates'] as List? ?? []).cast<String>();
        for (int i = 0; i < reviewDates.length; i++) {
          await NotificationService.scheduleStudyReview(
            id: topicId * 100 + (i + 1),
            topicName: _nameCtrl.text.trim(),
            scheduledDate: DateTime.parse(reviewDates[i]),
          );
        }
      } catch (_) {}
      widget.onAdded();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
