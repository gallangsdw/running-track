import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/dio_client.dart';
import '../../onboarding/data/onboarding_repository.dart';
import '../domain/profile_models.dart';

class ProfileRepository {
  ProfileRepository({
    required this.dio,
    required this.database,
  });

  final Dio dio;
  final AppDatabase database;

  static const _settingsKey = 'profile_settings';
  static const _gearsKey = 'profile_gears';
  static const _integrationsKey = 'profile_integrations_status';

  Future<ProfileSettingsResponse?> loadCachedSettings() async {
    final raw = await database.getPayloadJson(_settingsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return ProfileSettingsResponse.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<ProfileSettingsResponse> fetchSettings() async {
    final response = await dio.get<Map<String, dynamic>>('/profile/settings');
    final data = response.data!;
    final parsed = ProfileSettingsResponse.fromJson(data);
    await database.savePayloadJson(_settingsKey, jsonEncode(data));
    return parsed;
  }

  Future<ProfileSettingsResponse> updateSettings(
    Map<String, dynamic> payload,
  ) async {
    final response = await dio.patch<Map<String, dynamic>>(
      '/profile/settings',
      data: payload,
    );
    final data = response.data!;
    final parsed = ProfileSettingsResponse.fromJson(data);
    await database.savePayloadJson(_settingsKey, jsonEncode(data));
    return parsed;
  }

  Future<IntegrationStatusModel?> loadCachedIntegrationStatus() async {
    final raw = await database.getPayloadJson(_integrationsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return IntegrationStatusModel.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<IntegrationStatusModel> fetchIntegrationStatus() async {
    final response = await dio.get<Map<String, dynamic>>('/integrations/status');
    final data = response.data!;
    final parsed = IntegrationStatusModel.fromJson(data);
    await database.savePayloadJson(_integrationsKey, jsonEncode(data));
    return parsed;
  }

  Future<void> triggerSync({int daysBack = 14}) async {
    await dio.post<Map<String, dynamic>>(
      '/sync/trigger',
      data: {'daysBack': daysBack},
    );
  }

  Future<SyncJobStatus> getSyncJob(String jobId) async {
    final response = await dio.get<Map<String, dynamic>>('/sync/jobs/$jobId');
    return SyncJobStatus.fromJson(response.data!);
  }

  Future<List<GearItem>> loadCachedGears() async {
    final raw = await database.getPayloadJson(_gearsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final rawItems = decoded['items'] as List<dynamic>? ?? const [];
      return rawItems
          .whereType<Map<String, dynamic>>()
          .map(GearItem.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<GearItem>> fetchGears() async {
    final response = await dio.get<Map<String, dynamic>>('/gears');
    final data = response.data!;
    await database.savePayloadJson(_gearsKey, jsonEncode(data));
    final rawItems = data['items'] as List<dynamic>? ?? const [];
    return rawItems
        .whereType<Map<String, dynamic>>()
        .map(GearItem.fromJson)
        .toList();
  }

  Future<GearItem> createGear(Map<String, dynamic> payload) async {
    final response = await dio.post<Map<String, dynamic>>(
      '/gears',
      data: payload,
    );
    return GearItem.fromJson(response.data!);
  }

  Future<GearItem> updateGear(
    String gearId,
    Map<String, dynamic> payload,
  ) async {
    final response = await dio.patch<Map<String, dynamic>>(
      '/gears/$gearId',
      data: payload,
    );
    return GearItem.fromJson(response.data!);
  }

  Future<void> deleteGear(String gearId) async {
    await dio.delete<Map<String, dynamic>>('/gears/$gearId');
  }

  Future<Map<String, dynamic>> exportAccountData() async {
    final response = await dio.get<Map<String, dynamic>>('/account/export');
    return response.data!;
  }

  Future<void> deleteAccount() async {
    await dio.delete<Map<String, dynamic>>('/account');
    await database.clearAllCache();
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(
    dio: ref.watch(dioProvider),
    database: ref.watch(appDatabaseProvider),
  );
});
