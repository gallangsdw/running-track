import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/dio_client.dart';
import '../domain/performance_models.dart';

class PerformanceRepository {
  PerformanceRepository({
    required this.dio,
    required this.database,
  });

  final Dio dio;
  final AppDatabase database;

  static String _overviewKey(String range) => 'performance_overview_$range';
  static const _pbsKey = 'performance_pbs';

  Future<PerformanceOverview?> loadCachedOverview(String range) async {
    final raw = await database.getPayloadJson(_overviewKey(range));
    if (raw == null || raw.isEmpty) return null;
    try {
      return PerformanceOverview.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<PerformanceOverview> fetchOverview(String range) async {
    final response = await dio.get<Map<String, dynamic>>(
      '/performance/overview',
      queryParameters: {'range': range},
    );
    final data = response.data!;
    final parsed = PerformanceOverview.fromJson(data);
    await database.savePayloadJson(_overviewKey(range), jsonEncode(data));
    return parsed;
  }

  Future<List<PersonalBestItem>> loadCachedPersonalBests() async {
    final raw = await database.getPayloadJson(_pbsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return _decodePbs(jsonDecode(raw));
    } catch (_) {
      return const [];
    }
  }

  Future<List<PersonalBestItem>> fetchPersonalBests() async {
    final response = await dio.get<dynamic>('/performance/pbs');
    final raw = response.data;
    await database.savePayloadJson(_pbsKey, jsonEncode(raw));
    return _decodePbs(raw);
  }

  List<PersonalBestItem> _decodePbs(dynamic raw) {
    final List<dynamic> list;
    if (raw is List<dynamic>) {
      list = raw;
    } else if (raw is Map<String, dynamic> && raw['items'] is List<dynamic>) {
      list = raw['items'] as List<dynamic>;
    } else {
      list = const [];
    }
    return list
        .whereType<Map<String, dynamic>>()
        .map(PersonalBestItem.fromJson)
        .toList();
  }
}

final performanceRepositoryProvider = Provider<PerformanceRepository>((ref) {
  return PerformanceRepository(
    dio: ref.watch(dioProvider),
    database: ref.watch(appDatabaseProvider),
  );
});
