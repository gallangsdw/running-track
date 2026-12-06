import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/dio_client.dart';
import '../domain/home_models.dart';

class PaginatedActivitiesResult {
  const PaginatedActivitiesResult({
    required this.items,
    required this.total,
  });

  final List<ActivitySummaryItem> items;
  final int total;
}

class HomeRepository {
  HomeRepository({
    required this.dio,
    required this.database,
  });

  final Dio dio;
  final AppDatabase database;

  Future<HomeSummary?> loadCachedSummary() async {
    final raw = await database.getHomeSummaryJson();
    if (raw == null || raw.isEmpty) return null;
    try {
      return HomeSummary.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<List<ActivitySummaryItem>> loadCachedActivities({
    int limit = 20,
    int offset = 0,
  }) async {
    final rawList = await database.getRecentActivitiesJson(
      limit: limit,
      offset: offset,
    );
    final items = <ActivitySummaryItem>[];
    for (final raw in rawList) {
      try {
        items.add(
          ActivitySummaryItem.fromJson(jsonDecode(raw) as Map<String, dynamic>),
        );
      } catch (_) {}
    }
    return items;
  }

  Future<HomeSummary> fetchFreshSummary() async {
    final response = await dio.get<Map<String, dynamic>>('/home/summary');
    final data = response.data!;
    final summary = HomeSummary.fromJson(data);

    await database.saveHomeSummaryJson(jsonEncode(data));
    await database.upsertActivitySummaries(
      summary.recentActivities
          .map(
            (a) => (
              id: a.id,
              startedAt: a.startedAt,
              summaryJson: jsonEncode(a.toJson()),
            ),
          )
          .toList(),
    );

    return summary;
  }

  Future<void> triggerDeltaSync({int daysBack = 14}) async {
    await dio.post<Map<String, dynamic>>(
      '/sync/trigger',
      data: {'daysBack': daysBack},
    );
  }

  Future<void> resolveMissedSession(
    String sessionId, {
    required String action,
  }) async {
    await dio.post<Map<String, dynamic>>(
      '/plan/sessions/$sessionId/resolve-missed',
      data: {'action': action},
    );
  }

  Future<PaginatedActivitiesResult> fetchActivitiesPage({
    required int offset,
    int limit = 20,
  }) async {
    final response = await dio.get<Map<String, dynamic>>(
      '/activities',
      queryParameters: {'limit': limit, 'offset': offset},
    );
    final data = response.data!;
    final rawItems = data['items'] as List<dynamic>? ?? const [];
    final items = rawItems
        .whereType<Map<String, dynamic>>()
        .map(ActivitySummaryItem.fromJson)
        .toList();
    final total = (data['total'] as num?)?.round() ?? items.length;

    await database.upsertActivitySummaries(
      items
          .map(
            (a) => (
              id: a.id,
              startedAt: a.startedAt,
              summaryJson: jsonEncode(a.toJson()),
            ),
          )
          .toList(),
    );

    return PaginatedActivitiesResult(items: items, total: total);
  }
}

final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  return HomeRepository(
    dio: ref.watch(dioProvider),
    database: ref.watch(appDatabaseProvider),
  );
});
