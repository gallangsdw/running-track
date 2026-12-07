import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../activity_detail/domain/activity_detail_models.dart';
import '../../home/presentation/home_controller.dart';
import '../../onboarding/data/onboarding_repository.dart';
import '../../performance/presentation/performance_controller.dart';
import '../data/profile_repository.dart';
import '../domain/profile_models.dart';

class ProfileState {
  const ProfileState({
    this.settings,
    this.resolvedZones,
    this.integrationStatus,
    this.gears = const [],
    this.recalcJob,
    this.isInitialLoading = true,
    this.isRefreshing = false,
    this.isSyncing = false,
    this.isOffline = false,
    this.errorMessage,
  });

  final ProfileSettingsModel? settings;
  final ZoneBoundaries? resolvedZones;
  final IntegrationStatusModel? integrationStatus;
  final List<GearItem> gears;
  final SyncJobStatus? recalcJob;
  final bool isInitialLoading;
  final bool isRefreshing;
  final bool isSyncing;
  final bool isOffline;
  final String? errorMessage;

  ProfileState copyWith({
    ProfileSettingsModel? settings,
    ZoneBoundaries? resolvedZones,
    IntegrationStatusModel? integrationStatus,
    List<GearItem>? gears,
    SyncJobStatus? recalcJob,
    bool clearRecalcJob = false,
    bool? isInitialLoading,
    bool? isRefreshing,
    bool? isSyncing,
    bool? isOffline,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ProfileState(
      settings: settings ?? this.settings,
      resolvedZones: resolvedZones ?? this.resolvedZones,
      integrationStatus: integrationStatus ?? this.integrationStatus,
      gears: gears ?? this.gears,
      recalcJob: clearRecalcJob ? null : (recalcJob ?? this.recalcJob),
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isSyncing: isSyncing ?? this.isSyncing,
      isOffline: isOffline ?? this.isOffline,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class ProfileController extends StateNotifier<ProfileState> {
  ProfileController({
    required this.repository,
    this.onThemeLoaded,
    this.onRecalculationDone,
    this.onHomePrefsChanged,
    bool autoLoad = true,
  }) : super(const ProfileState()) {
    if (autoLoad) {
      loadInitial();
    }
  }

  final ProfileRepository repository;
  final void Function(ThemeMode mode)? onThemeLoaded;
  final Future<void> Function()? onRecalculationDone;
  final Future<void> Function()? onHomePrefsChanged;
  Timer? _pollTimer;

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> loadInitial() async {
    final cachedSettings = await repository.loadCachedSettings();
    final cachedIntegration = await repository.loadCachedIntegrationStatus();
    final cachedGears = await repository.loadCachedGears();
    if (!mounted) return;

    if (cachedSettings != null ||
        cachedIntegration != null ||
        cachedGears.isNotEmpty) {
      if (cachedSettings != null) {
        onThemeLoaded?.call(
          cachedSettings.settings.theme == 'light'
              ? ThemeMode.light
              : ThemeMode.dark,
        );
      }
      state = state.copyWith(
        settings: cachedSettings?.settings,
        resolvedZones: cachedSettings?.resolvedZones,
        integrationStatus: cachedIntegration,
        gears: cachedGears,
        isInitialLoading: false,
      );
    }

    await refresh();
  }

  Future<void> refresh() async {
    if (state.isRefreshing) return;
    state = state.copyWith(isRefreshing: true, clearError: true);
    try {
      final results = await Future.wait([
        repository.fetchSettings(),
        repository.fetchIntegrationStatus(),
        repository.fetchGears(),
      ]);
      if (!mounted) return;
      final settingsResp = results[0] as ProfileSettingsResponse;
      final integration = results[1] as IntegrationStatusModel;
      final gears = results[2] as List<GearItem>;

      onThemeLoaded?.call(
        settingsResp.settings.theme == 'light'
            ? ThemeMode.light
            : ThemeMode.dark,
      );

      state = state.copyWith(
        settings: settingsResp.settings,
        resolvedZones: settingsResp.resolvedZones,
        integrationStatus: integration,
        gears: gears,
        isInitialLoading: false,
        isRefreshing: false,
        isOffline: false,
        clearError: true,
      );
    } catch (error) {
      if (!mounted) return;
      final hasCached =
          state.settings != null || state.integrationStatus != null;
      state = state.copyWith(
        isInitialLoading: false,
        isRefreshing: false,
        isOffline: hasCached,
        errorMessage: extractApiErrorMessage(error),
      );
    }
  }

  Future<bool> updateSettings(Map<String, dynamic> payload) async {
    try {
      final resp = await repository.updateSettings(payload);
      if (!mounted) return true;
      onThemeLoaded?.call(
        resp.settings.theme == 'light' ? ThemeMode.light : ThemeMode.dark,
      );
      state = state.copyWith(
        settings: resp.settings,
        resolvedZones: resp.resolvedZones,
        clearError: true,
      );

      if (payload.containsKey('homeTilePrefs')) {
        await onHomePrefsChanged?.call();
      }
      if (resp.recalculationJobId != null) {
        _startPollingRecalculation(resp.recalculationJobId!);
      }
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(errorMessage: extractApiErrorMessage(error));
      return false;
    }
  }

  void _startPollingRecalculation(String jobId) {
    _pollTimer?.cancel();
    state = state.copyWith(
      recalcJob: SyncJobStatus(
        id: jobId,
        status: 'running',
        totalItems: 0,
        processedItems: 0,
      ),
    );
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (timer) async {
      try {
        final status = await repository.getSyncJob(jobId);
        if (!mounted) {
          timer.cancel();
          return;
        }
        state = state.copyWith(recalcJob: status);
        if (status.isTerminal) {
          timer.cancel();
          await onRecalculationDone?.call();
        }
      } catch (_) {
        timer.cancel();
      }
    });
  }

  Future<bool> triggerManualSync() async {
    if (state.isSyncing) return false;
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      await repository.triggerSync();
      final status = await repository.fetchIntegrationStatus();
      if (!mounted) return true;
      state = state.copyWith(
        integrationStatus: status,
        isSyncing: false,
        isOffline: false,
      );
      await onRecalculationDone?.call();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isSyncing: false,
        errorMessage: extractApiErrorMessage(error),
      );
      return false;
    }
  }

  Future<void> refreshGears() async {
    try {
      final gears = await repository.fetchGears();
      if (!mounted) return;
      state = state.copyWith(gears: gears);
    } catch (_) {}
  }

  Future<bool> createGear(Map<String, dynamic> payload) async {
    try {
      await repository.createGear(payload);
      await refreshGears();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(errorMessage: extractApiErrorMessage(error));
      return false;
    }
  }

  Future<bool> updateGear(
    String gearId,
    Map<String, dynamic> payload,
  ) async {
    try {
      await repository.updateGear(gearId, payload);
      await refreshGears();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(errorMessage: extractApiErrorMessage(error));
      return false;
    }
  }

  Future<bool> deleteGear(String gearId) async {
    try {
      await repository.deleteGear(gearId);
      await refreshGears();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(errorMessage: extractApiErrorMessage(error));
      return false;
    }
  }
}

final profileControllerProvider =
    StateNotifierProvider<ProfileController, ProfileState>((ref) {
  return ProfileController(
    repository: ref.watch(profileRepositoryProvider),
    onThemeLoaded: (mode) {
      ref.read(themeModeProvider.notifier).state = mode;
    },
    onRecalculationDone: () async {
      await Future.wait([
        ref.read(homeControllerProvider.notifier).refresh(triggerSync: false),
        ref.read(performanceControllerProvider.notifier).refresh(),
      ]);
    },
    onHomePrefsChanged: () =>
        ref.read(homeControllerProvider.notifier).refresh(triggerSync: false),
  );
});
