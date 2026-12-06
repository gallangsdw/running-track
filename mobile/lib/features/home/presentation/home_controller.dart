import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../data/home_repository.dart';
import '../domain/home_models.dart';

class HomeState {
  const HomeState({
    this.summary,
    this.activities = const [],
    this.totalActivities = 0,
    this.isInitialLoading = true,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.isResolvingMissed = false,
    this.isOffline = false,
    this.errorMessage,
  });

  final HomeSummary? summary;
  final List<ActivitySummaryItem> activities;
  final int totalActivities;
  final bool isInitialLoading;
  final bool isRefreshing;
  final bool isLoadingMore;
  final bool isResolvingMissed;
  final bool isOffline;
  final String? errorMessage;

  bool get hasMore => activities.length < totalActivities;

  HomeState copyWith({
    HomeSummary? summary,
    List<ActivitySummaryItem>? activities,
    int? totalActivities,
    bool? isInitialLoading,
    bool? isRefreshing,
    bool? isLoadingMore,
    bool? isResolvingMissed,
    bool? isOffline,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HomeState(
      summary: summary ?? this.summary,
      activities: activities ?? this.activities,
      totalActivities: totalActivities ?? this.totalActivities,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isResolvingMissed: isResolvingMissed ?? this.isResolvingMissed,
      isOffline: isOffline ?? this.isOffline,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class HomeController extends StateNotifier<HomeState> {
  HomeController({
    required this.repository,
    bool autoLoad = true,
  }) : super(const HomeState()) {
    if (autoLoad) {
      loadInitial();
    }
  }

  final HomeRepository repository;
  static const int _pageSize = 20;
  static const Duration _autoSyncCooldown = Duration(minutes: 5);
  DateTime? _lastAutoSyncAt;

  bool _canAutoSyncNow() {
    final connected = state.summary?.syncStatus.intervalsConnected ?? false;
    if (!connected) return false;
    final last = _lastAutoSyncAt;
    if (last == null) return true;
    return DateTime.now().difference(last) >= _autoSyncCooldown;
  }

  Future<void> loadInitial() async {
    final cachedSummary = await repository.loadCachedSummary();
    final cachedActivities = await repository.loadCachedActivities(limit: 30);

    if (!mounted) return;

    if (cachedSummary != null || cachedActivities.isNotEmpty) {
      final initialList = cachedActivities.isNotEmpty
          ? cachedActivities
          : (cachedSummary?.recentActivities ?? const <ActivitySummaryItem>[]);
      state = state.copyWith(
        summary: cachedSummary,
        activities: initialList,
        totalActivities: initialList.length,
        isInitialLoading: false,
      );
    }

    await refresh(triggerSync: _canAutoSyncNow());
  }

  Future<void> onAppResumed() async {
    await refresh(triggerSync: _canAutoSyncNow());
  }

  Future<void> refresh({bool triggerSync = true}) async {
    if (state.isRefreshing) return;
    state = state.copyWith(isRefreshing: true, clearError: true);

    try {
      if (triggerSync && (state.summary?.syncStatus.intervalsConnected ?? false)) {
        _lastAutoSyncAt = DateTime.now();
        try {
          await repository.triggerDeltaSync();
        } catch (_) {
          // Jangan gagalkan render Beranda jika sync delta timeout/offline.
        }
      }

      final results = await Future.wait([
        repository.fetchFreshSummary(),
        repository.fetchActivitiesPage(offset: 0, limit: _pageSize),
      ]);

      if (!mounted) return;
      final freshSummary = results[0] as HomeSummary;
      final page = results[1] as PaginatedActivitiesResult;

      state = state.copyWith(
        summary: freshSummary,
        activities: page.items.isNotEmpty ? page.items : freshSummary.recentActivities,
        totalActivities: page.total,
        isInitialLoading: false,
        isRefreshing: false,
        isOffline: false,
        clearError: true,
      );
    } catch (error) {
      if (!mounted) return;
      final hasCached = state.summary != null || state.activities.isNotEmpty;
      state = state.copyWith(
        isInitialLoading: false,
        isRefreshing: false,
        isOffline: hasCached,
        errorMessage: hasCached ? null : extractApiErrorMessage(error),
      );
    }
  }

  Future<void> resolveMissedSession(String sessionId, String action) async {
    if (state.isResolvingMissed) return;
    state = state.copyWith(isResolvingMissed: true);
    try {
      await repository.resolveMissedSession(sessionId, action: action);
      await refresh(triggerSync: false);
    } finally {
      if (mounted) {
        state = state.copyWith(isResolvingMissed: false);
      }
    }
  }

  Future<void> syncForMissedSession() async {
    if (state.isResolvingMissed) return;
    state = state.copyWith(isResolvingMissed: true);
    try {
      _lastAutoSyncAt = DateTime.now();
      await refresh(triggerSync: true);
    } finally {
      if (mounted) {
        state = state.copyWith(isResolvingMissed: false);
      }
    }
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore) return;
    state = state.copyWith(isLoadingMore: true);

    try {
      final page = await repository.fetchActivitiesPage(
        offset: state.activities.length,
        limit: _pageSize,
      );
      if (!mounted) return;

      final existingIds = state.activities.map((a) => a.id).toSet();
      final nextItems = [
        ...state.activities,
        ...page.items.where((a) => !existingIds.contains(a.id)),
      ];

      state = state.copyWith(
        activities: nextItems,
        totalActivities: page.total,
        isLoadingMore: false,
        isOffline: false,
      );
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(isLoadingMore: false);
    }
  }
}

final homeControllerProvider =
    StateNotifierProvider<HomeController, HomeState>((ref) {
  return HomeController(repository: ref.watch(homeRepositoryProvider));
});
