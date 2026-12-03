import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api_config.dart';
import 'token_storage.dart';

class AuthSessionNotifier {
  VoidCallback? onSessionExpired;
}

final authSessionNotifierProvider = Provider<AuthSessionNotifier>((ref) {
  return AuthSessionNotifier();
});

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required TokenStorage tokenStorage,
    required Dio refreshDio,
    required Dio mainDio,
    VoidCallback? onSessionExpired,
  })  : _tokenStorage = tokenStorage,
        _refreshDio = refreshDio,
        _mainDio = mainDio,
        _onSessionExpired = onSessionExpired;

  final TokenStorage _tokenStorage;
  final Dio _refreshDio;
  final Dio _mainDio;
  final VoidCallback? _onSessionExpired;

  Completer<String?>? _refreshCompleter;

  static const _publicAuthPaths = {
    '/auth/login',
    '/auth/register',
    '/auth/google',
    '/auth/refresh',
  };

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (_publicAuthPaths.contains(options.path)) {
      handler.next(options);
      return;
    }

    final accessToken = await _tokenStorage.readAccessToken();
    if (accessToken != null && accessToken.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $accessToken';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final request = err.requestOptions;

    if (statusCode != 401 ||
        _publicAuthPaths.contains(request.path) ||
        request.extra['_retried'] == true) {
      handler.next(err);
      return;
    }

    final newAccessToken = await _refreshAccessTokenLocked();
    if (newAccessToken == null) {
      handler.next(err);
      return;
    }

    try {
      request.extra['_retried'] = true;
      request.headers['Authorization'] = 'Bearer $newAccessToken';
      final response = await _mainDio.fetch<dynamic>(request);
      handler.resolve(response);
    } on DioException catch (retryErr) {
      handler.next(retryErr);
    }
  }

  Future<String?> _refreshAccessTokenLocked() async {
    final existing = _refreshCompleter;
    if (existing != null) {
      return existing.future;
    }

    final completer = Completer<String?>();
    _refreshCompleter = completer;

    try {
      final refreshToken = await _tokenStorage.readRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        await _tokenStorage.clearTokens();
        _onSessionExpired?.call();
        completer.complete(null);
        return completer.future;
      }

      final response = await _refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      final data = response.data;
      final nextAccess = data?['accessToken'] as String?;
      final nextRefresh = data?['refreshToken'] as String?;

      if (nextAccess == null || nextRefresh == null) {
        await _tokenStorage.clearTokens();
        _onSessionExpired?.call();
        completer.complete(null);
        return completer.future;
      }

      await _tokenStorage.saveTokens(
        accessToken: nextAccess,
        refreshToken: nextRefresh,
      );
      completer.complete(nextAccess);
      return completer.future;
    } catch (_) {
      await _tokenStorage.clearTokens();
      _onSessionExpired?.call();
      completer.complete(null);
      return completer.future;
    } finally {
      _refreshCompleter = null;
    }
  }
}

Dio createApiDio({
  required TokenStorage tokenStorage,
  AuthSessionNotifier? sessionNotifier,
  String baseUrl = ApiConfig.baseUrl,
}) {
  final options = BaseOptions(
    baseUrl: baseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 25),
    headers: const {'Content-Type': 'application/json'},
  );

  final mainDio = Dio(options);
  final refreshDio = Dio(options);

  mainDio.interceptors.add(
    AuthInterceptor(
      tokenStorage: tokenStorage,
      refreshDio: refreshDio,
      mainDio: mainDio,
      onSessionExpired: () => sessionNotifier?.onSessionExpired?.call(),
    ),
  );

  return mainDio;
}

final dioProvider = Provider<Dio>((ref) {
  final tokenStorage = ref.watch(tokenStorageProvider);
  final sessionNotifier = ref.watch(authSessionNotifierProvider);
  return createApiDio(
    tokenStorage: tokenStorage,
    sessionNotifier: sessionNotifier,
  );
});

String extractApiErrorMessage(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      final message = data['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message;
      }
      if (message is List && message.isNotEmpty) {
        return message.map((e) => e.toString()).join(', ');
      }
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.connectionError) {
      return 'Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.';
    }
    if (error.response?.statusCode == 401) {
      return 'Sesi berakhir atau kredensial tidak valid.';
    }
    return error.message ?? 'Terjadi kesalahan jaringan.';
  }
  return error.toString();
}
