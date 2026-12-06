const _dayNames = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String formatDistanceKm(num? distanceM, {int decimals = 2}) {
  if (distanceM == null || distanceM <= 0) return '0,00 km';
  final km = distanceM / 1000.0;
  return '${km.toStringAsFixed(decimals).replaceAll('.', ',')} km';
}

String formatDistanceNumber(num? distanceM, {int decimals = 2}) {
  if (distanceM == null || distanceM <= 0) return '0,00';
  final km = distanceM / 1000.0;
  return km.toStringAsFixed(decimals).replaceAll('.', ',');
}

String formatPace(num? paceSec, {bool includeUnit = true}) {
  if (paceSec == null || paceSec <= 0 || paceSec.isNaN || paceSec.isInfinite) {
    return '—';
  }
  final rounded = paceSec.round();
  final mins = rounded ~/ 60;
  final secs = (rounded % 60).toString().padLeft(2, '0');
  return includeUnit ? '$mins:$secs /km' : '$mins:$secs';
}

String formatDuration(num? totalSec) {
  if (totalSec == null || totalSec <= 0) return '0d';
  final s = totalSec.round();
  final hours = s ~/ 3600;
  final mins = (s % 3600) ~/ 60;
  final secs = s % 60;
  if (hours > 0) {
    return '${hours}j ${mins.toString().padLeft(2, '0')}m';
  }
  if (mins > 0) {
    return '${mins}m ${secs.toString().padLeft(2, '0')}d';
  }
  return '${secs}d';
}

String formatDurationClock(num? totalSec) {
  if (totalSec == null || totalSec < 0) return '0:00';
  final s = totalSec.round();
  final hours = s ~/ 3600;
  final mins = (s % 3600) ~/ 60;
  final secs = s % 60;
  if (hours > 0) {
    return '$hours:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
  return '$mins:${secs.toString().padLeft(2, '0')}';
}

String formatDateShort(DateTime dt) {
  final local = dt.toLocal();
  final dayName = _dayNames[local.weekday - 1];
  final monthName = _monthNames[local.month - 1];
  return '$dayName, ${local.day} $monthName';
}

String formatDateFull(DateTime dt) {
  final local = dt.toLocal();
  final dayName = _dayNames[local.weekday - 1];
  final monthName = _monthNames[local.month - 1];
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$dayName, ${local.day} $monthName ${local.year} · $hh:$mm';
}

String formatRecoveryHours(num? hours) {
  if (hours == null || hours <= 0.5) return 'Pulih';
  return '±${hours.round()} jam';
}

String formatElevation(num? meters) {
  if (meters == null) return '—';
  return '+${meters.round()} m';
}

int? parsePaceInput(String mmSs) {
  final trimmed = mmSs.trim();
  if (trimmed.isEmpty) return null;
  final parts = trimmed.split(':');
  if (parts.length != 2) return null;
  final mins = int.tryParse(parts[0]);
  final secs = int.tryParse(parts[1]);
  if (mins == null || secs == null || mins < 2 || mins > 12 || secs < 0 || secs > 59) {
    return null;
  }
  return mins * 60 + secs;
}

String formatRelativeSyncTime(DateTime? lastSyncAt, {DateTime? now}) {
  if (lastSyncAt == null) return 'Belum sinkron';
  final ref = now ?? DateTime.now();
  final diff = ref.difference(lastSyncAt.toLocal());
  if (diff.inSeconds < 60) return 'Sinkron baru saja';
  if (diff.inMinutes < 60) return 'Sinkron ${diff.inMinutes} mnt lalu';
  if (diff.inHours < 24) return 'Sinkron ${diff.inHours} jam lalu';
  return 'Sinkron ${diff.inDays} hr lalu';
}

DateTime isoWeekStartLocal(DateTime dt) {
  final local = dt.toLocal();
  final dateOnly = DateTime(local.year, local.month, local.day);
  return dateOnly.subtract(Duration(days: dateOnly.weekday - 1));
}

String formatWeekRange(DateTime isoMonday) {
  final start = DateTime(isoMonday.year, isoMonday.month, isoMonday.day);
  final end = start.add(const Duration(days: 6));
  final startMonth = _monthNames[start.month - 1];
  final endMonth = _monthNames[end.month - 1];
  if (start.month == end.month && start.year == end.year) {
    return 'Minggu ${start.day}–${end.day} $endMonth';
  }
  return 'Minggu ${start.day} $startMonth–${end.day} $endMonth';
}

String formatEstimatedFinish(num? totalSec) {
  if (totalSec == null || totalSec <= 0) return '—';
  final roundedMins = (totalSec / 60).round();
  final hours = roundedMins ~/ 60;
  final mins = (roundedMins % 60).toString().padLeft(2, '0');
  return '$hours:$mins';
}

String formatShortYmdDate(String ymd) {
  final parsed = DateTime.tryParse('${ymd}T00:00:00');
  if (parsed == null) return ymd;
  return formatDateShort(parsed);
}

