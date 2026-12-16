import '../../home/domain/home_models.dart';

class ZoneSeconds {
  const ZoneSeconds({
    required this.z1,
    required this.z2,
    required this.z3,
    required this.z4,
    required this.z5,
    this.z5a,
    this.z5b,
    this.z5c,
  });

  final int z1;
  final int z2;
  final int z3;
  final int z4;
  final int z5;
  final int? z5a;
  final int? z5b;
  final int? z5c;

  int get total => z1 + z2 + z3 + z4 + z5;

  List<int> get asList => [z1, z2, z3, z4, z5];

  int secondsFor(String key) {
    switch (key.toLowerCase()) {
      case 'z1':
        return z1;
      case 'z2':
        return z2;
      case 'z3':
        return z3;
      case 'z4':
        return z4;
      case 'z5':
        return z5;
      case 'z5a':
        return z5a ?? 0;
      case 'z5b':
        return z5b ?? 0;
      case 'z5c':
        return z5c ?? 0;
      default:
        return 0;
    }
  }

  factory ZoneSeconds.fromJson(Map<String, dynamic> json) {
    return ZoneSeconds(
      z1: (json['z1'] as num?)?.round() ?? 0,
      z2: (json['z2'] as num?)?.round() ?? 0,
      z3: (json['z3'] as num?)?.round() ?? 0,
      z4: (json['z4'] as num?)?.round() ?? 0,
      z5: (json['z5'] as num?)?.round() ?? 0,
      z5a: (json['z5a'] as num?)?.round(),
      z5b: (json['z5b'] as num?)?.round(),
      z5c: (json['z5c'] as num?)?.round(),
    );
  }
}

class ActivityLap {
  const ActivityLap({
    required this.id,
    required this.lapIndex,
    required this.distanceM,
    required this.durationSec,
    this.avgPaceSec,
    this.avgHr,
    this.elevGainM,
    this.avgCadence,
  });

  final String id;
  final int lapIndex;
  final int distanceM;
  final int durationSec;
  final int? avgPaceSec;
  final int? avgHr;
  final int? elevGainM;
  final int? avgCadence;

  factory ActivityLap.fromJson(Map<String, dynamic> json) {
    return ActivityLap(
      id: (json['id'] as String?) ?? '',
      lapIndex: (json['lapIndex'] as num?)?.round() ?? 1,
      distanceM: (json['distanceM'] as num?)?.round() ?? 0,
      durationSec: (json['durationSec'] as num?)?.round() ?? 0,
      avgPaceSec: (json['avgPaceSec'] as num?)?.round(),
      avgHr: (json['avgHr'] as num?)?.round(),
      elevGainM: (json['elevGainM'] as num?)?.round(),
      avgCadence: (json['avgCadence'] as num?)?.round(),
    );
  }
}

class GearOption {
  const GearOption({
    required this.id,
    required this.type,
    required this.name,
    this.brand,
    required this.totalDistanceM,
    this.maxDistanceM,
    this.isDefault = false,
    this.isRetired = false,
  });

  final String id;
  final String type;
  final String name;
  final String? brand;
  final int totalDistanceM;
  final int? maxDistanceM;
  final bool isDefault;
  final bool isRetired;

  factory GearOption.fromJson(Map<String, dynamic> json) {
    return GearOption(
      id: (json['id'] as String?) ?? '',
      type: (json['type'] as String?) ?? 'shoe',
      name: (json['name'] as String?) ?? '',
      brand: json['brand'] as String?,
      totalDistanceM: (json['totalDistanceM'] as num?)?.round() ?? 0,
      maxDistanceM: (json['maxDistanceM'] as num?)?.round(),
      isDefault: json['isDefault'] == true,
      isRetired: json['isRetired'] == true,
    );
  }
}

class PlannedSessionSummary {
  const PlannedSessionSummary({
    required this.id,
    required this.title,
    required this.sessionType,
    this.targetDistanceM,
    this.targetDurationSec,
    this.targetPaceMinSec,
    this.targetPaceMaxSec,
    this.targetHrMin,
    this.targetHrMax,
  });

