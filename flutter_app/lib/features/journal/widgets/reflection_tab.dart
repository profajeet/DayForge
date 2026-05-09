import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../services/python_bridge/python_bridge.dart';

// Provider: list of reflections for a given date
final _reflectionsProvider =
    FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String>(
  (ref, date) async {
    final bridge = await ref.watch(pythonBridgeProvider.future);
    final result =
        await bridge.invoke(command: 'get_reflections', data: {'date': date});
    final items = result['items'] as List? ?? [];
    return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  },
);

class ReflectionTab extends ConsumerStatefulWidget {
  final String date;
  const ReflectionTab({super.key, required this.date});

  @override
  ConsumerState<ReflectionTab> createState() => _ReflectionTabState();
}

class _ReflectionTabState extends ConsumerState<ReflectionTab> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  bool _adding = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    setState(() => _adding = true);
    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      await bridge.invoke(command: 'add_reflection', data: {
        'journal_date': widget.date,
        'content': text,
      });
      _controller.clear();
      ref.invalidate(_reflectionsProvider(widget.date));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Failed to save: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _delete(int id) async {
    try {
      final bridge = await ref.read(pythonBridgeProvider.future);
      await bridge.invoke(command: 'delete_reflection', data: {'id': id});
      ref.invalidate(_reflectionsProvider(widget.date));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final reflectionsAsync = ref.watch(_reflectionsProvider(widget.date));

    return Column(
      children: [
        // Input area
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _controller,
                focusNode: _focusNode,
                decoration: const InputDecoration(
                  hintText: 'Write a reflection, thought, or note…',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                maxLines: 4,
                minLines: 3,
                textInputAction: TextInputAction.newline,
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: _adding
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.add),
                label: const Text('Add'),
                onPressed: _adding ? null : _add,
              ),
            ],
          ),
        ),

        const Divider(height: 1),

        // Entries list
        Expanded(
          child: reflectionsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (entries) {
              if (entries.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.edit_note_outlined,
                          size: 48,
                          color: Theme.of(context).colorScheme.outline),
                      const SizedBox(height: 10),
                      Text(
                        'No reflections yet.\nAdd your first one above.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.outline),
                      ),
                    ],
                  ),
                );
              }

              return ListView.separated(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                itemCount: entries.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final entry = entries[i];
                  final createdAt = entry['created_at'] as int? ?? 0;
                  final time = DateTime.fromMillisecondsSinceEpoch(createdAt);
                  final timeLabel = DateFormat('h:mm a').format(time);
                  final id = entry['id'] as int;

                  return Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  timeLabel,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  entry['content'] as String? ?? '',
                                  style:
                                      Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18),
                            color: Theme.of(context).colorScheme.outline,
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Delete',
                            onPressed: () => _confirmDelete(context, id),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _confirmDelete(BuildContext context, int id) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete reflection?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              _delete(id);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
