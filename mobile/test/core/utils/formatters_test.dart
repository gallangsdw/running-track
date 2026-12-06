import 'package:flutter_test/flutter_test.dart';
import 'package:running_track/core/utils/formatters.dart';

void main() {
  group('formatters', () {
    test('formatDistanceKm memformat meter menjadi km dengan koma', () {
      expect(formatDistanceKm(10420), '10,42 km');
      expect(formatDistanceKm(0), '0,00 km');
      expect(formatDistanceKm(5000, decimals: 1), '5,0 km');
    });

    test('formatPace memformat detik per km ke mm:ss /km', () {
      expect(formatPace(312), '5:12 /km');
      expect(formatPace(245, includeUnit: false), '4:05');
      expect(formatPace(null), '—');
      expect(formatPace(0), '—');
    });

    test('formatDuration dan formatDurationClock memformat durasi', () {
      expect(formatDuration(3252), '54m 12d');
      expect(formatDuration(4320), '1j 12m');
      expect(formatDurationClock(3252), '54:12');
      expect(formatDurationClock(3665), '1:01:05');
    });

    test('formatRecoveryHours dan formatElevation', () {
      expect(formatRecoveryHours(0.2), 'Pulih');
      expect(formatRecoveryHours(18.4), '±18 jam');
      expect(formatElevation(124), '+124 m');
      expect(formatElevation(null), '—');
    });

    test('parsePaceInput mengonversi mm:ss ke detik atau null jika tidak valid', () {
      expect(parsePaceInput('4:45'), 285);
      expect(parsePaceInput('5:00'), 300);
      expect(parsePaceInput('invalid'), isNull);
      expect(parsePaceInput('1:30'), isNull);
      expect(parsePaceInput('4:75'), isNull);
    });

    test('formatRelativeSyncTime, formatWeekRange, dan formatEstimatedFinish', () {
      final now = DateTime(2026, 12, 6, 12, 0);
      expect(formatRelativeSyncTime(null, now: now), 'Belum sinkron');
      expect(
        formatRelativeSyncTime(DateTime(2026, 12, 6, 11, 58), now: now),
        'Sinkron 2 mnt lalu',
      );
      expect(
        formatWeekRange(DateTime(2026, 11, 18)),
        'Minggu 18–24 Nov',
      );
      expect(
        formatWeekRange(DateTime(2026, 11, 30)),
        'Minggu 30 Nov–6 Des',
      );
      expect(formatEstimatedFinish(6900), '1:55');
      expect(formatEstimatedFinish(null), '—');
    });
  });
}
