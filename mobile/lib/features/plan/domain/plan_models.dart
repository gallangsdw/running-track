class TrainingBlockModel {
  const TrainingBlockModel({
    required this.id,
    required this.eventName,
    required this.eventDistanceM,
    required this.eventDate,
    this.targetTimeSec,
    required this.methodology,
    required this.status,
    this.recoveryEndDate,
    this.createdAt,
  });

  final String id;
  final String eventName;
  final int eventDistanceM;
  final String eventDate;
  final int? targetTimeSec;
  final String methodology;
  final String status;
  final String? recoveryEndDate;
  final DateTime? createdAt;

  String get methodologyLabel {
    switch (methodology) {
      case 'threshold':
        return 'Threshold';
      case 'polarized':
        return 'Polarized 80/20';
      case 'pyramidal':
        return 'Pyramidal';
      case 'norwegian':
        return 'Norwegian';
      case 'daniels':
        return 'Daniels / VDOT';
      case 'base':
        return 'Base-building';
      default:
        return methodology;
    }
  }

  factory TrainingBlockModel.fromJson(Map<String, dynamic> json) {
    return TrainingBlockModel(
      id: (json['id'] as String?) ?? '',
      eventName: (json['eventName'] as String?) ?? 'Event Lari',
      eventDistanceM: (json['eventDistanceM'] as num?)?.round() ?? 10000,
      eventDate: (json['eventDate'] as String?) ?? '',
      targetTimeSec: (json['targetTimeSec'] as num?)?.round(),
      methodology: (json['methodology'] as String?) ?? 'threshold',
      status: (json['status'] as String?) ?? 'active',
      recoveryEndDate: json['recoveryEndDate'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }
}

class PlanSessionSegment {
  const PlanSessionSegment({
    required this.label,
    this.durationSec,
    this.distanceM,
    this.targetPaceMinSec,
    this.targetPaceMaxSec,
    this.zone,
    this.category,
    this.equipment,
    this.sets,
    this.reps,
    this.restSec,
    this.description,
  });

  final String label;
  final int? durationSec;
  final int? distanceM;
  final int? targetPaceMinSec;
  final int? targetPaceMaxSec;
  final String? zone;
  final String? category;
  final String? equipment;
  final int? sets;
  final String? reps;
  final int? restSec;
  final String? description;

  String? get categoryLabel {
    switch (category) {
      case 'lower':
        return 'Lower';
      case 'upper_push':
        return 'Upper Push';
      case 'upper_pull':
        return 'Upper Pull';
      case 'core':
        return 'Core';
      case 'warmup':
        return 'Pemanasan';
      case 'cooldown':
        return 'Pendinginan';
      default:
        return category;
    }
  }

  String? get equipmentLabel {
    switch (equipment) {
      case 'dumbbell':
        return 'Dumbbell';
      case 'bodyweight':
        return 'Bodyweight';
      default:
        return equipment;
    }
  }

  factory PlanSessionSegment.fromJson(Map<String, dynamic> json) {
    return PlanSessionSegment(
      label: (json['label'] as String?) ?? '',
      durationSec: (json['durationSec'] as num?)?.round(),
      distanceM: (json['distanceM'] as num?)?.round(),
      targetPaceMinSec: (json['targetPaceMinSec'] as num?)?.round(),
      targetPaceMaxSec: (json['targetPaceMaxSec'] as num?)?.round(),
      zone: json['zone'] as String?,
      category: json['category'] as String?,
      equipment: json['equipment'] as String?,
      sets: (json['sets'] as num?)?.round(),
      reps: json['reps']?.toString(),
      restSec: (json['restSec'] as num?)?.round(),
      description: json['description'] as String?,
    );
  }
}

class PlannedSessionModel {
  const PlannedSessionModel({
    this.id = '',
    this.blockId = '',
    required this.scheduledDate,
    required this.phase,
    required this.sessionType,
    required this.title,
    this.targetDistanceM,
    this.targetDurationSec,
    this.targetPaceMinSec,
    this.targetPaceMaxSec,
    this.targetHrMin,
    this.targetHrMax,
    this.targetLoad,
    this.segments = const [],
    this.notes,
    this.status = 'scheduled',
    this.linkedActivityId,
  });

  final String id;
  final String blockId;
  final String scheduledDate;
  final String phase;
  final String sessionType;
  final String title;
  final int? targetDistanceM;
  final int? targetDurationSec;
  final int? targetPaceMinSec;
  final int? targetPaceMaxSec;
  final int? targetHrMin;
  final int? targetHrMax;
  final double? targetLoad;
  final List<PlanSessionSegment> segments;
  final String? notes;
  final String status;
  final String? linkedActivityId;

  String get statusLabel {
    switch (status) {
      case 'completed':
        return 'Selesai';
      case 'shifted':
        return 'Digeser';
      case 'skipped':
        return 'Dilewati';
      case 'needs_confirmation':
        return 'Perlu konfirmasi';
      default:
        return 'Terjadwal';
    }
  }

  String get phaseLabel {
    switch (phase) {
      case 'base':
        return 'Base';
      case 'build':
        return 'Build';
      case 'peak':
        return 'Peak';
      case 'taper':
        return 'Taper';
      case 'recovery':
        return 'Recovery';
      default:
        return phase;
    }
  }

  String get sessionTypeLabel {
    switch (sessionType) {
      case 'easy':
        return 'Easy Run';
      case 'threshold':
        return 'Threshold';
      case 'interval':
        return 'Interval';
      case 'long':
        return 'Long Run';
      case 'strength':
        return 'Strength';
      case 'rest':
        return 'Istirahat';
      case 'race':
        return 'Race Day';
      default:
        return sessionType;
    }
  }

  factory PlannedSessionModel.fromJson(Map<String, dynamic> json) {
    final rawSegments = json['segments'] as List<dynamic>? ?? const [];
    final rawLoad = json['targetLoad'];
    return PlannedSessionModel(
      id: (json['id'] as String?) ?? '',
      blockId: (json['blockId'] as String?) ?? '',
      scheduledDate: (json['scheduledDate'] as String?) ?? '',
      phase: (json['phase'] as String?) ?? 'base',
      sessionType: (json['sessionType'] as String?) ?? 'easy',
      title: (json['title'] as String?) ?? 'Sesi Latihan',
      targetDistanceM: (json['targetDistanceM'] as num?)?.round(),
      targetDurationSec: (json['targetDurationSec'] as num?)?.round(),
      targetPaceMinSec: (json['targetPaceMinSec'] as num?)?.round(),
      targetPaceMaxSec: (json['targetPaceMaxSec'] as num?)?.round(),
      targetHrMin: (json['targetHrMin'] as num?)?.round(),
      targetHrMax: (json['targetHrMax'] as num?)?.round(),
      targetLoad: rawLoad is num
          ? rawLoad.toDouble()
          : double.tryParse(rawLoad?.toString() ?? ''),
      segments: rawSegments
          .whereType<Map<String, dynamic>>()
          .map(PlanSessionSegment.fromJson)
          .toList(),
      notes: json['notes'] as String?,
      status: (json['status'] as String?) ?? 'scheduled',
      linkedActivityId: json['linkedActivityId'] as String?,
    );
  }
}

class PausePeriodModel {
  const PausePeriodModel({
    required this.id,
    this.blockId,
    required this.reason,
    required this.startedAt,
    this.plannedEndDate,
    this.endedAt,
  });

  final String id;
  final String? blockId;
  final String reason;
  final DateTime startedAt;
  final String? plannedEndDate;
  final DateTime? endedAt;

  String get reasonLabel {
    switch (reason) {
      case 'injury':
        return 'Cedera';
      case 'sick':
        return 'Sakit';
      case 'busy':
        return 'Sibuk';
      default:
        return reason;
    }
  }

  factory PausePeriodModel.fromJson(Map<String, dynamic> json) {
    return PausePeriodModel(
      id: (json['id'] as String?) ?? '',
      blockId: json['blockId'] as String?,
      reason: (json['reason'] as String?) ?? 'busy',
      startedAt: DateTime.tryParse(json['startedAt']?.toString() ?? '') ??
          DateTime.now(),
      plannedEndDate: json['plannedEndDate'] as String?,
      endedAt: json['endedAt'] != null
          ? DateTime.tryParse(json['endedAt'].toString())
          : null,
    );
  }
}

class CurrentPlanData {
  const CurrentPlanData({
    required this.appMode,
    this.activeBlock,
    this.activePause,
    this.sessions = const [],
    this.needsConfirmationSessions = const [],
    this.latestUndoableRevisionId,
  });

  final String appMode;
  final TrainingBlockModel? activeBlock;
  final PausePeriodModel? activePause;
  final List<PlannedSessionModel> sessions;
  final List<PlannedSessionModel> needsConfirmationSessions;
  final String? latestUndoableRevisionId;

  factory CurrentPlanData.fromJson(Map<String, dynamic> json) {
    final rawBlock = json['activeBlock'] as Map<String, dynamic>?;
    final rawPause = json['activePause'] as Map<String, dynamic>?;
    final rawSessions = json['sessions'] as List<dynamic>? ?? const [];
    final rawMissed =
        json['needsConfirmationSessions'] as List<dynamic>? ?? const [];

    return CurrentPlanData(
      appMode: (json['appMode'] as String?) ?? 'free',
      activeBlock:
          rawBlock != null ? TrainingBlockModel.fromJson(rawBlock) : null,
      activePause:
          rawPause != null ? PausePeriodModel.fromJson(rawPause) : null,
      sessions: rawSessions
          .whereType<Map<String, dynamic>>()
          .map(PlannedSessionModel.fromJson)
          .toList(),
      needsConfirmationSessions: rawMissed
          .whereType<Map<String, dynamic>>()
          .map(PlannedSessionModel.fromJson)
          .toList(),
      latestUndoableRevisionId: json['latestUndoableRevisionId'] as String?,
    );
  }
}

class BlockPhaseSummary {
  const BlockPhaseSummary({
    required this.phase,
    required this.weeks,
  });

  final String phase;
  final int weeks;

  String get label {
    switch (phase) {
      case 'base':
        return 'Base';
      case 'build':
        return 'Build';
      case 'peak':
        return 'Peak';
      case 'taper':
        return 'Taper';
      case 'recovery':
        return 'Recovery';
      default:
        return phase;
    }
  }

  factory BlockPhaseSummary.fromJson(Map<String, dynamic> json) {
    return BlockPhaseSummary(
      phase: (json['phase'] as String?) ?? 'base',
      weeks: (json['weeks'] as num?)?.round() ?? 1,
    );
  }
}

class WeeklyPlanSummary {
  const WeeklyPlanSummary({
    required this.weekIndex,
    required this.startDate,
    required this.phase,
    required this.isDeload,
    required this.plannedDistanceKm,
    required this.sessionCount,
  });

  final int weekIndex;
  final String startDate;
  final String phase;
  final bool isDeload;
  final double plannedDistanceKm;
  final int sessionCount;

  factory WeeklyPlanSummary.fromJson(Map<String, dynamic> json) {
    return WeeklyPlanSummary(
      weekIndex: (json['weekIndex'] as num?)?.round() ?? 1,
      startDate: (json['startDate'] as String?) ?? '',
      phase: (json['phase'] as String?) ?? 'base',
      isDeload: json['isDeload'] == true,
      plannedDistanceKm: (json['plannedDistanceKm'] as num?)?.toDouble() ?? 0,
      sessionCount: (json['sessionCount'] as num?)?.round() ?? 0,
    );
  }
}

class BlockPreviewData {
  const BlockPreviewData({
    required this.methodology,
    required this.requiresRiskConfirmation,
    this.riskWarnings = const [],
    required this.vdotUsed,
    this.phases = const [],
    this.weeklySummary = const [],
    this.firstWeekPreview = const [],
    this.sessions = const [],
    required this.recoveryEndDate,
  });

  final String methodology;
  final bool requiresRiskConfirmation;
  final List<String> riskWarnings;
  final double vdotUsed;
  final List<BlockPhaseSummary> phases;
  final List<WeeklyPlanSummary> weeklySummary;
  final List<PlannedSessionModel> firstWeekPreview;
  final List<PlannedSessionModel> sessions;
  final String recoveryEndDate;

  List<PlannedSessionModel> get allSessions =>
      sessions.isNotEmpty ? sessions : firstWeekPreview;

  factory BlockPreviewData.fromJson(Map<String, dynamic> json) {
    final rawWarnings = json['riskWarnings'] as List<dynamic>? ?? const [];
    final rawPhases = json['phases'] as List<dynamic>? ?? const [];
    final rawWeekly = json['weeklySummary'] as List<dynamic>? ?? const [];
    final rawSessions = json['sessions'] as List<dynamic>? ?? const [];
    final rawFirstWeek =
        json['firstWeekPreview'] as List<dynamic>? ??
        rawSessions;

    return BlockPreviewData(
      methodology: (json['methodology'] as String?) ?? 'threshold',
      requiresRiskConfirmation: json['requiresRiskConfirmation'] == true,
      riskWarnings: rawWarnings.map((e) => e.toString()).toList(),
      vdotUsed: (json['vdotUsed'] as num?)?.toDouble() ?? 40,
      phases: rawPhases
          .whereType<Map<String, dynamic>>()
          .map(BlockPhaseSummary.fromJson)
          .toList(),
      weeklySummary: rawWeekly
          .whereType<Map<String, dynamic>>()
          .map(WeeklyPlanSummary.fromJson)
          .toList(),
      firstWeekPreview: rawFirstWeek
          .whereType<Map<String, dynamic>>()
          .map(PlannedSessionModel.fromJson)
          .toList(),
      sessions: rawSessions
          .whereType<Map<String, dynamic>>()
          .map(PlannedSessionModel.fromJson)
          .toList(),
      recoveryEndDate: (json['recoveryEndDate'] as String?) ?? '',
    );
  }
}

class ApparelSuggestion {
  const ApparelSuggestion({
    required this.id,
    required this.name,
    this.brand,
    this.sessionTags = const [],
  });

  final String id;
  final String name;
  final String? brand;
  final List<String> sessionTags;

  factory ApparelSuggestion.fromJson(Map<String, dynamic> json) {
    final rawTags = json['sessionTags'] as List<dynamic>? ?? const [];
    return ApparelSuggestion(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      brand: json['brand'] as String?,
      sessionTags: rawTags.map((e) => e.toString()).toList(),
    );
  }
}

class LinkedSessionActivity {
  const LinkedSessionActivity({
    required this.id,
    required this.startedAt,
    required this.distanceM,
    required this.movingSec,
    this.elapsedSec,
    this.avgPaceSec,
    this.avgHr,
  });

  final String id;
  final DateTime startedAt;
  final int distanceM;
  final int movingSec;
  final int? elapsedSec;
  final int? avgPaceSec;
  final int? avgHr;

  factory LinkedSessionActivity.fromJson(Map<String, dynamic> json) {
    return LinkedSessionActivity(
      id: (json['id'] as String?) ?? '',
      startedAt: DateTime.tryParse(json['startedAt']?.toString() ?? '') ??
          DateTime.now(),
      distanceM: (json['distanceM'] as num?)?.round() ?? 0,
      movingSec: (json['movingSec'] as num?)?.round() ?? 0,
      elapsedSec: (json['elapsedSec'] as num?)?.round(),
      avgPaceSec: (json['avgPaceSec'] as num?)?.round(),
      avgHr: (json['avgHr'] as num?)?.round(),
    );
  }
}

class SessionDetailData {
  const SessionDetailData({
    required this.session,
    this.linkedActivity,
    this.apparelSuggestions = const [],
  });

  final PlannedSessionModel session;
  final LinkedSessionActivity? linkedActivity;
  final List<ApparelSuggestion> apparelSuggestions;

  factory SessionDetailData.fromJson(Map<String, dynamic> json) {
    final rawLinked = json['linkedActivity'] as Map<String, dynamic>?;
    final rawApparel =
        json['apparelSuggestions'] as List<dynamic>? ?? const [];

    return SessionDetailData(
      session: PlannedSessionModel.fromJson(
        (json['session'] as Map<String, dynamic>?) ?? const {},
      ),
      linkedActivity: rawLinked != null
          ? LinkedSessionActivity.fromJson(rawLinked)
          : null,
      apparelSuggestions: rawApparel
          .whereType<Map<String, dynamic>>()
          .map(ApparelSuggestion.fromJson)
          .toList(),
    );
  }
}

class RaceHistoryItem {
  const RaceHistoryItem({
    required this.id,
    required this.eventName,
    required this.eventDistanceM,
    required this.eventDate,
    this.targetTimeSec,
    required this.methodology,
    required this.status,
    this.raceSessionId,
    this.resultActivity,
  });

  final String id;
  final String eventName;
  final int eventDistanceM;
  final String eventDate;
  final int? targetTimeSec;
  final String methodology;
  final String status;
  final String? raceSessionId;
  final LinkedSessionActivity? resultActivity;

  String get statusLabel {
    switch (status) {
      case 'active':
        return 'Aktif';
      case 'recovery':
        return 'Pemulihan';
      case 'completed':
        return 'Selesai';
      case 'cancelled':
        return 'Dibatalkan';
      default:
        return status;
    }
  }

  factory RaceHistoryItem.fromJson(Map<String, dynamic> json) {
    final rawResult = json['resultActivity'] as Map<String, dynamic>?;
    return RaceHistoryItem(
      id: (json['id'] as String?) ?? '',
      eventName: (json['eventName'] as String?) ?? '',
      eventDistanceM: (json['eventDistanceM'] as num?)?.round() ?? 0,
      eventDate: (json['eventDate'] as String?) ?? '',
      targetTimeSec: (json['targetTimeSec'] as num?)?.round(),
      methodology: (json['methodology'] as String?) ?? 'threshold',
      status: (json['status'] as String?) ?? 'active',
      raceSessionId: json['raceSessionId'] as String?,
      resultActivity: rawResult != null
          ? LinkedSessionActivity.fromJson(rawResult)
          : null,
    );
  }
}
