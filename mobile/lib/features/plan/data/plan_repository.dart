import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/dio_client.dart';
import '../domain/plan_models.dart';

class PlanRepository {
  PlanRepository({
    required this.dio,
    required this.database,
  });

  final Dio dio;
  final AppDatabase database;

  static const _currentPlanCacheKey = 'plan_current';
  static const _racesCacheKey = 'plan_races';

  Future<CurrentPlanData?> loadCachedCurrentPlan() async {
    final raw = await database.getPayloadJson(_currentPlanCacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return CurrentPlanData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<CurrentPlanData> fetchCurrentPlan({String? from, String? to}) async {
    final query = <String, dynamic>{};
    if (from != null) query['from'] = from;
    if (to != null) query['to'] = to;

    final response = await dio.get<Map<String, dynamic>>(
      '/plan/current',
      queryParameters: query.isEmpty ? null : query,
    );
    final data = response.data!;
    final parsed = CurrentPlanData.fromJson(data);
    if (from == null && to == null) {
      await database.savePayloadJson(_currentPlanCacheKey, jsonEncode(data));
    }
    return parsed;
  }

  Future<BlockPreviewData> previewBlock(Map<String, dynamic> payload) async {
    final response = await dio.post<Map<String, dynamic>>(
      '/plan/blocks/preview',
      data: payload,
    );
    return BlockPreviewData.fromJson(response.data!);
  }

  Future<void> createBlock(Map<String, dynamic> payload) async {
    await dio.post<Map<String, dynamic>>('/plan/blocks', data: payload);
  }

  Future<SessionDetailData> fetchSessionDetail(String sessionId) async {
    final response =
        await dio.get<Map<String, dynamic>>('/plan/sessions/$sessionId');
    return SessionDetailData.fromJson(response.data!);
  }

  Future<PlannedSessionModel> updateSession(
    String sessionId, {
    String? notes,
    String? status,
  }) async {
    final body = <String, dynamic>{};
    if (notes != null) body['notes'] = notes;
    if (status != null) body['status'] = status;
    final response = await dio.patch<Map<String, dynamic>>(
      '/plan/sessions/$sessionId',
      data: body,
    );
    return PlannedSessionModel.fromJson(response.data!);
  }

  Future<void> resolveMissedSession(String sessionId, String action) async {
    await dio.post<Map<String, dynamic>>(
      '/plan/sessions/$sessionId/resolve-missed',
      data: {'action': action},
    );
  }

  Future<void> undoRevision(String revisionId) async {
    await dio.post<Map<String, dynamic>>('/plan/revisions/$revisionId/undo');
  }

  Future<void> startPause({
    required String reason,
    String? plannedEndDate,
  }) async {
    await dio.post<Map<String, dynamic>>(
      '/plan/pause',
      data: {
        'reason': reason,
        'plannedEndDate': ?plannedEndDate,
      },
    );
  }

  Future<void> endPause() async {
    await dio.post<Map<String, dynamic>>('/plan/pause/end');
  }

  Future<void> cancelCurrentPlan() async {
    await dio.delete<Map<String, dynamic>>('/plan/current');
  }

  Future<List<RaceHistoryItem>> loadCachedRaces() async {
    final raw = await database.getPayloadJson(_racesCacheKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final items = decoded['items'] as List<dynamic>? ?? const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map(RaceHistoryItem.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<RaceHistoryItem>> fetchRaces() async {
    final response = await dio.get<Map<String, dynamic>>('/plan/races');
    final data = response.data!;
    await database.savePayloadJson(_racesCacheKey, jsonEncode(data));
    final rawItems = data['items'] as List<dynamic>? ?? const [];
    return rawItems
        .whereType<Map<String, dynamic>>()
        .map(RaceHistoryItem.fromJson)
        .toList();
  }

  Future<void> updateWeeklyTargetDistanceM(int? meters) async {
    await dio.patch<Map<String, dynamic>>(
      '/profile/settings',
      data: {'weeklyTargetDistanceM': meters},
    );
  }
}

final planRepositoryProvider = Provider<PlanRepository>((ref) {
  return PlanRepository(
    dio: ref.watch(dioProvider),
    database: ref.watch(appDatabaseProvider),
  );
});
