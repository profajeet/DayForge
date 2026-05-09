import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/python_bridge/python_bridge.dart';

final studyTopicsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result = await bridge.invoke(command: 'list_study_topics', data: {});
  final items = result['items'] as List? ?? [];
  return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

final dueTopicsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final today = DateTime.now().toIso8601String().substring(0, 10);
  final result =
      await bridge.invoke(command: 'get_due_topics', data: {'date': today});
  final items = result['items'] as List? ?? [];
  return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

final topicReviewsProvider =
    FutureProvider.autoDispose.family<List<Map<String, dynamic>>, int>((ref, topicId) async {
  final bridge = await ref.watch(pythonBridgeProvider.future);
  final result = await bridge.invoke(
      command: 'get_study_topic_reviews', data: {'topic_id': topicId});
  final items = result['items'] as List? ?? [];
  return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
});
