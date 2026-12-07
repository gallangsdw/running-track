import '../../activity_detail/domain/activity_detail_models.dart';
import '../../onboarding/data/onboarding_repository.dart';

class HomeTilePrefs {
  const HomeTilePrefs({
    this.visibleTiles = defaultOrder,
    this.order = defaultOrder,
  });

  static const defaultOrder = [
    'recovery_hours',
    'readiness',
    'training_load',
    'sleep_score',
  ];

  final List<String> visibleTiles;
  final List<String> order;

  factory HomeTilePrefs.fromJson(Map<String, dynamic> json) {
    final rawVisible = json['visibleTiles'] as List<dynamic>?;
    final rawOrder = json['order'] as List<dynamic>?;
    final visible = rawVisible?.map((e) => e.toString()).toList() ??
        List<String>.from(defaultOrder);
    final ordered = rawOrder?.map((e) => e.toString()).toList() ??
        List<String>.from(defaultOrder);

    // Pastikan semua key default tetap tersedia di urutan jika ada yang tertinggal.
    for (final k in defaultOrder) {
      if (!ordered.contains(k)) {
        ordered.add(k);
      }
    }

    return HomeTilePrefs(
      visibleTiles: visible.isEmpty ? List<String>.from(defaultOrder) : visible,
      order: ordered,
    );
  }

  Map<String, dynamic> toJson() => {
        'visibleTiles': visibleTiles,
        'order': order,
      };
}

class ProfileSettingsModel {
  const ProfileSettingsModel({
    required this.userId,
    required this.zoneModel,
    this.thresholdPaceSec,
    this.lthr,
    this.hrMax,
    this.vdot,
    this.targetRaceDistanceM,
    this.targetRaceTimeSec,
    this.weeklyTargetDistanceM,
    this.theme = 'dark',
    this.homeTilePrefs,
  });

  final String userId;
  final String zoneModel;
  final int? thresholdPaceSec;
  final int? lthr;
  final int? hrMax;
  final double? vdot;
  final int? targetRaceDistanceM;
  final int? targetRaceTimeSec;
  final int? weeklyTargetDistanceM;
  final String theme;
  final HomeTilePrefs? homeTilePrefs;

  String get zoneModelLabel {
    switch (zoneModel) {
      case 'hr_zones':
        return 'HR Zones (% LTHR)';
      case 'threshold_pace':
        return '% Threshold Pace';
      case 'daniels_vdot':
        return 'Daniels / VDOT';
      case 'event_based':
        return 'Berbasis Event';
      default:
        return zoneModel;
    }
  }

  factory ProfileSettingsModel.fromJson(Map<String, dynamic> json) {
    final rawPrefs = json['homeTilePrefs'] as Map<String, dynamic>?;
    return ProfileSettingsModel(
      userId: (json['userId'] as String?) ?? '',
      zoneModel: (json['zoneModel'] as String?) ?? 'hr_zones',
      thresholdPaceSec: (json['thresholdPaceSec'] as num?)?.round(),
      lthr: (json['lthr'] as num?)?.round(),
      hrMax: (json['hrMax'] as num?)?.round(),
      vdot: (json['vdot'] as num?)?.toDouble(),
      targetRaceDistanceM: (json['targetRaceDistanceM'] as num?)?.round(),
      targetRaceTimeSec: (json['targetRaceTimeSec'] as num?)?.round(),
      weeklyTargetDistanceM: (json['weeklyTargetDistanceM'] as num?)?.round(),
      theme: (json['theme'] as String?) ?? 'dark',
      homeTilePrefs:
          rawPrefs != null ? HomeTilePrefs.fromJson(rawPrefs) : null,
    );
  }
}

class ProfileSettingsResponse {
  const ProfileSettingsResponse({
    required this.settings,
    this.resolvedZones,
    this.recalculationJobId,
  });

  final ProfileSettingsModel settings;
  final ZoneBoundaries? resolvedZones;
  final String? recalculationJobId;

  factory ProfileSettingsResponse.fromJson(Map<String, dynamic> json) {
    final rawZones = json['resolvedZones'] as Map<String, dynamic>?;
    return ProfileSettingsResponse(
      settings: ProfileSettingsModel.fromJson(
        (json['settings'] as Map<String, dynamic>?) ?? const {},
      ),
      resolvedZones:
          rawZones != null ? ZoneBoundaries.fromJson(rawZones) : null,
      recalculationJobId: json['recalculationJobId'] as String?,
    );
  }
}

class IntegrationStatusModel {
  const IntegrationStatusModel({
    required this.connected,
    this.athleteId,
    this.status,
    this.lastSyncAt,
    this.latestSyncJob,
  });

  final bool connected;
  final String? athleteId;
  final String? status;
  final DateTime? lastSyncAt;
  final SyncJobStatus? latestSyncJob;

  factory IntegrationStatusModel.fromJson(Map<String, dynamic> json) {
    final rawJob = json['latestSyncJob'] as Map<String, dynamic>?;
    return IntegrationStatusModel(
      connected: json['connected'] == true,
      athleteId: json['athleteId'] as String?,
      status: json['status'] as String?,
      lastSyncAt: json['lastSyncAt'] != null
          ? DateTime.tryParse(json['lastSyncAt'].toString())
          : null,
      latestSyncJob: rawJob != null ? SyncJobStatus.fromJson(rawJob) : null,
    );
  }
}

class GearItem {
  const GearItem({
    required this.id,
    required this.type,
    required this.name,
    this.brand,
    required this.totalDistanceM,
    this.maxDistanceM,
    this.sessionTags = const [],
    this.isDefault = false,
    this.isRetired = false,
  });

  final String id;
  final String type; // shoe | apparel
  final String name;
  final String? brand;
  final int totalDistanceM;
  final int? maxDistanceM;
  final List<String> sessionTags;
  final bool isDefault;
  final bool isRetired;

  bool get isShoe => type == 'shoe';

  double? get odometerProgress {
    final maxD = maxDistanceM;
    if (maxD == null || maxD <= 0) return null;
    return (totalDistanceM / maxD).clamp(0.0, 1.0);
  }

  factory GearItem.fromJson(Map<String, dynamic> json) {
    final rawTags = json['sessionTags'] as List<dynamic>? ?? const [];
    return GearItem(
      id: (json['id'] as String?) ?? '',
      type: (json['type'] as String?) ?? 'shoe',
      name: (json['name'] as String?) ?? '',
      brand: json['brand'] as String?,
      totalDistanceM: (json['totalDistanceM'] as num?)?.round() ?? 0,
      maxDistanceM: (json['maxDistanceM'] as num?)?.round(),
      sessionTags: rawTags.map((e) => e.toString()).toList(),
      isDefault: json['isDefault'] == true,
      isRetired: json['isRetired'] == true,
    );
  }
}