  final String id;
  final String title;
  final String sessionType;
  final int? targetDistanceM;
  final int? targetDurationSec;
  final int? targetPaceMinSec;
  final int? targetPaceMaxSec;
  final int? targetHrMin;
  final int? targetHrMax;

  factory PlannedSessionSummary.fromJson(Map<String, dynamic> json) {
    return PlannedSessionSummary(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Sesi Rencana',
      sessionType: (json['sessionType'] as String?) ?? 'easy',
      targetDistanceM: (json['targetDistanceM'] as num?)?.round(),
      targetDurationSec: (json['targetDurationSec'] as num?)?.round(),
      targetPaceMinSec: (json['targetPaceMinSec'] as num?)?.round(),
      targetPaceMaxSec: (json['targetPaceMaxSec'] as num?)?.round(),
      targetHrMin: (json['targetHrMin'] as num?)?.round(),
      targetHrMax: (json['targetHrMax'] as num?)?.round(),
    );
  }
}

class NextPlannedSession {
  const NextPlannedSession({
    required this.id,
    required this.scheduledDate,
    required this.title,
    required this.sessionType,
    this.targetDistanceM,
    this.targetDurationSec,
  });

  final String id;
  final String scheduledDate;
  final String title;
  final String sessionType;
  final int? targetDistanceM;
  final int? targetDurationSec;

