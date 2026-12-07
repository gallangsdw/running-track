class PmcCurrentSummary {
  const PmcCurrentSummary({
    required this.ctl,
    required this.atl,
    required this.tsb,
    required this.formStatus,
    required this.formLabel,
  });

  final double ctl;
  final double atl;
  final double tsb;
  final String formStatus;
  final String formLabel;

  factory PmcCurrentSummary.fromJson(Map<String, dynamic> json) {
    return PmcCurrentSummary(
      ctl: (json['ctl'] as num?)?.toDouble() ?? 0,
      atl: (json['atl'] as num?)?.toDouble() ?? 0,
      tsb: (json['tsb'] as num?)?.toDouble() ?? 0,
      formStatus: (json['formStatus'] as String?) ?? 'optimal',
      formLabel: (json['formLabel'] as String?) ?? 'Optimal',
    );
  }
}

class PmcPoint {
  const PmcPoint({
    required this.date,
    required this.dailyLoad,
    required this.ctl,
    required this.atl,
    required this.tsb,
  });

  final String date;
  final double dailyLoad;
  final double ctl;
  final double atl;
  final double tsb;

  factory PmcPoint.fromJson(Map<String, dynamic> json) {
    return PmcPoint(
      date: (json['date'] as String?) ?? '',
      dailyLoad: (json['dailyLoad'] as num?)?.toDouble() ?? 0,
      ctl: (json['ctl'] as num?)?.toDouble() ?? 0,
      atl: (json['atl'] as num?)?.toDouble() ?? 0,
      tsb: (json['tsb'] as num?)?.toDouble() ?? 0,
    );
  }
}

class WeeklyVolumeItem {
  const WeeklyVolumeItem({
    required this.weekStart,
    required this.distanceM,
    required this.durationSec,
    required this.load,
    required this.runCount,
  });

  final String weekStart;
  final int distanceM;
  final int durationSec;
  final double load;
  final int runCount;

  factory WeeklyVolumeItem.fromJson(Map<String, dynamic> json) {
    return WeeklyVolumeItem(
      weekStart: (json['weekStart'] as String?) ?? '',
      distanceM: (json['distanceM'] as num?)?.round() ?? 0,
      durationSec: (json['durationSec'] as num?)?.round() ?? 0,
      load: (json['load'] as num?)?.toDouble() ?? 0,
      runCount: (json['runCount'] as num?)?.round() ?? 0,
    );
  }
}

class WeeklyZoneItem {
  const WeeklyZoneItem({
    required this.weekStart,
    required this.z1,
    required this.z2,
    required this.z3,
    required this.z4,
    required this.z5,
  });

  final String weekStart;
  final int z1;
  final int z2;
  final int z3;
  final int z4;
  final int z5;

  int get total => z1 + z2 + z3 + z4 + z5;

  List<int> get asList => [z1, z2, z3, z4, z5];

  factory WeeklyZoneItem.fromJson(Map<String, dynamic> json) {
    return WeeklyZoneItem(
      weekStart: (json['weekStart'] as String?) ?? '',
      z1: (json['z1'] as num?)?.round() ?? 0,
      z2: (json['z2'] as num?)?.round() ?? 0,
      z3: (json['z3'] as num?)?.round() ?? 0,
      z4: (json['z4'] as num?)?.round() ?? 0,
      z5: (json['z5'] as num?)?.round() ?? 0,
    );
  }
}

class EfficiencyPoint {
  const EfficiencyPoint({
    required this.activityId,
    required this.date,
    required this.efficiencyFactor,
    this.avgPaceSec,
    this.avgHr,
  });

  final String activityId;
  final String date;
  final double efficiencyFactor;
  final int? avgPaceSec;
  final int? avgHr;

  factory EfficiencyPoint.fromJson(Map<String, dynamic> json) {
    return EfficiencyPoint(
      activityId: (json['activityId'] as String?) ?? '',
      date: (json['date'] as String?) ?? '',
      efficiencyFactor: (json['efficiencyFactor'] as num?)?.toDouble() ?? 0,
      avgPaceSec: (json['avgPaceSec'] as num?)?.round(),
      avgHr: (json['avgHr'] as num?)?.round(),
    );
  }
}

class PerformanceOverview {
  const PerformanceOverview({
    required this.range,
    required this.startDate,
    required this.endDate,
    required this.current,
    this.pmcSeries = const [],
    this.weeklyVolume = const [],
    this.weeklyZones = const [],
    this.efficiencyTrend = const [],
  });

  final String range;
  final String startDate;
  final String endDate;
  final PmcCurrentSummary current;
  final List<PmcPoint> pmcSeries;
  final List<WeeklyVolumeItem> weeklyVolume;
  final List<WeeklyZoneItem> weeklyZones;
  final List<EfficiencyPoint> efficiencyTrend;

  factory PerformanceOverview.fromJson(Map<String, dynamic> json) {
    final rawPmc = json['pmcSeries'] as List<dynamic>? ?? const [];
    final rawVol = json['weeklyVolume'] as List<dynamic>? ?? const [];
    final rawZones = json['weeklyZones'] as List<dynamic>? ?? const [];
    final rawEf = json['efficiencyTrend'] as List<dynamic>? ?? const [];

    return PerformanceOverview(
      range: (json['range'] as String?) ?? '3m',
      startDate: (json['startDate'] as String?) ?? '',
      endDate: (json['endDate'] as String?) ?? '',
      current: PmcCurrentSummary.fromJson(
        (json['current'] as Map<String, dynamic>?) ?? const {},
      ),
      pmcSeries: rawPmc
          .whereType<Map<String, dynamic>>()
          .map(PmcPoint.fromJson)
          .toList(),
      weeklyVolume: rawVol
          .whereType<Map<String, dynamic>>()
          .map(WeeklyVolumeItem.fromJson)
          .toList(),
      weeklyZones: rawZones
          .whereType<Map<String, dynamic>>()
          .map(WeeklyZoneItem.fromJson)
          .toList(),
      efficiencyTrend: rawEf
          .whereType<Map<String, dynamic>>()
          .map(EfficiencyPoint.fromJson)
          .toList(),
    );
  }
}

class PersonalBestItem {
  const PersonalBestItem({
    required this.distanceBucket,
    required this.label,
    required this.targetDistanceM,
    this.elapsedSec,
    this.paceSecPerKm,
    this.achievedAt,
    this.activityId,
  });

  final String distanceBucket;
  final String label;
  final int targetDistanceM;
  final int? elapsedSec;
  final double? paceSecPerKm;
  final DateTime? achievedAt;
  final String? activityId;

  factory PersonalBestItem.fromJson(Map<String, dynamic> json) {
    return PersonalBestItem(
      distanceBucket: (json['distanceBucket'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      targetDistanceM: (json['targetDistanceM'] as num?)?.round() ?? 0,
      elapsedSec: (json['elapsedSec'] as num?)?.round(),
      paceSecPerKm: (json['paceSecPerKm'] as num?)?.toDouble(),
      achievedAt: json['achievedAt'] != null
          ? DateTime.tryParse(json['achievedAt'].toString())
          : null,
      activityId: json['activityId'] as String?,
    );
  }
}
