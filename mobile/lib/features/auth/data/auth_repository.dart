import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/token_storage.dart';
import '../domain/auth_models.dart';

class AuthRepository {
  AuthRepository({
    required this.dio,
    required this.tokenStorage,
    required this.database,
  });

  final Dio dio;
  final TokenStorage tokenStorage;
  final AppDatabase database;

  Future<AuthTokenResult> login({
    required String email,
    required String password,
  }) async {
    final response = await dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': email.trim(), 'password': password},
    );
    final result = AuthTokenResult.fromJson(response.data!);
    await _persistAuthResult(result);
    return result;
  }

  Future<AuthTokenResult> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await dio.post<Map<String, dynamic>>(
      '/auth/register',
      data: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
      },
    );
    final result = AuthTokenResult.fromJson(response.data!);
    await _persistAuthResult(result);
    return result;
  }

  Future<AuthUser> getMe() async {
    final response = await dio.get<Map<String, dynamic>>('/auth/me');
    final user = AuthUser.fromJson(response.data!);
    await tokenStorage.saveUserJson(jsonEncode(user.toJson()));
    return user;
  }

  Future<IntegrationStatusInfo> getIntegrationStatus() async {
    final response =
        await dio.get<Map<String, dynamic>>('/integrations/status');
    return IntegrationStatusInfo.fromJson(response.data!);
  }

  Future<void> logout() async {
    try {
      final refreshToken = await tokenStorage.readRefreshToken();
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await dio.post<void>(
          '/auth/logout',
          data: {'refreshToken': refreshToken},
        );
      }
    } catch (_) {
      // Tetap lanjut hapus kredensial lokal jika offline.
    } finally {
      await tokenStorage.clearTokens();
      await database.clearAllCache();
    }
  }

  Future<void> _persistAuthResult(AuthTokenResult result) async {
    await tokenStorage.saveTokens(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
    );
    await tokenStorage.saveUserJson(jsonEncode(result.user.toJson()));
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    dio: ref.watch(dioProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
    database: ref.watch(appDatabaseProvider),
  );
});