  factory NextPlannedSession.fromJson(Map<String, dynamic> json) {
    return NextPlannedSession(
      id: (json['id'] as String?) ?? '',
      scheduledDate: (json['scheduledDate'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Sesi Berikutnya',
      sessionType: (json['sessionType'] as String?) ?? 'easy',
      targetDistanceM: (json['targetDistanceM'] as num?)?.round(),
      targetDurationSec: (json['targetDurationSec'] as num?)?.round(),
    );
  }
}

class HrZoneBoundary {
  const HrZoneBoundary({
    required this.zone,
    required this.label,
    required this.minHr,
    this.maxHr,
  });

  final String zone;
  final String label;
  final int minHr;
  final int? maxHr;

  factory HrZoneBoundary.fromJson(Map<String, dynamic> json) {
    return HrZoneBoundary(
      zone: (json['zone'] as String?)?.toLowerCase() ?? '',
      label: (json['label'] as String?) ?? '',
      minHr: (json['minHr'] as num?)?.round() ?? 0,
      maxHr: (json['maxHr'] as num?)?.round(),
    );
  }
}

class PaceZoneBoundary {
  const PaceZoneBoundary({
    required this.zone,
    required this.label,
    this.minPaceSecPerKm,
    this.maxPaceSecPerKm,
  });

  final String zone;
  final String label;
  final double? minPaceSecPerKm;
  final double? maxPaceSecPerKm;

  factory PaceZoneBoundary.fromJson(Map<String, dynamic> json) {
    return PaceZoneBoundary(
      zone: (json['zone'] as String?)?.toLowerCase() ?? '',
      label: (json['label'] as String?) ?? '',
      minPaceSecPerKm: (json['minPaceSecPerKm'] as num?)?.toDouble(),
      maxPaceSecPerKm: (json['maxPaceSecPerKm'] as num?)?.toDouble(),
    );
  }
}

class ZoneBoundaries {
  const ZoneBoundaries({
    required this.model,
    this.hrMethod,
    this.lthr,
    this.thresholdPaceSec,
    required this.hrZones,
    required this.paceZones,
  });

  final String model;
  final String? hrMethod;
  final int? lthr;
  final int? thresholdPaceSec;
  final List<HrZoneBoundary> hrZones;
  final List<PaceZoneBoundary> paceZones;

  bool get hasSevenHrZones =>
      hrZoneFor('z5a') != null ||
      hrZoneFor('z5b') != null ||
      hrZoneFor('z5c') != null;

  HrZoneBoundary? hrZoneFor(String key) {
    final target = key.toLowerCase();
    for (final z in hrZones) {
      if (z.zone.toLowerCase() == target) return z;
    }
    return null;
  }

  PaceZoneBoundary? paceZoneFor(String key) {
    final target = key.toLowerCase();
    for (final z in paceZones) {
      if (z.zone.toLowerCase() == target) return z;
    }
    return null;
  }

  factory ZoneBoundaries.fromJson(Map<String, dynamic> json) {
    final rawHrZones = json['hrZones'] as List<dynamic>? ?? const [];
    final rawPaceZones = json['paceZones'] as List<dynamic>? ?? const [];

    return ZoneBoundaries(
      model: (json['model'] as String?) ?? 'threshold_pace',
      hrMethod: json['hrMethod'] as String?,
      lthr: (json['lthr'] as num?)?.round(),
      thresholdPaceSec: (json['thresholdPaceSec'] as num?)?.round(),
      hrZones: rawHrZones
          .whereType<Map<String, dynamic>>()
          .map(HrZoneBoundary.fromJson)
          .toList(),
      paceZones: rawPaceZones
          .whereType<Map<String, dynamic>>()
          .map(PaceZoneBoundary.fromJson)
          .toList(),
    );
  }
}

class ActivityDetail {
  const ActivityDetail({
    required this.id,
    this.sportType = 'Run',
    this.title,
    this.runTypeLabel,
    required this.startedAt,
    required this.distanceM,
    required this.elapsedSec,
    required this.movingSec,
    this.avgPaceSec,
    this.gapSec,
    this.ngpSec,
    this.intensityFactor,
    this.avgHr,
    this.maxHr,
    this.elevGainM,
    this.avgCadence,
    this.rtss,
    this.hrtss,
    this.hrDriftPct,
    this.efficiencyFactor,
    this.zoneSeconds,
    this.zoneBoundaries,
    this.impactAnalysis,
    required this.isEstimated,
    this.matchStatus,
    this.plannedSession,
    this.nextPlannedSession,
    this.notes,
    required this.pbBadges,
    required this.laps,
    required this.gears,
  });

  final String id;
  final String sportType;
  final String? title;
  final String? runTypeLabel;
  final DateTime startedAt;
  final int distanceM;
  final int elapsedSec;
  final int movingSec;
  final int? avgPaceSec;
  final int? gapSec;
  final int? ngpSec;
  final double? intensityFactor;
  final int? avgHr;
  final int? maxHr;
  final int? elevGainM;
  final int? avgCadence;
  final double? rtss;
  final double? hrtss;
  final double? hrDriftPct;
  final double? efficiencyFactor;
  final ZoneSeconds? zoneSeconds;
  final ZoneBoundaries? zoneBoundaries;
  final ImpactAnalysis? impactAnalysis;
  final bool isEstimated;
  final String? matchStatus;
  final PlannedSessionSummary? plannedSession;
  final NextPlannedSession? nextPlannedSession;
  final String? notes;
  final List<String> pbBadges;
  final List<ActivityLap> laps;
  final List<GearOption> gears;

  bool get isStrength => sportType == 'Strength';

  String get displayRunType {
    if (isStrength) return 'Strength';
    final rt = runTypeLabel?.trim();
    if (rt != null && rt.isNotEmpty) return rt;
    final t = title?.trim();
    if (t != null && t.isNotEmpty) return t;
    return 'Lari';
  }

  factory ActivityDetail.fromJson(Map<String, dynamic> json) {
    final rawZones = json['zoneSeconds'] as Map<String, dynamic>?;
    final rawBoundaries = json['zoneBoundaries'] as Map<String, dynamic>?;
    final rawImpact = json['impactAnalysis'] as Map<String, dynamic>?;
    final rawPlanned = json['plannedSession'] as Map<String, dynamic>?;
    final rawNextPlanned = json['nextPlannedSession'] as Map<String, dynamic>?;
    final rawPbs = json['pbBadges'] as List<dynamic>? ?? const [];
    final rawLaps = json['laps'] as List<dynamic>? ?? const [];
    final rawGears = json['gears'] as List<dynamic>? ?? const [];

    return ActivityDetail(
      id: json['id'] as String,
      sportType: (json['sportType'] as String?) ?? 'Run',
      title: json['title'] as String?,
      runTypeLabel: json['runTypeLabel'] as String?,
      startedAt: DateTime.parse(json['startedAt'].toString()),
      distanceM: (json['distanceM'] as num?)?.round() ?? 0,
      elapsedSec: (json['elapsedSec'] as num?)?.round() ?? 0,
      movingSec: (json['movingSec'] as num?)?.round() ?? 0,
      avgPaceSec: (json['avgPaceSec'] as num?)?.round(),
      gapSec: (json['gapPaceSec'] as num?)?.round() ??
          (json['gapSec'] as num?)?.round(),
      ngpSec: (json['ngpSec'] as num?)?.round(),
      intensityFactor: (json['intensityFactor'] as num?)?.toDouble(),
      avgHr: (json['avgHr'] as num?)?.round(),
      maxHr: (json['maxHr'] as num?)?.round(),
      elevGainM: (json['elevGainM'] as num?)?.round(),
      avgCadence: (json['avgCadence'] as num?)?.round(),
      rtss: (json['rtss'] as num?)?.toDouble(),
      hrtss: (json['hrtss'] as num?)?.toDouble(),
      hrDriftPct: (json['hrDriftPct'] as num?)?.toDouble(),
      efficiencyFactor: (json['efficiencyFactor'] as num?)?.toDouble(),
      zoneSeconds: rawZones != null ? ZoneSeconds.fromJson(rawZones) : null,
      zoneBoundaries: rawBoundaries != null
          ? ZoneBoundaries.fromJson(rawBoundaries)
          : null,
      impactAnalysis:
          rawImpact != null ? ImpactAnalysis.fromJson(rawImpact) : null,
      isEstimated: json['isEstimated'] == true,
      matchStatus: json['matchStatus'] as String?,
      plannedSession:
          rawPlanned != null ? PlannedSessionSummary.fromJson(rawPlanned) : null,
      nextPlannedSession: rawNextPlanned != null
          ? NextPlannedSession.fromJson(rawNextPlanned)
          : null,
      notes: json['notes'] as String?,
      pbBadges: rawPbs.map((e) => e.toString()).toList(),
      laps: rawLaps
          .whereType<Map<String, dynamic>>()
          .map(ActivityLap.fromJson)
          .toList(),
      gears: rawGears
          .whereType<Map<String, dynamic>>()
          .map(GearOption.fromJson)
          .toList(),
    );
  }
}

class ActivityStream {
  const ActivityStream({
    required this.sampleCount,
    required this.timeSec,
    required this.paceSec,
    required this.hr,
    required this.altM,
    required this.lat,
    required this.lng,
  });

  final int sampleCount;
  final List<int> timeSec;
  final List<double?> paceSec;
  final List<double?> hr;
  final List<double?> altM;
  final List<double?> lat;
  final List<double?> lng;

  bool get hasGps {
    var count = 0;
    for (var i = 0; i < lat.length && i < lng.length; i++) {
      if (lat[i] != null && lng[i] != null) {
        count++;
        if (count >= 2) return true;
      }
    }
    return false;
  }

  bool get hasHr => hr.any((v) => v != null && v > 0);

  factory ActivityStream.fromJson(Map<String, dynamic> json) {
    final stream = json['stream'] is Map<String, dynamic>
        ? json['stream'] as Map<String, dynamic>
        : json;

    final rawTime = stream['timeSec'] as List<dynamic>? ?? const [];
    final rawPace = stream['paceSec'] as List<dynamic>? ?? const [];
    final rawHr = stream['hr'] as List<dynamic>? ?? const [];
    final rawAlt = stream['altM'] as List<dynamic>? ?? const [];
    final rawLat = stream['lat'] as List<dynamic>? ?? const [];
    final rawLng = stream['lng'] as List<dynamic>? ?? const [];

    return ActivityStream(
      sampleCount: (stream['sampleCount'] as num?)?.round() ?? rawTime.length,
      timeSec: rawTime.map((e) => (e as num?)?.round() ?? 0).toList(),
      paceSec: rawPace.map((e) => (e as num?)?.toDouble()).toList(),
      hr: rawHr.map((e) => (e as num?)?.toDouble()).toList(),
      altM: rawAlt.map((e) => (e as num?)?.toDouble()).toList(),
      lat: rawLat.map((e) => (e as num?)?.toDouble()).toList(),
      lng: rawLng.map((e) => (e as num?)?.toDouble()).toList(),
    );
  }
}
