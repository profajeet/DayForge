import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/python_bridge/python_bridge.dart';

final timeEntriesProvider = FutureProvider.family<
    List<Map<String, dynamic>>,
    ({String? dateFrom, String? dateTo, String? category})>((ref, params) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result = await bridge.invoke(
    command: 'get_time_entries',
    data: {
      if (params.dateFrom != null) 'date_from': params.dateFrom,
      if (params.dateTo != null) 'date_to': params.dateTo,
      if (params.category != null) 'category': params.category,
    },
  );
  final raw = result['items'];
  final items = raw is List ? raw : <dynamic>[];
  return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

// Simple version for today and recent entries
final recentEntriesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result = await bridge.invoke(command: 'get_time_entries', data: {});
  final items = result['items'] as List? ?? [];
  return items.cast<Map<String, dynamic>>();
});
