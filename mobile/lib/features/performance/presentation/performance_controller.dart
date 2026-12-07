import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../data/performance_repository.dart';
import '../domain/performance_models.dart';

class PerformanceState {
  const PerformanceState({
    this.range = '3m',
    this.overview,
    this.personalBests = const [],
    this.isInitialLoading = true,
    this.isRefreshing = false,
    this.isOffline = false,
    this.errorMessage,
  });

  final String range;
  final PerformanceOverview? overview;
  final List<PersonalBestItem> personalBests;
  final bool isInitialLoading;
  final bool isRefreshing;
  final bool isOffline;
  final String? errorMessage;

  PerformanceState copyWith({
    String? range,
    PerformanceOverview? overview,
    List<PersonalBestItem>? personalBests,
    bool? isInitialLoading,
    bool? isRefreshing,
    bool? isOffline,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PerformanceState(
      range: range ?? this.range,
      overview: overview ?? this.overview,
      personalBests: personalBests ?? this.personalBests,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isOffline: isOffline ?? this.isOffline,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class PerformanceController extends StateNotifier<PerformanceState> {
  PerformanceController({
    required this.repository,
    bool autoLoad = true,
  }) : super(const PerformanceState()) {
    if (autoLoad) {
      loadInitial();
    }
  }

  final PerformanceRepository repository;

  Future<void> loadInitial() async {
    final cachedOverview = await repository.loadCachedOverview(state.range);
    final cachedPbs = await repository.loadCachedPersonalBests();
    if (!mounted) return;

    if (cachedOverview != null || cachedPbs.isNotEmpty) {
      state = state.copyWith(
        overview: cachedOverview,
        personalBests: cachedPbs,
        isInitialLoading: false,
      );
    }

    await refresh();
  }

  Future<void> setRange(String nextRange) async {
    if (nextRange == state.range && state.overview != null) return;
    state = state.copyWith(range: nextRange, clearError: true);

    final cachedOverview = await repository.loadCachedOverview(nextRange);
    if (!mounted) return;
    if (cachedOverview != null) {
      state = state.copyWith(overview: cachedOverview, isInitialLoading: false);
    }

    await refresh();
  }

  Future<void> refresh() async {
    if (state.isRefreshing) return;
    state = state.copyWith(isRefreshing: true, clearError: true);
    final activeRange = state.range;

    try {
      final results = await Future.wait([
        repository.fetchOverview(activeRange),
        repository.fetchPersonalBests(),
      ]);
      if (!mounted) return;
      state = state.copyWith(
        overview: results[0] as PerformanceOverview,
        personalBests: results[1] as List<PersonalBestItem>,
        isInitialLoading: false,
        isRefreshing: false,
        isOffline: false,
        clearError: true,
      );
    } catch (error) {
      if (!mounted) return;
      final hasCached =
          state.overview != null || state.personalBests.isNotEmpty;
      state = state.copyWith(
        isInitialLoading: false,
        isRefreshing: false,
        isOffline: hasCached,
        errorMessage: extractApiErrorMessage(error),
      );
    }
  }
}

final performanceControllerProvider =
    StateNotifierProvider<PerformanceController, PerformanceState>((ref) {
  return PerformanceController(
    repository: ref.watch(performanceRepositoryProvider),
  );
});
