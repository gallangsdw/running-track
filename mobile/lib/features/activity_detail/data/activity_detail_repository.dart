import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/dio_client.dart';
import '../domain/activity_detail_models.dart';

class ActivityDetailRepository {
  ActivityDetailRepository({
    required this.dio,
    required this.database,
  });

  final Dio dio;
  final AppDatabase database;

  Future<ActivityDetail?> loadCachedDetail(String id) async {
    final raw = await database.getActivityDetailJson(id);
    if (raw == null || raw.isEmpty) return null;
    try {
      return ActivityDetail.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<ActivityStream?> loadCachedStream(String id) async {
    final raw = await database.getActivityStreamJson(id);
    if (raw == null || raw.isEmpty) return null;
    try {
      return ActivityStream.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<ActivityDetail> fetchDetail(String id) async {
    final response = await dio.get<Map<String, dynamic>>('/activities/$id');
    final data = response.data!;
    final detail = ActivityDetail.fromJson(data);
    await database.saveActivityDetailJson(
      id,
      detail.startedAt,
      jsonEncode(data),
    );
    return detail;
  }

  Future<ActivityStream> fetchMobileStream(String id) async {
    final response = await dio.get<Map<String, dynamic>>(
      '/activities/$id/streams',
      queryParameters: const {'resolution': 'mobile'},
    );
    final data = response.data!;
    final stream = ActivityStream.fromJson(data);
    await database.saveActivityStreamJson(id, 'mobile', jsonEncode(data));
    return stream;
  }

  Future<ActivityDetail> updateActivity(
    String id, {
    String? notes,
    List<String>? gearIds,
  }) async {
    final payload = <String, dynamic>{};
    if (notes != null) payload['notes'] = notes;
    if (gearIds != null) payload['gearIds'] = gearIds;

    final response = await dio.patch<Map<String, dynamic>>(
      '/activities/$id',
      data: payload,
    );
    final data = response.data!;
    final detail = ActivityDetail.fromJson(data);
    await database.saveActivityDetailJson(
      id,
      detail.startedAt,
      jsonEncode(data),
    );
    return detail;
  }

  Future<List<GearOption>> fetchAvailableGears() async {
    final response = await dio.get<Map<String, dynamic>>(
      '/gears',
      queryParameters: const {'includeRetired': false},
    );
    final rawItems = response.data?['items'] as List<dynamic>? ?? const [];
    return rawItems
        .whereType<Map<String, dynamic>>()
        .map(GearOption.fromJson)
        .toList();
  }
}

final activityDetailRepositoryProvider =
    Provider<ActivityDetailRepository>((ref) {
  return ActivityDetailRepository(
    dio: ref.watch(dioProvider),
    database: ref.watch(appDatabaseProvider),
  );
});
