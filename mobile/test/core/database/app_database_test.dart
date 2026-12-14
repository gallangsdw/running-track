import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:running_track/core/database/app_database.dart';
import 'package:running_track/features/home/domain/home_models.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('menyimpan dan membaca HomeSummary JSON dari Drift cache', () async {
    expect(await db.getHomeSummaryJson(), isNull);

    await db.saveHomeSummaryJson('{"appMode":"free"}');
    expect(await db.getHomeSummaryJson(), '{"appMode":"free"}');

    await db.saveHomeSummaryJson('{"appMode":"training"}');
    expect(await db.getHomeSummaryJson(), '{"appMode":"training"}');
  });

  test('upsertActivitySummaries menjaga urutan terbaru dan paginasi', () async {
    final t1 = DateTime.utc(2026, 12, 1, 6, 0);
    final t2 = DateTime.utc(2026, 12, 2, 6, 0);
    final t3 = DateTime.utc(2026, 12, 3, 6, 0);

    await db.upsertActivitySummaries([
      (id: 'a1', startedAt: t1, summaryJson: '{"id":"a1"}'),
      (id: 'a3', startedAt: t3, summaryJson: '{"id":"a3"}'),
      (id: 'a2', startedAt: t2, summaryJson: '{"id":"a2"}'),
    ]);

    final page0 = await db.getRecentActivitiesJson(limit: 2, offset: 0);
    expect(page0, ['{"id":"a3"}', '{"id":"a2"}']);

    final page1 = await db.getRecentActivitiesJson(limit: 2, offset: 2);
    expect(page1, ['{"id":"a1"}']);
  });

  test('saveActivityDetailJson tidak menimpa summaryJson saat detail disimpan', () async {
    final t = DateTime.utc(2026, 12, 3, 6, 0);
    await db.upsertActivitySummaries([
      (id: 'a1', startedAt: t, summaryJson: '{"id":"a1","summary":true}'),
    ]);
    await db.saveActivityDetailJson('a1', t, '{"id":"a1","detail":true}');

    final summaries = await db.getRecentActivitiesJson(limit: 1);
    final detail = await db.getActivityDetailJson('a1');
    expect(summaries.first, '{"id":"a1","summary":true}');
    expect(detail, '{"id":"a1","detail":true}');
  });

  test('saveActivityStreamJson dan clearAllCache membersihkan seluruh tabel', () async {
    await db.saveHomeSummaryJson('{"appMode":"free"}');
    await db.saveActivityDetailJson(
      'a1',
      DateTime.utc(2026, 12, 3),
      '{"id":"a1"}',
    );
    await db.saveActivityStreamJson('a1', 'mobile', '{"sampleCount":10}');
    await db.savePayloadJson('plan_current', '{"appMode":"free"}');

    expect(await db.getActivityStreamJson('a1'), '{"sampleCount":10}');
    expect(await db.getPayloadJson('plan_current'), '{"appMode":"free"}');

    await db.clearAllCache();

    expect(await db.getHomeSummaryJson(), isNull);
    expect(await db.getRecentActivitiesJson(), isEmpty);
    expect(await db.getActivityDetailJson('a1'), isNull);
    expect(await db.getActivityStreamJson('a1'), isNull);
    expect(await db.getPayloadJson('plan_current'), isNull);
  });

  test('HomeSummary.fromJson aman mem-parsing cache v1.0 tanpa field v1.1', () {
    final legacyPayload = {
      'appMode': 'free',
      'tiles': {
        'recoveryHours': 10,
        'readiness': {'score': 80, 'status': 'optimal', 'statusLabel': 'Optimal'},
        'trainingLoad': {'todayLoad': 30, 'atl': 40, 'ctl': 42, 'tsb': 2},
        'sleepScore': 78,
      },
      'modeTile': {'mode': 'free', 'weeklyDistanceM': 12000},
      'recentActivities': [
        {
          'id': 'a1',
          'startedAt': '2026-12-03T06:00:00Z',
          'distanceM': 8000,
          'elapsedSec': 2600,
          'movingSec': 2580,
          'avgPaceSec': 322,
          'isEstimated': false,
          'pbBadges': <String>[],
        }
      ],
      'syncStatus': {'intervalsConnected': true},
    };

    final parsed = HomeSummary.fromJson(
      jsonDecode(jsonEncode(legacyPayload)) as Map<String, dynamic>,
    );
    expect(parsed.latestActivitySplits, isEmpty);
    expect(parsed.modeTile.dailySuggestion, isNull);
    expect(parsed.tileDetails, isNull);
    expect(parsed.recentActivities.first.displayTitle, 'Lari 8,0 km');
    expect(parsed.recentActivities.first.displayRunType, 'Lari');
  });

  test('HomeSummary menyimpan dan membaca tileDetails dari Drift cache untuk mode offline', () async {
    final payloadWithDetails = {
      'appMode': 'free',
      'tiles': {
        'recoveryHours': 14,
        'readiness': {'score': 78, 'status': 'optimal', 'statusLabel': 'Optimal'},
        'trainingLoad': {'todayLoad': 42, 'atl': 45, 'ctl': 44, 'tsb': -1},
        'sleepScore': 84,
      },
      'tileDetails': {
        'recovery': {
          'baseHours': 18.0,
          'hoursElapsed': 4.0,
          'latestActivityId': 'a1',
          'latestActivityTitle': 'Easy 8 km',
          'latestLoad': 42,
          'insight': 'Tubuh masih dalam fase pemulihan (±14 jam).',
        },
        'readiness': {
          'score': 78,
          'status': 'optimal',
          'weightsUsed': {'tsb': 40, 'sleep': 30, 'rhr': 30},
          'redistributed': false,
          'insight': 'Kesiapan optimal.',
        },
        'trainingLoad': {
          'todayLoad': 42,
          'atl': 45,
          'ctl': 44,
          'tsb': -1,
          'loadRatio': 0.93,
          'formStatus': 'optimal',
          'insight': 'Beban seimbang.',
        },
        'sleep': {
          'score': 84,
          'sleepSec': 27000,
          'date': '2026-12-13',
          'source': 'intervals_icu',
          'recoveryEffectLabel': 'Mempercepat pulih (-10%)',
          'insight': 'Kualitas tidur sangat baik (84).',
        },
      },
      'modeTile': {'mode': 'free', 'weeklyDistanceM': 12000},
      'recentActivities': <dynamic>[],
      'syncStatus': {'intervalsConnected': true},
    };

    await db.saveHomeSummaryJson(jsonEncode(payloadWithDetails));
    final cachedRaw = await db.getHomeSummaryJson();
    expect(cachedRaw, isNotNull);

    final parsed = HomeSummary.fromJson(
      jsonDecode(cachedRaw!) as Map<String, dynamic>,
    );
    expect(parsed.tileDetails, isNotNull);
    expect(parsed.tileDetails!.recovery?.latestActivityTitle, 'Easy 8 km');
    expect(parsed.tileDetails!.readiness?.weightsUsed?.tsb, 40);
    expect(parsed.tileDetails!.trainingLoad?.loadRatio, 0.93);
    expect(parsed.tileDetails!.sleep?.sleepSec, 27000);
  });
}
