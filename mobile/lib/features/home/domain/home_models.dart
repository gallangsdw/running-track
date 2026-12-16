import '../../../core/utils/formatters.dart';
import '../../profile/domain/profile_models.dart';

class ImpactFactor {
  const ImpactFactor({
    required this.metric,
    required this.actual,
    required this.threshold,
    required this.status,
  });

  final String metric;
  final String actual;
  final String threshold;
  final String status;

  factory ImpactFactor.fromJson(Map<String, dynamic> json) {
    return ImpactFactor(
      metric: (json['metric'] as String?) ?? '',
      actual: (json['actual'] as String?) ?? '',
      threshold: (json['threshold'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'moderate',
    );
  }

  Map<String, dynamic> toJson() => {
        'metric': metric,
        'actual': actual,
        'threshold': threshold,
        'status': status,
      };
}

class DriftAnnotation {
  const DriftAnnotation({
    required this.detected,
    this.kmMark,
    this.note,
  });

  final bool detected;
  final num? kmMark;
  final String? note;

  factory DriftAnnotation.fromJson(Map<String, dynamic> json) {
    return DriftAnnotation(
      detected: json['detected'] == true,
      kmMark: json['km_mark'] as num?,
      note: json['note'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'detected': detected,
        if (kmMark != null) 'km_mark': kmMark,
        if (note != null) 'note': note,
      };
}

class ImpactAnalysis {
  const ImpactAnalysis({
    required this.level,
    required this.levelLabel,
    required this.verdict,
    required this.verdictLabel,
    required this.headline,
    required this.summary,
    required this.recoveryHours,
    required this.isEstimated,
    this.driftAnnotation,
    required this.factors,
  });

  final String level;
  final String levelLabel;
  final String verdict;
  final String verdictLabel;
  final String headline;
  final String summary;
  final num recoveryHours;
  final bool isEstimated;
  final DriftAnnotation? driftAnnotation;
  final List<ImpactFactor> factors;

  String get shortLevelLabel {
    final trimmed = levelLabel.trim();
    if (trimmed.toLowerCase().startsWith('dampak ')) {
      final stripped = trimmed.substring(7).trim();
      if (stripped.isNotEmpty) return stripped;
    }
    if (trimmed.isNotEmpty) return trimmed;
    switch (level) {
      case 'ringan':
        return 'Ringan';
      case 'sedang':
        return 'Sedang';
      case 'berat':
        return 'Berat';
      case 'sangat_berat':
        return 'Sangat Berat';
      default:
        return 'Ringan';
    }
  }

  factory ImpactAnalysis.fromJson(Map<String, dynamic> json) {
    final rawFactors = json['factors'] as List<dynamic>? ?? const [];
    final rawDrift = json['drift_annotation'] as Map<String, dynamic>?;
    return ImpactAnalysis(
      level: (json['level'] as String?) ?? 'ringan',
      levelLabel: (json['level_label'] as String?) ?? 'Ringan',
      verdict: (json['verdict'] as String?) ?? 'extra',
      verdictLabel: (json['verdict_label'] as String?) ?? 'Tambahan',
      headline: (json['headline'] as String?) ?? '',
      summary: (json['summary'] as String?) ?? '',
      recoveryHours: (json['recovery_hours'] as num?) ?? 0,
      isEstimated: json['is_estimated'] == true,
      driftAnnotation:
          rawDrift != null ? DriftAnnotation.fromJson(rawDrift) : null,
      factors: rawFactors
          .whereType<Map<String, dynamic>>()
          .map(ImpactFactor.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'level': level,
        'level_label': levelLabel,
        'verdict': verdict,
        'verdict_label': verdictLabel,
        'headline': headline,
        'summary': summary,
        'recovery_hours': recoveryHours,
        'is_estimated': isEstimated,
        if (driftAnnotation != null)
          'drift_annotation': driftAnnotation!.toJson(),
        'factors': factors.map((f) => f.toJson()).toList(),
      };
}

class LatestActivitySplit {
  const LatestActivitySplit({
    required this.lapIndex,
    required this.distanceM,
    this.avgPaceSec,
    this.avgHr,
  });

  final int lapIndex;
  final int distanceM;
  final double? avgPaceSec;
  final int? avgHr;

  factory LatestActivitySplit.fromJson(Map<String, dynamic> json) {
    return LatestActivitySplit(
      lapIndex: (json['lapIndex'] as num?)?.round() ?? 1,
      distanceM: (json['distanceM'] as num?)?.round() ?? 0,
      avgPaceSec: (json['avgPaceSec'] as num?)?.toDouble(),
      avgHr: (json['avgHr'] as num?)?.round(),
    );
  }

  Map<String, dynamic> toJson() => {
        'lapIndex': lapIndex,
        'distanceM': distanceM,
        if (avgPaceSec != null) 'avgPaceSec': avgPaceSec,
        if (avgHr != null) 'avgHr': avgHr,
      };
}

class ActivitySummaryItem {
  const ActivitySummaryItem({
    required this.id,
    this.sportType = 'Run',
    this.title,
    this.runTypeLabel,
    required this.startedAt,
    required this.distanceM,
    required this.elapsedSec,
    required this.movingSec,
    this.avgPaceSec,
    this.avgHr,
    this.rtss,
    required this.isEstimated,
    this.matchStatus,
    this.impactAnalysis,
    required this.pbBadges,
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
  final int? avgHr;
  final double? rtss;
  final bool isEstimated;
  final String? matchStatus;
  final ImpactAnalysis? impactAnalysis;
  final List<String> pbBadges;

  bool get isStrength => sportType == 'Strength';

  String get displayRunType {
    if (isStrength) return 'Strength';
    final t = runTypeLabel?.trim();
    if (t != null && t.isNotEmpty) return t;
    return 'Lari';
  }

  String get displayTitle {
    final t = title?.trim();
    if (t != null && t.isNotEmpty) return t;
    if (isStrength) return 'Strength Training';
    final rt = runTypeLabel?.trim();
    if (rt != null && rt.isNotEmpty) {
      return '$rt ${formatDistanceNumber(distanceM, decimals: 1)} km';
    }
    return 'Lari ${formatDistanceNumber(distanceM, decimals: 1)} km';
  }

  factory ActivitySummaryItem.fromJson(Map<String, dynamic> json) {
    final rawImpact = json['impactAnalysis'] as Map<String, dynamic>?;
    final rawPbs = json['pbBadges'] as List<dynamic>? ?? const [];
    return ActivitySummaryItem(
      id: json['id'] as String,
      sportType: (json['sportType'] as String?) ?? 'Run',
      title: json['title'] as String?,
      runTypeLabel: json['runTypeLabel'] as String?,
      startedAt: DateTime.parse(json['startedAt'].toString()),
      distanceM: (json['distanceM'] as num?)?.round() ?? 0,
      elapsedSec: (json['elapsedSec'] as num?)?.round() ?? 0,
      movingSec: (json['movingSec'] as num?)?.round() ?? 0,
      avgPaceSec: (json['avgPaceSec'] as num?)?.round(),
      avgHr: (json['avgHr'] as num?)?.round(),
      rtss: (json['rtss'] as num?)?.toDouble(),
      isEstimated: json['isEstimated'] == true,
      matchStatus: json['matchStatus'] as String?,
      impactAnalysis:
          rawImpact != null ? ImpactAnalysis.fromJson(rawImpact) : null,
      pbBadges: rawPbs.map((e) => e.toString()).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'sportType': sportType,
        if (title != null) 'title': title,
        if (runTypeLabel != null) 'runTypeLabel': runTypeLabel,
        'startedAt': startedAt.toIso8601String(),
        'distanceM': distanceM,
        'elapsedSec': elapsedSec,
        'movingSec': movingSec,
        if (avgPaceSec != null) 'avgPaceSec': avgPaceSec,
        if (avgHr != null) 'avgHr': avgHr,
        if (rtss != null) 'rtss': rtss,
        'isEstimated': isEstimated,
        if (matchStatus != null) 'matchStatus': matchStatus,
        if (impactAnalysis != null) 'impactAnalysis': impactAnalysis!.toJson(),
        'pbBadges': pbBadges,
      };
}

class HomeReadinessTile {
  const HomeReadinessTile({
    this.score,
    this.status,
    required this.statusLabel,
  });

  final int? score;
  final String? status;
  final String statusLabel;

  factory HomeReadinessTile.fromJson(Map<String, dynamic> json) {
    return HomeReadinessTile(
      score: (json['score'] as num?)?.round(),
      status: json['status'] as String?,
      statusLabel: (json['statusLabel'] as String?) ?? 'Belum tersedia',
    );
  }
}

class HomeTrainingLoadTile {
  const HomeTrainingLoadTile({
    required this.todayLoad,
    required this.atl,
    required this.ctl,
    required this.tsb,
  });

  final double todayLoad;
  final double atl;
  final double ctl;
  final double tsb;

  factory HomeTrainingLoadTile.fromJson(Map<String, dynamic> json) {
    return HomeTrainingLoadTile(
      todayLoad: (json['todayLoad'] as num?)?.toDouble() ?? 0,
      atl: (json['atl'] as num?)?.toDouble() ?? 0,
      ctl: (json['ctl'] as num?)?.toDouble() ?? 0,
      tsb: (json['tsb'] as num?)?.toDouble() ?? 0,
    );
  }
}

class HomeTiles {
  const HomeTiles({
    required this.recoveryHours,
    required this.readiness,
    required this.trainingLoad,
    this.sleepScore,
  });

  final double recoveryHours;
  final HomeReadinessTile readiness;
  final HomeTrainingLoadTile trainingLoad;
  final int? sleepScore;

  factory HomeTiles.fromJson(Map<String, dynamic> json) {
    return HomeTiles(
      recoveryHours: (json['recoveryHours'] as num?)?.toDouble() ?? 0,
      readiness: HomeReadinessTile.fromJson(
        (json['readiness'] as Map<String, dynamic>?) ?? const {},
      ),
      trainingLoad: HomeTrainingLoadTile.fromJson(
        (json['trainingLoad'] as Map<String, dynamic>?) ?? const {},
      ),
      sleepScore: (json['sleepScore'] as num?)?.round(),
    );
  }
}

class HomeModeBlockInfo {
  const HomeModeBlockInfo({
    required this.id,
    required this.eventName,
    required this.eventDistanceM,
    required this.eventDate,
    this.daysUntilEvent,
    required this.methodology,
    required this.status,
    this.recoveryEndDate,
    this.currentWeek,
    this.totalWeeks,
    this.progressPct,
    this.estimatedFinishSec,
    this.weeklyTargetDistanceM,
  });

  final String id;
  final String eventName;
  final int eventDistanceM;
  final String eventDate;
  final int? daysUntilEvent;
  final String methodology;
  final String status;
  final String? recoveryEndDate;
  final int? currentWeek;
  final int? totalWeeks;
  final num? progressPct;
  final int? estimatedFinishSec;
  final int? weeklyTargetDistanceM;

  factory HomeModeBlockInfo.fromJson(Map<String, dynamic> json) {
    return HomeModeBlockInfo(
      id: (json['id'] as String?) ?? '',
      eventName: (json['eventName'] as String?) ?? '',
      eventDistanceM: (json['eventDistanceM'] as num?)?.round() ?? 0,
      eventDate: (json['eventDate'] as String?) ?? '',
      daysUntilEvent: (json['daysUntilEvent'] as num?)?.round(),
      methodology: (json['methodology'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'active',
      recoveryEndDate: json['recoveryEndDate'] as String?,
      currentWeek: (json['currentWeek'] as num?)?.round(),
      totalWeeks: (json['totalWeeks'] as num?)?.round(),
      progressPct: json['progressPct'] as num?,
      estimatedFinishSec: (json['estimatedFinishSec'] as num?)?.round(),
      weeklyTargetDistanceM: (json['weeklyTargetDistanceM'] as num?)?.round(),
    );
  }
}

class HomeNextSessionInfo {
  const HomeNextSessionInfo({
    required this.id,
    required this.scheduledDate,
    required this.phase,
    required this.sessionType,
    required this.title,
    this.targetDistanceM,
    this.targetDurationSec,
    this.targetPaceMinSec,
    this.targetPaceMaxSec,
  });

  final String id;
  final String scheduledDate;
  final String phase;
  final String sessionType;
  final String title;
  final int? targetDistanceM;
  final int? targetDurationSec;
  final int? targetPaceMinSec;
  final int? targetPaceMaxSec;

  factory HomeNextSessionInfo.fromJson(Map<String, dynamic> json) {
    return HomeNextSessionInfo(
      id: (json['id'] as String?) ?? '',
      scheduledDate: (json['scheduledDate'] as String?) ?? '',
      phase: (json['phase'] as String?) ?? 'base',
      sessionType: (json['sessionType'] as String?) ?? 'easy',
      title: (json['title'] as String?) ?? 'Sesi Latihan',
      targetDistanceM: (json['targetDistanceM'] as num?)?.round(),
      targetDurationSec: (json['targetDurationSec'] as num?)?.round(),
      targetPaceMinSec: (json['targetPaceMinSec'] as num?)?.round(),
      targetPaceMaxSec: (json['targetPaceMaxSec'] as num?)?.round(),
    );
  }
}

class ApparelSuggestionItem {
  const ApparelSuggestionItem({
    required this.id,
    required this.name,
    this.brand,
  });

  final String id;
  final String name;
  final String? brand;

  factory ApparelSuggestionItem.fromJson(Map<String, dynamic> json) {
    return ApparelSuggestionItem(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      brand: json['brand'] as String?,
    );
  }
}

class DailySuggestion {
  const DailySuggestion({
    required this.type,
    required this.title,
    this.targetZone,
    this.distanceRangeKm,
    this.paceMinSec,
    this.paceMaxSec,
    this.reason,
  });

  final String type;
  final String title;
  final String? targetZone;
  final List<double>? distanceRangeKm;
  final int? paceMinSec;
  final int? paceMaxSec;
  final String? reason;

  factory DailySuggestion.fromJson(Map<String, dynamic> json) {
    final rawRange = json['distanceRangeKm'] as List<dynamic>?;
    return DailySuggestion(
      type: (json['type'] as String?) ?? 'easy',
      title: (json['title'] as String?) ?? '',
      targetZone: json['targetZone'] as String?,
      distanceRangeKm: rawRange?.map((e) => (e as num).toDouble()).toList(),
      paceMinSec: (json['paceMinSec'] as num?)?.round(),
      paceMaxSec: (json['paceMaxSec'] as num?)?.round(),
      reason: json['reason'] as String?,
    );
  }
}

class PendingMissedSession {
  const PendingMissedSession({
    required this.id,
    required this.scheduledDate,
    required this.title,
    required this.sessionType,
    this.targetDistanceM,
  });

  final String id;
  final String scheduledDate;
  final String title;
  final String sessionType;
  final int? targetDistanceM;

  factory PendingMissedSession.fromJson(Map<String, dynamic> json) {
    return PendingMissedSession(
      id: (json['id'] as String?) ?? '',
      scheduledDate: (json['scheduledDate'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Sesi Latihan',
      sessionType: (json['sessionType'] as String?) ?? 'easy',
      targetDistanceM: (json['targetDistanceM'] as num?)?.round(),
    );
  }
}

class HomePauseInfo {
  const HomePauseInfo({
    required this.reason,
    this.plannedEndDate,
  });

  final String reason;
  final String? plannedEndDate;

  factory HomePauseInfo.fromJson(Map<String, dynamic> json) {
    return HomePauseInfo(
      reason: (json['reason'] as String?) ?? 'busy',
      plannedEndDate: json['plannedEndDate'] as String?,
    );
  }
}

class HomeModeTile {
  const HomeModeTile({
    required this.mode,
    this.weeklyDistanceM = 0,
    this.weeklyDurationSec = 0,
    this.weeklyLoad = 0,
    this.weeklyRunCount = 0,
    this.weeklyTargetDistanceM,
    this.weeklyTargetSource,
    this.dailySuggestion,
    this.block,
    this.nextSession,
    this.pendingMissedSession,
    this.apparelSuggestions = const [],
    this.pause,
  });

  final String mode;
  final int weeklyDistanceM;
  final int weeklyDurationSec;
  final int weeklyLoad;
  final int weeklyRunCount;
  final int? weeklyTargetDistanceM;
  final String? weeklyTargetSource;
  final DailySuggestion? dailySuggestion;
  final HomeModeBlockInfo? block;
  final HomeNextSessionInfo? nextSession;
  final PendingMissedSession? pendingMissedSession;
  final List<ApparelSuggestionItem> apparelSuggestions;
  final HomePauseInfo? pause;

  factory HomeModeTile.fromJson(Map<String, dynamic> json) {
    final mode = (json['mode'] as String?) ?? 'free';
    final rawBlock = json['block'] as Map<String, dynamic>?;
    final rawNext = json['nextSession'] as Map<String, dynamic>?;
    final rawApparel =
        json['apparelSuggestions'] as List<dynamic>? ?? const [];
    final rawPause = json['pause'] as Map<String, dynamic>?;
    final rawSuggestion = json['dailySuggestion'] as Map<String, dynamic>?;
    final rawMissed = json['pendingMissedSession'] as Map<String, dynamic>?;

    return HomeModeTile(
      mode: mode,
      weeklyDistanceM: (json['weeklyDistanceM'] as num?)?.round() ?? 0,
      weeklyDurationSec: (json['weeklyDurationSec'] as num?)?.round() ?? 0,
      weeklyLoad: (json['weeklyLoad'] as num?)?.round() ?? 0,
      weeklyRunCount: (json['weeklyRunCount'] as num?)?.round() ?? 0,
      weeklyTargetDistanceM: (json['weeklyTargetDistanceM'] as num?)?.round(),
      weeklyTargetSource: json['weeklyTargetSource'] as String?,
      dailySuggestion: rawSuggestion != null
          ? DailySuggestion.fromJson(rawSuggestion)
          : null,
      block: rawBlock != null ? HomeModeBlockInfo.fromJson(rawBlock) : null,
      nextSession:
          rawNext != null ? HomeNextSessionInfo.fromJson(rawNext) : null,
      pendingMissedSession: rawMissed != null
          ? PendingMissedSession.fromJson(rawMissed)
          : null,
      apparelSuggestions: rawApparel
          .whereType<Map<String, dynamic>>()
          .map(ApparelSuggestionItem.fromJson)
          .toList(),
      pause: rawPause != null ? HomePauseInfo.fromJson(rawPause) : null,
    );
  }
}

class HomeSyncStatus {
  const HomeSyncStatus({
    required this.intervalsConnected,
    this.lastSyncAt,
  });

  final bool intervalsConnected;
  final DateTime? lastSyncAt;

  factory HomeSyncStatus.fromJson(Map<String, dynamic> json) {
    return HomeSyncStatus(
      intervalsConnected: json['intervalsConnected'] == true,
      lastSyncAt: json['lastSyncAt'] != null
          ? DateTime.tryParse(json['lastSyncAt'].toString())
          : null,
    );
  }
}

class RecoveryTileDetail {
  const RecoveryTileDetail({
    this.baseHours,
    this.hoursElapsed,
    this.latestActivityId,
    this.latestActivityTitle,
    this.latestLoad,
    this.z4PlusZ5Min,
    this.hrDriftPct,
    this.sleepModifierPct,
    this.insight,
  });

  final double? baseHours;
  final double? hoursElapsed;
  final String? latestActivityId;
  final String? latestActivityTitle;
  final double? latestLoad;
  final double? z4PlusZ5Min;
  final double? hrDriftPct;
  final double? sleepModifierPct;
  final String? insight;

  factory RecoveryTileDetail.fromJson(Map<String, dynamic> json) {
    return RecoveryTileDetail(
      baseHours: (json['baseHours'] as num?)?.toDouble(),
      hoursElapsed: (json['hoursElapsed'] as num?)?.toDouble(),
      latestActivityId: json['latestActivityId'] as String?,
      latestActivityTitle: json['latestActivityTitle'] as String?,
      latestLoad: (json['latestLoad'] as num?)?.toDouble(),
      z4PlusZ5Min: (json['z4PlusZ5Min'] as num?)?.toDouble(),
      hrDriftPct: (json['hrDriftPct'] as num?)?.toDouble(),
      sleepModifierPct: (json['sleepModifierPct'] as num?)?.toDouble(),
      insight: json['insight'] as String?,
    );
  }
}

class ReadinessWeights {
  const ReadinessWeights({
    required this.tsb,
    required this.sleep,
    required this.rhr,
  });

  final int tsb;
  final int sleep;
  final int rhr;

  factory ReadinessWeights.fromJson(Map<String, dynamic> json) {
    return ReadinessWeights(
      tsb: (json['tsb'] as num?)?.round() ?? 40,
      sleep: (json['sleep'] as num?)?.round() ?? 30,
      rhr: (json['rhr'] as num?)?.round() ?? 30,
    );
  }
}

class ReadinessTileDetail {
  const ReadinessTileDetail({
    this.score,
    this.status,
    this.tsb,
    this.tsbScore,
    this.sleepScore,
    this.rhrToday,
    this.rhrBaseline14d,
    this.rhrDelta,
    this.rhrScore,
    this.weightsUsed,
    this.redistributed = false,
    this.insight,
  });

  final int? score;
  final String? status;
  final double? tsb;
  final double? tsbScore;
  final int? sleepScore;
  final int? rhrToday;
  final int? rhrBaseline14d;
  final int? rhrDelta;
  final double? rhrScore;
  final ReadinessWeights? weightsUsed;
  final bool redistributed;
  final String? insight;

  factory ReadinessTileDetail.fromJson(Map<String, dynamic> json) {
    final rawWeights = json['weightsUsed'] as Map<String, dynamic>?;
    return ReadinessTileDetail(
      score: (json['score'] as num?)?.round(),
      status: json['status'] as String?,
      tsb: (json['tsb'] as num?)?.toDouble(),
      tsbScore: (json['tsbScore'] as num?)?.toDouble(),
      sleepScore: (json['sleepScore'] as num?)?.round(),
      rhrToday: (json['rhrToday'] as num?)?.round(),
      rhrBaseline14d: (json['rhrBaseline14d'] as num?)?.round(),
      rhrDelta: (json['rhrDelta'] as num?)?.round(),
      rhrScore: (json['rhrScore'] as num?)?.toDouble(),
      weightsUsed:
          rawWeights != null ? ReadinessWeights.fromJson(rawWeights) : null,
      redistributed: json['redistributed'] == true,
      insight: json['insight'] as String?,
    );
  }
}

class TrainingLoadTileDetail {
  const TrainingLoadTileDetail({
    required this.todayLoad,
    required this.atl,
    required this.ctl,
    required this.tsb,
    this.loadRatio,
    this.formStatus,
    this.insight,
  });

  final double todayLoad;
  final double atl;
  final double ctl;
  final double tsb;
  final double? loadRatio;
  final String? formStatus;
  final String? insight;

  factory TrainingLoadTileDetail.fromJson(Map<String, dynamic> json) {
    return TrainingLoadTileDetail(
      todayLoad: (json['todayLoad'] as num?)?.toDouble() ?? 0,
      atl: (json['atl'] as num?)?.toDouble() ?? 0,
      ctl: (json['ctl'] as num?)?.toDouble() ?? 0,
      tsb: (json['tsb'] as num?)?.toDouble() ?? 0,
      loadRatio: (json['loadRatio'] as num?)?.toDouble(),
      formStatus: json['formStatus'] as String?,
      insight: json['insight'] as String?,
    );
  }
}

class SleepTileDetail {
  const SleepTileDetail({
    this.score,
    this.sleepSec,
    this.date,
    this.source,
    this.recoveryEffectLabel,
    this.insight,
  });

  final int? score;
  final int? sleepSec;
  final String? date;
  final String? source;
  final String? recoveryEffectLabel;
  final String? insight;

  factory SleepTileDetail.fromJson(Map<String, dynamic> json) {
    return SleepTileDetail(
      score: (json['score'] as num?)?.round(),
      sleepSec: (json['sleepSec'] as num?)?.round(),
      date: json['date'] as String?,
      source: json['source'] as String?,
      recoveryEffectLabel: json['recoveryEffectLabel'] as String?,
      insight: json['insight'] as String?,
    );
  }
}

class HomeTileDetails {
  const HomeTileDetails({
    this.recovery,
    this.readiness,
    this.trainingLoad,
    this.sleep,
  });

  final RecoveryTileDetail? recovery;
  final ReadinessTileDetail? readiness;
  final TrainingLoadTileDetail? trainingLoad;
  final SleepTileDetail? sleep;

  factory HomeTileDetails.fromJson(Map<String, dynamic> json) {
    final rawRec = json['recovery'] as Map<String, dynamic>?;
    final rawRead = json['readiness'] as Map<String, dynamic>?;
    final rawLoad = json['trainingLoad'] as Map<String, dynamic>?;
    final rawSleep = json['sleep'] as Map<String, dynamic>?;
    return HomeTileDetails(
      recovery:
          rawRec != null ? RecoveryTileDetail.fromJson(rawRec) : null,
      readiness:
          rawRead != null ? ReadinessTileDetail.fromJson(rawRead) : null,
      trainingLoad:
          rawLoad != null ? TrainingLoadTileDetail.fromJson(rawLoad) : null,
      sleep: rawSleep != null ? SleepTileDetail.fromJson(rawSleep) : null,
    );
  }
}

class HomeSummary {
  const HomeSummary({
    required this.appMode,
    required this.tiles,
    required this.modeTile,
    required this.recentActivities,
    this.latestActivitySplits = const [],
    required this.syncStatus,
    this.homeTilePrefs,
    this.tileDetails,
  });

  final String appMode;
  final HomeTiles tiles;
  final HomeModeTile modeTile;
  final List<ActivitySummaryItem> recentActivities;
  final List<LatestActivitySplit> latestActivitySplits;
  final HomeSyncStatus syncStatus;
  final HomeTilePrefs? homeTilePrefs;
  final HomeTileDetails? tileDetails;

  factory HomeSummary.fromJson(Map<String, dynamic> json) {
    final rawActivities =
        json['recentActivities'] as List<dynamic>? ?? const [];
    final rawSplits =
        json['latestActivitySplits'] as List<dynamic>? ?? const [];
    final rawPrefs = json['homeTilePrefs'] as Map<String, dynamic>?;
    final rawTileDetails = json['tileDetails'] as Map<String, dynamic>?;
    return HomeSummary(
      appMode: (json['appMode'] as String?) ?? 'free',
      tiles: HomeTiles.fromJson(
        (json['tiles'] as Map<String, dynamic>?) ?? const {},
      ),
      modeTile: HomeModeTile.fromJson(
        (json['modeTile'] as Map<String, dynamic>?) ?? const {},
      ),
      recentActivities: rawActivities
          .whereType<Map<String, dynamic>>()
          .map(ActivitySummaryItem.fromJson)
          .toList(),
      latestActivitySplits: rawSplits
          .whereType<Map<String, dynamic>>()
          .map(LatestActivitySplit.fromJson)
          .toList(),
      syncStatus: HomeSyncStatus.fromJson(
        (json['syncStatus'] as Map<String, dynamic>?) ?? const {},
      ),
      homeTilePrefs:
          rawPrefs != null ? HomeTilePrefs.fromJson(rawPrefs) : null,
      tileDetails: rawTileDetails != null
          ? HomeTileDetails.fromJson(rawTileDetails)
          : null,
    );
  }
}
