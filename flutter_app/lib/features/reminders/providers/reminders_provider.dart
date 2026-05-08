import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/python_bridge/python_bridge.dart';

final remindersProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result = await bridge.invoke(command: 'list_reminders', data: {});
  final items = result['items'] as List? ?? [];
  return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
});
