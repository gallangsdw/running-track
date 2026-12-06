import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/token_storage.dart';
import '../data/auth_repository.dart';
import '../domain/auth_models.dart';

enum AuthStatus { loading, unauthenticated, authenticated }

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.needsOnboarding = false,
    this.intervalsConnected = false,
  });

  final AuthStatus status;
  final AuthUser? user;
  final bool needsOnboarding;
  final bool intervalsConnected;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    bool? needsOnboarding,
    bool? intervalsConnected,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      needsOnboarding: needsOnboarding ?? this.needsOnboarding,
      intervalsConnected: intervalsConnected ?? this.intervalsConnected,
    );
  }
}

class AuthController extends StateNotifier<AuthState> {
  AuthController({
    required this.repository,
    required this.tokenStorage,
    required this.sessionNotifier,
    bool autoInit = true,
  }) : super(const AuthState(status: AuthStatus.loading)) {
    sessionNotifier.onSessionExpired = handleSessionExpired;
    if (autoInit) {
      init();
    }
  }

  final AuthRepository repository;
  final TokenStorage tokenStorage;
  final AuthSessionNotifier sessionNotifier;

  final ValueNotifier<int> routerRefreshNotifier = ValueNotifier<int>(0);

  void _notifyRouter() {
    routerRefreshNotifier.value++;
  }

  Future<void> init() async {
    final accessToken = await tokenStorage.readAccessToken();
    final refreshToken = await tokenStorage.readRefreshToken();

    if ((accessToken == null || accessToken.isEmpty) &&
        (refreshToken == null || refreshToken.isEmpty)) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      _notifyRouter();
      return;
    }

    AuthUser? cachedUser;
    final userJson = await tokenStorage.readUserJson();
    if (userJson != null && userJson.isNotEmpty) {
      try {
        cachedUser = AuthUser.fromJson(
          jsonDecode(userJson) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    final onboardingDone = await tokenStorage.readOnboardingCompleted();
    state = AuthState(
      status: AuthStatus.authenticated,
      user: cachedUser,
      needsOnboarding: !onboardingDone,
      intervalsConnected: onboardingDone,
    );
    _notifyRouter();

    // Sinkronkan profil & status koneksi secara senyap di latar belakang.
    await refreshSessionInfo();
  }

  Future<void> refreshSessionInfo() async {
    if (state.status != AuthStatus.authenticated) return;
    try {
      final results = await Future.wait([
        repository.getMe(),
        repository.getIntegrationStatus(),
      ]);
      final user = results[0] as AuthUser;
      final integration = results[1] as IntegrationStatusInfo;
      final onboardingDone = await tokenStorage.readOnboardingCompleted();

      if (integration.connected && !onboardingDone) {
        await tokenStorage.setOnboardingCompleted(true);
      }

      state = state.copyWith(
        user: user,
        intervalsConnected: integration.connected,
        needsOnboarding: !(onboardingDone || integration.connected),
      );
      _notifyRouter();
    } catch (_) {
      // Offline atau token akan di-handle AuthInterceptor bila 401.
    }
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    final result = await repository.login(email: email, password: password);
    var connected = false;
    try {
      final status = await repository.getIntegrationStatus();
      connected = status.connected;
    } catch (_) {}

    if (connected) {
      await tokenStorage.setOnboardingCompleted(true);
    }

    final onboardingDone = await tokenStorage.readOnboardingCompleted();
    state = AuthState(
      status: AuthStatus.authenticated,
      user: result.user,
      intervalsConnected: connected,
      needsOnboarding: !(connected || onboardingDone),
    );
    _notifyRouter();
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final result = await repository.register(
      name: name,
      email: email,
      password: password,
    );
    await tokenStorage.setOnboardingCompleted(false);
    state = AuthState(
      status: AuthStatus.authenticated,
      user: result.user,
      intervalsConnected: false,
      needsOnboarding: true,
    );
    _notifyRouter();
  }

  Future<void> markIntervalsConnected() async {
    state = state.copyWith(intervalsConnected: true);
    _notifyRouter();
  }

  Future<void> completeOnboarding() async {
    await tokenStorage.setOnboardingCompleted(true);
    state = state.copyWith(needsOnboarding: false);
    _notifyRouter();
  }

  Future<void> logout() async {
    await repository.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
    _notifyRouter();
  }

  void handleSessionExpired() {
    state = const AuthState(status: AuthStatus.unauthenticated);
    _notifyRouter();
  }

  @override
  void dispose() {
    routerRefreshNotifier.dispose();
    super.dispose();
  }
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(
    repository: ref.watch(authRepositoryProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
    sessionNotifier: ref.watch(authSessionNotifierProvider),
  );
});
