import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../providers/journal_provider.dart';
import '../models/journal_models.dart';

void _notifyDataChange(WidgetRef ref) =>
    ref.read(dataChangeProvider.notifier).state++;

class TodoTab extends ConsumerStatefulWidget {
  final String date;
  const TodoTab({super.key, required this.date});

  @override
  ConsumerState<TodoTab> createState() => _TodoTabState();
}

class _TodoTabState extends ConsumerState<TodoTab> {
  final _controller = TextEditingController();
  String _selectedPriority = 'none';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(journalDraftProvider(widget.date));
    final notifier = ref.read(journalDraftProvider(widget.date).notifier);

    return Column(
      children: [
        // Priority selector row
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Row(
            children: [
              Text('Priority:',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.outline)),
              const SizedBox(width: 8),
              _PriorityChip(
                selected: _selectedPriority,
                onChanged: (v) => setState(() => _selectedPriority = v),
              ),
            ],
          ),
        ),
        // Task input row
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  decoration: const InputDecoration(
                    hintText: 'Add a task…',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _addItem(notifier),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => _addItem(notifier),
              ),
            ],
          ),
        ),
        const Divider(),

        // Todo list
        Expanded(
          child: draft.todoItems.isEmpty
              ? const Center(child: Text('No tasks yet. Add one above.'))
              : ReorderableListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: draft.todoItems.length,
                  onReorder: (oldIndex, newIndex) {
                    final todos = List<TodoItem>.from(draft.todoItems);
                    if (newIndex > oldIndex) newIndex--;
                    final item = todos.removeAt(oldIndex);
                    todos.insert(newIndex, item);
                    notifier.update((d) => d..todoItems = todos);
                  },
                  itemBuilder: (context, i) {
                    final item = draft.todoItems[i];
                    return Dismissible(
                      key: ValueKey('todo_${widget.date}_$i'),
                      direction: DismissDirection.endToStart,
                      onDismissed: (_) {
                        notifier.removeTodo(i);
                        _notifyDataChange(ref);
                      },
                      background: Container(
                        color: Colors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 16),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      child: ListTile(
                        leading: Checkbox(
                          value: item.isDone,
                          onChanged: (_) {
                            notifier.toggleTodo(i);
                            _notifyDataChange(ref);
                          },
                        ),
                        title: Text(
                          item.text,
                          style: item.isDone
                              ? const TextStyle(
                                  decoration: TextDecoration.lineThrough)
                              : null,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (item.priority != 'none')
                              _PriorityBadge(priority: item.priority),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18),
                              color: Theme.of(context).colorScheme.outline,
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Delete task',
                              onPressed: () {
                                notifier.removeTodo(i);
                                _notifyDataChange(ref);
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _addItem(JournalDraftNotifier notifier) {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    notifier.addTodo(text, _selectedPriority);
    _notifyDataChange(ref);
    _controller.clear();
  }
}

class _PriorityChip extends StatelessWidget {
  final String selected;
  final void Function(String) onChanged;
  const _PriorityChip({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<String>(
      segments: const [
        ButtonSegment(value: 'none', label: Text('—')),
        ButtonSegment(value: 'p1', label: Text('P1')),
        ButtonSegment(value: 'p2', label: Text('P2')),
        ButtonSegment(value: 'p3', label: Text('P3')),
      ],
      selected: {selected},
      onSelectionChanged: (s) => onChanged(s.first),
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
    );
  }
}

class _PriorityBadge extends StatelessWidget {
  final String priority;
  const _PriorityBadge({required this.priority});

  static const _colors = {
    'p1': Colors.red,
    'p2': Colors.orange,
    'p3': Colors.blue,
  };

  @override
  Widget build(BuildContext context) {
    final color = _colors[priority] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        priority.toUpperCase(),
        style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }
}
