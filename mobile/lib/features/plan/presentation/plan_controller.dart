import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../../home/presentation/home_controller.dart';
import '../data/plan_repository.dart';
import '../domain/plan_models.dart';

class PlanState {
  const PlanState({
    this.plan,
    this.isInitialLoading = true,
    this.isRefreshing = false,
    this.isMutating = false,
    this.isOffline = false,
    this.errorMessage,
  });

  final CurrentPlanData? plan;
  final bool isInitialLoading;
  final bool isRefreshing;
  final bool isMutating;
  final bool isOffline;
  final String? errorMessage;

  PlanState copyWith({
    CurrentPlanData? plan,
    bool? isInitialLoading,
    bool? isRefreshing,
    bool? isMutating,
    bool? isOffline,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PlanState(
      plan: plan ?? this.plan,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isMutating: isMutating ?? this.isMutating,
      isOffline: isOffline ?? this.isOffline,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class PlanController extends StateNotifier<PlanState> {
  PlanController({
    required this.repository,
    this.onMutated,
    bool autoLoad = true,
  }) : super(const PlanState()) {
    if (autoLoad) {
      loadInitial();
    }
  }

  final PlanRepository repository;
  final Future<void> Function()? onMutated;

  Future<void> loadInitial() async {
    final cached = await repository.loadCachedCurrentPlan();
    if (!mounted) return;
    if (cached != null) {
      state = state.copyWith(plan: cached, isInitialLoading: false);
    }
    await refresh();
  }

  Future<void> refresh() async {
    if (state.isRefreshing) return;
    state = state.copyWith(isRefreshing: true, clearError: true);
    try {
      final fresh = await repository.fetchCurrentPlan();
      if (!mounted) return;
      state = state.copyWith(
        plan: fresh,
        isInitialLoading: false,
        isRefreshing: false,
        isOffline: false,
        clearError: true,
      );
    } catch (error) {
      if (!mounted) return;
      state = state.copyWith(
        isInitialLoading: false,
        isRefreshing: false,
        isOffline: state.plan != null,
        errorMessage: extractApiErrorMessage(error),
      );
    }
  }

  Future<bool> resolveMissedSession(String sessionId, String action) async {
    if (state.isMutating) return false;
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await repository.resolveMissedSession(sessionId, action);
      final fresh = await repository.fetchCurrentPlan();
      if (!mounted) return true;
      state = state.copyWith(
        plan: fresh,
        isMutating: false,
        isOffline: false,
        clearError: true,
      );
      await onMutated?.call();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: extractApiErrorMessage(error),
      );
      return false;
    }
  }

  Future<bool> undoLatestRevision() async {
    final revId = state.plan?.latestUndoableRevisionId;
    if (revId == null || state.isMutating) return false;
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await repository.undoRevision(revId);
      final fresh = await repository.fetchCurrentPlan();
      if (!mounted) return true;
      state = state.copyWith(
        plan: fresh,
        isMutating: false,
        isOffline: false,
        clearError: true,
      );
      await onMutated?.call();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: extractApiErrorMessage(error),
      );
      return false;
    }
  }

  Future<bool> startPause({
    required String reason,
    String? plannedEndDate,
  }) async {
    if (state.isMutating) return false;
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await repository.startPause(
        reason: reason,
        plannedEndDate: plannedEndDate,
      );
      final fresh = await repository.fetchCurrentPlan();
      if (!mounted) return true;
      state = state.copyWith(
        plan: fresh,
        isMutating: false,
        isOffline: false,
        clearError: true,
      );
      await onMutated?.call();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: extractApiErrorMessage(error),
      );
      return false;
    }
  }

  Future<bool> endPause() async {
    if (state.isMutating) return false;
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await repository.endPause();
      final fresh = await repository.fetchCurrentPlan();
      if (!mounted) return true;
      state = state.copyWith(
        plan: fresh,
        isMutating: false,
        isOffline: false,
        clearError: true,
      );
      await onMutated?.call();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: extractApiErrorMessage(error),
      );
      return false;
    }
  }

  Future<bool> cancelCurrentPlan() async {
    if (state.isMutating) return false;
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await repository.cancelCurrentPlan();
      final fresh = await repository.fetchCurrentPlan();
      if (!mounted) return true;
      state = state.copyWith(
        plan: fresh,
        isMutating: false,
        isOffline: false,
        clearError: true,
      );
      await onMutated?.call();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: extractApiErrorMessage(error),
      );
      return false;
    }
  }

  Future<bool> updateWeeklyTargetDistanceM(int? meters) async {
    if (state.isMutating) return false;
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await repository.updateWeeklyTargetDistanceM(meters);
      if (!mounted) return true;
      state = state.copyWith(isMutating: false, clearError: true);
      await onMutated?.call();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: extractApiErrorMessage(error),
      );
      return false;
    }
  }
}

final planControllerProvider =
    StateNotifierProvider<PlanController, PlanState>((ref) {
  return PlanController(
    repository: ref.watch(planRepositoryProvider),
    onMutated: () =>
        ref.read(homeControllerProvider.notifier).refresh(triggerSync: false),
  );
});
