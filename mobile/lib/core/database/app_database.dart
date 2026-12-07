import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

class CachedHomeSummaries extends Table {
  TextColumn get id => text().withDefault(const Constant('singleton'))();
  TextColumn get payloadJson => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class CachedActivities extends Table {
  TextColumn get id => text()();
  DateTimeColumn get startedAt => dateTime()();
  TextColumn get summaryJson => text()();
  TextColumn get detailJson => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class CachedActivityStreams extends Table {
  TextColumn get activityId => text()();
  TextColumn get resolution => text()();
  TextColumn get streamJson => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {activityId};
}

class CachedPayloads extends Table {
  TextColumn get cacheKey => text()();
  TextColumn get payloadJson => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {cacheKey};
}

@DriftDatabase(
  tables: [
    CachedHomeSummaries,
    CachedActivities,
    CachedActivityStreams,
    CachedPayloads,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(cachedPayloads);
          }
        },
      );

  Future<String?> getHomeSummaryJson() async {
    final row = await (select(cachedHomeSummaries)
          ..where((t) => t.id.equals('singleton'))
          ..limit(1))
        .getSingleOrNull();
    return row?.payloadJson;
  }

  Future<void> saveHomeSummaryJson(String json) async {
    await into(cachedHomeSummaries).insertOnConflictUpdate(
      CachedHomeSummariesCompanion.insert(
        id: const Value('singleton'),
        payloadJson: json,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<List<String>> getRecentActivitiesJson({
    int limit = 20,
    int offset = 0,
  }) async {
    final rows = await (select(cachedActivities)
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
          ..limit(limit, offset: offset))
        .get();
    return rows.map((r) => r.summaryJson).toList();
  }

  Future<void> upsertActivitySummaries(
    List<({String id, DateTime startedAt, String summaryJson})> items,
  ) async {
    if (items.isEmpty) return;
    final now = DateTime.now().toUtc();
    await transaction(() async {
      for (final item in items) {
        final existing = await (select(cachedActivities)
              ..where((t) => t.id.equals(item.id))
              ..limit(1))
            .getSingleOrNull();
        if (existing == null) {
          await into(cachedActivities).insert(
            CachedActivitiesCompanion.insert(
              id: item.id,
              startedAt: item.startedAt,
              summaryJson: item.summaryJson,
              updatedAt: now,
            ),
          );
        } else {
          await (update(cachedActivities)..where((t) => t.id.equals(item.id)))
              .write(
            CachedActivitiesCompanion(
              startedAt: Value(item.startedAt),
              summaryJson: Value(item.summaryJson),
              updatedAt: Value(now),
            ),
          );
        }
      }
    });
  }

  Future<String?> getActivityDetailJson(String id) async {
    final row = await (select(cachedActivities)
          ..where((t) => t.id.equals(id))
          ..limit(1))
        .getSingleOrNull();
    return row?.detailJson;
  }

  Future<void> saveActivityDetailJson(
    String id,
    DateTime startedAt,
    String detailJson,
  ) async {
    final now = DateTime.now().toUtc();
    final existing = await (select(cachedActivities)
          ..where((t) => t.id.equals(id))
          ..limit(1))
        .getSingleOrNull();
    if (existing == null) {
      await into(cachedActivities).insert(
        CachedActivitiesCompanion.insert(
          id: id,
          startedAt: startedAt,
          summaryJson: detailJson,
          detailJson: Value(detailJson),
          updatedAt: now,
        ),
      );
    } else {
      await (update(cachedActivities)..where((t) => t.id.equals(id))).write(
        CachedActivitiesCompanion(
          startedAt: Value(startedAt),
          detailJson: Value(detailJson),
          updatedAt: Value(now),
        ),
      );
    }
  }

  Future<String?> getActivityStreamJson(String activityId) async {
    final row = await (select(cachedActivityStreams)
          ..where((t) => t.activityId.equals(activityId))
          ..limit(1))
        .getSingleOrNull();
    return row?.streamJson;
  }

  Future<void> saveActivityStreamJson(
    String activityId,
    String resolution,
    String streamJson,
  ) async {
    await into(cachedActivityStreams).insertOnConflictUpdate(
      CachedActivityStreamsCompanion.insert(
        activityId: activityId,
        resolution: resolution,
        streamJson: streamJson,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<String?> getPayloadJson(String key) async {
    final row = await (select(cachedPayloads)
          ..where((t) => t.cacheKey.equals(key))
          ..limit(1))
        .getSingleOrNull();
    return row?.payloadJson;
  }

  Future<void> savePayloadJson(String key, String json) async {
    await into(cachedPayloads).insertOnConflictUpdate(
      CachedPayloadsCompanion.insert(
        cacheKey: key,
        payloadJson: json,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> clearAllCache() async {
    await transaction(() async {
      await delete(cachedHomeSummaries).go();
      await delete(cachedActivities).go();
      await delete(cachedActivityStreams).go();
      await delete(cachedPayloads).go();
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'running_track.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
