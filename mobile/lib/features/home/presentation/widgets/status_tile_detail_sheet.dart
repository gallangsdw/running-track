import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/home_models.dart';

enum StatusTileKind { recovery, readiness, trainingLoad, sleep }

Future<void> showStatusTileDetailSheet(
  BuildContext context, {
  required StatusTileKind kind,
  required HomeTiles? tiles,
  required HomeTileDetails? tileDetails,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatusTileDetailSheet(
      kind: kind,
      tiles: tiles,
      tileDetails: tileDetails,
    ),
  );
}

class StatusTileDetailSheet extends StatelessWidget {
  const StatusTileDetailSheet({
    required this.kind,
    required this.tiles,
    required this.tileDetails,
    super.key,
  });

  final StatusTileKind kind;
  final HomeTiles? tiles;
  final HomeTileDetails? tileDetails;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final view = _buildViewData(t);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: view.accentColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      view.badgeLabel,
                      style: AppTheme.tabularNums(
                        TextStyle(
                          color: view.accentColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                view.title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),

              // 1. Apa maksud metrik ini?
              _SectionTitle('APA MAKSUD METRIK INI?', t: t),
              const SizedBox(height: 6),
              Text(
                view.meaning,
                style: TextStyle(
                  color: t.text,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),

              // 2. Datanya & perhitungannya dari mana?
              _SectionTitle('DATANYA & PERHITUNGANNYA DARI MANA?', t: t),
              const SizedBox(height: 8),
              if (view.sourceSummary != null) ...[
                Text(
                  view.sourceSummary!,
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (view.breakdownRows.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: t.surface2,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: t.line),
                  ),
                  child: Text(
                    view.emptyCalculationText ??
                        'Data rincian belum tersedia saat ini.',
                    style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
                  ),
                )
              else
                ...view.breakdownRows.map(
                  (row) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: t.surface2,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: t.line),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                row.label,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (row.note != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  row.note!,
                                  style: TextStyle(
                                    color: t.muted,
                                    fontSize: 11.5,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          row.value,
                          style: AppTheme.tabularNums(
                            TextStyle(
                              color: row.valueColor ?? t.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (view.extraBanner != null) ...[
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: t.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: t.warning.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    view.extraBanner!,
                    style: TextStyle(
                      color: t.warning,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // 3. Insight & saran saat ini
              _SectionTitle('INSIGHT & SARAN SAAT INI', t: t),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: view.accentColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: view.accentColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  view.insight,
                  style: TextStyle(
                    color: t.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _TileSheetViewData _buildViewData(AppColorTokens t) {
    switch (kind) {
      case StatusTileKind.recovery:
        return _buildRecoveryView(t);
      case StatusTileKind.readiness:
        return _buildReadinessView(t);
      case StatusTileKind.trainingLoad:
        return _buildTrainingLoadView(t);
      case StatusTileKind.sleep:
        return _buildSleepView(t);
    }
  }

  _TileSheetViewData _buildRecoveryView(AppColorTokens t) {
    final hours = tiles?.recoveryHours;
    final detail = tileDetails?.recovery;
    final badge = hours == null
        ? 'Belum tersedia'
        : (hours <= 0.5 ? 'Pulih' : '${hours.round()} jam');
    final accent = hours == null
        ? t.muted
        : (hours <= 0.5 ? t.accent : (hours >= 24 ? t.z4 : t.pace));

    final rows = <_BreakdownRow>[];
    if (detail != null && detail.latestActivityId != null) {
      rows.add(
        _BreakdownRow(
          label: 'Aktivitas pemicu terakhir',
          value: detail.latestLoad != null
              ? 'Load ${detail.latestLoad!.round()}'
              : 'Tercatat',
          note: detail.latestActivityTitle ?? 'Sesi lari terakhir',
        ),
      );
      if (detail.baseHours != null) {
        rows.add(
          _BreakdownRow(
            label: 'BaseHours awal',
            value: '${detail.baseHours!.toStringAsFixed(1)} jam',
            note: 'Dari Load lari terakhir + penalti Z4+Z5 & HR Drift.',
          ),
        );
      }
      if (detail.z4PlusZ5Min != null) {
        rows.add(
          _BreakdownRow(
            label: 'Durasi intensitas tinggi (Z4+Z5)',
            value: '${detail.z4PlusZ5Min!.toStringAsFixed(1)} mnt',
            note: 'Menambah durasi pemulihan pada zona ambang & VO2 Max.',
          ),
        );
      }
      if (detail.hrDriftPct != null) {
        rows.add(
          _BreakdownRow(
            label: 'HR Drift',
            value: '${detail.hrDriftPct!.toStringAsFixed(1)}%',
            note: 'Kenaikan detak jantung di pace konstan menandakan stres.',
          ),
        );
      }
      if (detail.sleepModifierPct != null && detail.sleepModifierPct != 0) {
        final mod = detail.sleepModifierPct!.round();
        rows.add(
          _BreakdownRow(
            label: 'Modulasi Sleep Score',
            value: '${mod > 0 ? '+' : ''}$mod%',
            valueColor: mod < 0 ? t.accent : t.warning,
            note: 'Skor tidur ≥ 80 kurangi 10%; < 60 tambah 15%.',
          ),
        );
      }
      if (detail.hoursElapsed != null) {
        rows.add(
          _BreakdownRow(
            label: 'Waktu berlalu sejak selesai',
            value: '${detail.hoursElapsed!.toStringAsFixed(1)} jam',
            note: 'Sisa waktu pulih meluruh bertahap tiap jam.',
          ),
        );
      }
    }

    final fallbackInsight = () {
      if (hours == null || (detail != null && detail.latestActivityId == null)) {
        return 'Belum ada aktivitas lari tercatat. Mulai lari ringan untuk melihat estimasi waktu pulih.';
      }
      if (hours <= 0.5) {
        return 'Pemulihan penuh tercapai. Kamu siap menjalani sesi latihan berkualitas atau intensitas sesuai jadwal.';
      }
      if (hours < 12) {
        return 'Sisa pemulihan ringan (±${hours.round()} jam). Lari santai Z1–Z2 sudah aman dilakukan hari ini.';
      }
      if (hours < 24) {
        return 'Tubuh masih dalam fase pemulihan (±${hours.round()} jam). Prioritaskan lari pemulihan Z1–Z2 atau istirahat aktif.';
      }
      return 'Beban lari terakhir masih terasa (±${hours.round()} jam). Disarankan istirahat atau lari sangat ringan Z1–Z2.';
    }();

    return _TileSheetViewData(
      title: 'Recovery Time',
      badgeLabel: badge,
      accentColor: accent,
      meaning:
          'Estimasi sisa waktu yang dibutuhkan tubuh untuk pulih ke kondisi siap menerima sesi latihan berkualitas berikutnya.',
      sourceSummary:
          'Dihitung dari beban sesi lari terakhir, durasi di zona Z4+Z5, HR Drift, modulasi kualitas tidur, dan peluruhan waktu per jam sejak lari selesai.',
      breakdownRows: rows,
      emptyCalculationText:
          'Belum ada aktivitas lari terbaru untuk menghitung estimasi waktu pulih.',
      insight: detail?.insight ?? fallbackInsight,
    );
  }

  _TileSheetViewData _buildReadinessView(AppColorTokens t) {
    final readiness = tiles?.readiness;
    final detail = tileDetails?.readiness;
    final score = detail?.score ?? readiness?.score;
    final status = detail?.status ?? readiness?.status;
    final accent = t.readinessColor(status);
    final badge = score != null
        ? '${readiness?.statusLabel ?? _readinessStatusLabel(status)} · $score/100'
        : 'Belum tersedia';

    final rows = <_BreakdownRow>[];
    if (score != null && detail != null) {
      final w = detail.weightsUsed;
      rows.add(
        _BreakdownRow(
          label: 'Form / TSB (${w?.tsb ?? 40}%)',
          value: detail.tsbScore != null
              ? '${detail.tsbScore!.round()}/100'
              : '—',
          note: detail.tsb != null
              ? 'TSB saat ini ${detail.tsb! >= 0 ? '+' : ''}${detail.tsb!.toStringAsFixed(1)} (keseimbangan CTL vs ATL).'
              : null,
        ),
      );
      rows.add(
        _BreakdownRow(
          label: 'Sleep Score (${w?.sleep ?? 30}%)',
          value: detail.sleepScore != null ? '${detail.sleepScore}/100' : '—',
          note: detail.sleepScore == null
              ? 'Data tidur belum masuk; bobot dialihkan ke komponen tersedia.'
              : 'Kualitas tidur terbaru dari wellness.',
        ),
      );
      rows.add(
        _BreakdownRow(
          label: 'Deviasi RHR (${w?.rhr ?? 30}%)',
          value: detail.rhrScore != null
              ? '${detail.rhrScore!.round()}/100'
              : '—',
          note: detail.rhrToday != null && detail.rhrBaseline14d != null
              ? 'RHR hari ini ${detail.rhrToday} bpm vs baseline 14 hari ${detail.rhrBaseline14d} bpm (${detail.rhrDelta != null && detail.rhrDelta! >= 0 ? '+' : ''}${detail.rhrDelta ?? 0}).'
              : 'Data RHR belum tersedia.',
        ),
      );
    } else if (score != null) {
      rows.add(
        _BreakdownRow(
          label: 'Skor Kesiapan (0–100)',
          value: '$score/100',
          note: 'Ambang: Optimal ≥ 75, Cukup 50–74, Perlu pulih < 50.',
        ),
      );
    }

    final fallbackInsight = () {
      if (score == null) {
        return 'Data kesiapan belum tersedia. Hubungkan atau sinkronkan data latihan dan wellness terbaru.';
      }
      if (status == 'optimal' || score >= 75) {
        return 'Kesiapan optimal. Tubuh berada dalam kondisi baik untuk sesi berkualitas seperti Threshold atau Long Run.';
      }
      if (status == 'cukup' || score >= 50) {
        return 'Kesiapan cukup. Pertahankan intensitas aerobik (Z2–Z3) dan hindari lonjakan beban berlebih hari ini.';
      }
      return 'Kesiapan menurun. Prioritaskan istirahat, tidur cukup, atau lari pemulihan sangat ringan.';
    }();

    return _TileSheetViewData(
      title: 'Readiness',
      badgeLabel: badge,
      accentColor: accent,
      meaning:
          'Skor kesiapan harian (0–100) untuk menilai seberapa siap tubuh menerima beban latihan hari ini. Kategori: Optimal (≥ 75), Cukup (50–74), Perlu pulih (< 50).',
      sourceSummary:
          'Gabungan berbobot dari Form/TSB (40%), Sleep Score (30%), dan deviasi RHR terhadap baseline 14 hari (30%).',
      breakdownRows: rows,
      emptyCalculationText:
          'Data kesiapan belum tersedia karena belum ada metrik latihan dan wellness terbaru.',
      extraBanner: detail?.redistributed == true
          ? 'Bobot komponen diredistribusi otomatis karena sebagian data tidur atau RHR hari ini belum tersedia.'
          : null,
      insight: detail?.insight ?? fallbackInsight,
    );
  }

  _TileSheetViewData _buildTrainingLoadView(AppColorTokens t) {
    final load = tiles?.trainingLoad;
    final detail = tileDetails?.trainingLoad;
    final todayLoad = detail?.todayLoad ?? load?.todayLoad;
    final atl = detail?.atl ?? load?.atl;
    final ctl = detail?.ctl ?? load?.ctl;
    final tsb = detail?.tsb ?? load?.tsb;

    final badge = todayLoad != null && atl != null
        ? '${todayLoad.round()} / ${atl.round()}'
        : '— / —';

    final rows = <_BreakdownRow>[];
    if (todayLoad != null && atl != null && ctl != null && tsb != null) {
      rows.add(
        _BreakdownRow(
          label: 'Beban Hari Ini (rTSS / hrTSS)',
          value: '${todayLoad.round()}',
          note: 'Akumulasi skor stres seluruh lari yang tercatat hari ini.',
        ),
      );
      rows.add(
        _BreakdownRow(
          label: 'Fatigue · ATL (7 hari)',
          value: atl.toStringAsFixed(1),
          note: 'Rata-rata beban akut 7 hari terakhir.',
        ),
      );
      rows.add(
        _BreakdownRow(
          label: 'Fitness · CTL (42 hari)',
          value: ctl.toStringAsFixed(1),
          note: 'Fondasi kebugaran kronis 42 hari terakhir.',
        ),
      );
      rows.add(
        _BreakdownRow(
          label: 'Form · TSB (CTL − ATL)',
          value: '${tsb >= 0 ? '+' : ''}${tsb.toStringAsFixed(1)}',
          note: 'Status: ${_formStatusLabel(detail?.formStatus, tsb)}.',
        ),
      );
      if (detail?.loadRatio != null) {
        rows.add(
          _BreakdownRow(
            label: 'Rasio Beban Hari Ini / ATL',
            value: '${detail!.loadRatio!.toStringAsFixed(2)}×',
            note: 'Seimbang di kisaran 0,80–1,30× rata-rata 7 hari.',
          ),
        );
      }
    }

    final fallbackInsight = () {
      if (todayLoad == null || atl == null) {
        return 'Belum ada beban latihan tercatat dalam 7 hari terakhir. Mulailah dengan volume ringan yang konsisten.';
      }
      if (atl == 0 && todayLoad == 0) {
        return 'Belum ada beban latihan tercatat dalam 7 hari terakhir. Mulailah dengan volume ringan yang konsisten.';
      }
      if (todayLoad == 0) {
        return 'Belum ada beban latihan hari ini. Rata-rata beban 7 hari (ATL) saat ini ${atl.round()} dengan form ${_formStatusLabel(detail?.formStatus, tsb ?? 0)}.';
      }
      final ratio = atl > 0 ? todayLoad / atl : 1.0;
      if (ratio > 1.3) {
        return 'Beban hari ini (${todayLoad.round()}) jauh di atas rata-rata 7 hari (ATL ${atl.round()}). Pastikan pemulihan cukup sebelum sesi berat berikutnya.';
      }
      if (ratio >= 0.8) {
        return 'Beban hari ini (${todayLoad.round()}) seimbang dengan rata-rata 7 hari (ATL ${atl.round()}), menjaga ritme latihan tetap stabil.';
      }
      return 'Beban hari ini (${todayLoad.round()}) lebih ringan dari rata-rata 7 hari (ATL ${atl.round()}), membantu menurunkan kelelahan.';
    }();

    return _TileSheetViewData(
      title: 'Training Load',
      badgeLabel: badge,
      accentColor: t.fatigue,
      meaning:
          'Format "Hari Ini / ATL" membandingkan total stres latihan hari ini dengan rata-rata beban 7 hari terakhir (ATL), dalam konteks kebugaran 42 hari (CTL) dan Form (TSB).',
      sourceSummary:
          'Dihitung dari rTSS (atau hrTSS saat pace tidak tersedia) setiap aktivitas lari dan dirata-ratakan pada model beban 7 hari (ATL) vs 42 hari (CTL).',
      breakdownRows: rows,
      emptyCalculationText:
          'Belum ada data beban latihan yang tersinkronkan.',
      insight: detail?.insight ?? fallbackInsight,
    );
  }

  _TileSheetViewData _buildSleepView(AppColorTokens t) {
    final score = tileDetails?.sleep?.score ?? tiles?.sleepScore;
    final detail = tileDetails?.sleep;
    final accent = score != null ? t.z1 : t.muted;
    final badge = score != null ? 'Skor $score' : '—';

    final rows = <_BreakdownRow>[];
    if (score != null) {
      rows.add(
        _BreakdownRow(
          label: 'Skor Tidur Terbaru',
          value: '$score / 100',
          note: detail?.date != null
              ? 'Rekaman tanggal ${formatShortYmdDate(detail!.date!)} (${_sourceLabel(detail.source)}).'
              : 'Sumber: Huawei Health → Intervals.icu.',
        ),
      );
      if (detail?.sleepSec != null && detail!.sleepSec! > 0) {
        rows.add(
          _BreakdownRow(
            label: 'Durasi Tidur',
            value: _formatSleepDuration(detail.sleepSec!),
            note: 'Target ideal pemulihan pelari adalah 7–9 jam per malam.',
          ),
        );
      }
      rows.add(
        const _BreakdownRow(
          label: 'Bobot ke Readiness',
          value: '30%',
          note: 'Memengaruhi 30% skor kesiapan harian bila tersedia.',
        ),
      );
      rows.add(
        _BreakdownRow(
          label: 'Efek ke Recovery Time',
          value: detail?.recoveryEffectLabel ??
              (score >= 80
                  ? 'Mempercepat pulih (-10%)'
                  : (score < 60 ? 'Perlu ekstra pulih (+15%)' : 'Netral (0%)')),
          note: 'Skor ≥ 80 mengurangi sisa jam pulih 10%; < 60 menambah 15%.',
        ),
      );
    }

    final fallbackInsight = () {
      if (score == null) {
        return 'Data tidur hari ini belum masuk dari Huawei Health / Intervals.icu. Tarik ke bawah untuk menyinkronkan wellness terbaru.';
      }
      if (score >= 80) {
        return 'Kualitas tidur sangat baik ($score). Membantu mempercepat pemulihan (-10% sisa jam pulih) dan menjaga kesiapan.';
      }
      if (score >= 60) {
        return 'Kualitas tidur cukup baik ($score). Pertahankan jam tidur teratur untuk mendukung adaptasi latihan.';
      }
      return 'Kualitas tidur masih rendah ($score). Sistem menambah +15% waktu pulih; hindari sesi intensitas tinggi hari ini.';
    }();

    return _TileSheetViewData(
      title: 'Sleep Score',
      badgeLabel: badge,
      accentColor: accent,
      meaning:
          'Skor kualitas dan durasi tidur malam terakhir yang menjadi penentu utama efisiensi pemulihan serta kesiapan latihan.',
      sourceSummary:
          'Disinkronkan dari Huawei Health melalui wellness Intervals.icu dan dipakai sebagai komponen Readiness (30%) serta modulasi Recovery Time.',
      breakdownRows: rows,
      emptyCalculationText:
          'Data tidur terbaru belum tersedia (—). Pastikan jam tangan menyinkronkan data tidur ke Huawei Health & Intervals.icu.',
      insight: detail?.insight ?? fallbackInsight,
    );
  }

  String _readinessStatusLabel(String? status) {
    switch (status) {
      case 'optimal':
        return 'Optimal';
      case 'cukup':
        return 'Cukup';
      case 'perlu_pulih':
        return 'Perlu pulih';
      default:
        return 'Belum tersedia';
    }
  }

  String _formStatusLabel(String? formStatus, double tsb) {
    switch (formStatus) {
      case 'fresh':
      case 'segar':
        return 'Segar';
      case 'fatigued':
      case 'lelah':
        return 'Lelah';
      case 'optimal':
        return 'Optimal';
      default:
        if (tsb >= 5) return 'Segar';
        if (tsb < -15) return 'Lelah';
        return 'Optimal';
    }
  }

  String _sourceLabel(String? source) {
    if (source == 'intervals_icu') return 'Huawei Health → Intervals.icu';
    if (source == null || source.isEmpty) return 'Intervals.icu';
    return source;
  }

  String _formatSleepDuration(int sec) {
    final totalMin = (sec / 60).round();
    final hours = totalMin ~/ 60;
    final mins = totalMin % 60;
    return '$hours jam ${mins.toString().padLeft(2, '0')} mnt';
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {required this.t});

  final String text;
  final AppColorTokens t;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: t.muted,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
      ),
    );
  }
}

class _BreakdownRow {
  const _BreakdownRow({
    required this.label,
    required this.value,
    this.note,
    this.valueColor,
  });

  final String label;
  final String value;
  final String? note;
  final Color? valueColor;
}

class _TileSheetViewData {
  const _TileSheetViewData({
    required this.title,
    required this.badgeLabel,
    required this.accentColor,
    required this.meaning,
    required this.breakdownRows,
    required this.insight,
    this.sourceSummary,
    this.emptyCalculationText,
    this.extraBanner,
  });

  final String title;
  final String badgeLabel;
  final Color accentColor;
  final String meaning;
  final String? sourceSummary;
  final List<_BreakdownRow> breakdownRows;
  final String? emptyCalculationText;
  final String? extraBanner;
  final String insight;
}
