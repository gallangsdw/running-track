import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/activity_detail_models.dart';

class TechnicalDetailsSection extends StatefulWidget {
  const TechnicalDetailsSection({required this.detail, super.key});

  final ActivityDetail detail;

  @override
  State<TechnicalDetailsSection> createState() =>
      _TechnicalDetailsSectionState();
}

class _TechnicalDetailsSectionState extends State<TechnicalDetailsSection> {
  bool _showTechnical = false;
  bool _showGlossary = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final d = widget.detail;
    final showHrDrift = !d.isEstimated && d.hrDriftPct != null;
    final isStrength = d.isStrength;

    return Column(
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              InkWell(
                onTap: () => setState(() => _showTechnical = !_showTechnical),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isStrength
                              ? 'Detail teknis · 5 metrik'
                              : 'Detail teknis · ${showHrDrift ? 9 : 8} metrik',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        _showTechnical
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: t.muted,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showTechnical) ...[
                Divider(color: t.line, height: 1),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: isStrength
                        ? [
                            _MetricCell(
                              label: 'Durasi Aktif',
                              value: formatDurationClock(d.movingSec),
                            ),
                            _MetricCell(
                              label: 'Total Waktu',
                              value: formatDurationClock(d.elapsedSec),
                            ),
                            _MetricCell(
                              label: 'HR Rata-rata',
                              value: d.avgHr != null ? '${d.avgHr} bpm' : '—',
                              color: d.avgHr != null ? t.hr : t.muted,
                            ),
                            _MetricCell(
                              label: 'HR Maks',
                              value: d.maxHr != null ? '${d.maxHr} bpm' : '—',
                              color: d.maxHr != null ? t.hr : t.muted,
                            ),
                            _MetricCell(
                              label: 'hrTSS',
                              value: d.hrtss != null
                                  ? d.hrtss!.round().toString()
                                  : '—',
                              color: d.hrtss != null ? t.fatigue : t.muted,
                            ),
                          ]
                        : [
                            _MetricCell(
                              label: 'GAP',
                              value: formatPace(d.gapSec),
                              color: t.pace,
                            ),
                            _MetricCell(
                              label: 'NGP',
                              value: formatPace(d.ngpSec),
                              color: t.pace,
                            ),
                            _MetricCell(
                              label: 'rTSS',
                              value: d.rtss != null
                                  ? d.rtss!.round().toString()
                                  : '—',
                            ),
                            _MetricCell(
                              label: 'hrTSS',
                              value: d.hrtss != null
                                  ? d.hrtss!.round().toString()
                                  : '—',
                              color: d.hrtss != null ? t.hr : t.muted,
                            ),
                            if (showHrDrift)
                              _MetricCell(
                                label: 'HR Drift',
                                value: '${d.hrDriftPct!.toStringAsFixed(1)}%',
                                color: d.hrDriftPct! >= 5 ? t.z4 : t.accent,
                              ),
                            _MetricCell(
                              label: 'Efficiency Factor',
                              value: d.efficiencyFactor != null
                                  ? d.efficiencyFactor!.toStringAsFixed(2)
                                  : '—',
                            ),
                            _MetricCell(
                              label: 'Intensity Factor',
                              value: d.intensityFactor != null
                                  ? d.intensityFactor!.toStringAsFixed(2)
                                  : '—',
                            ),
                            _MetricCell(
                              label: 'Elevasi Naik',
                              value: formatElevation(d.elevGainM),
                            ),
                            _MetricCell(
                              label: 'Avg Cadence',
                              value: d.avgCadence != null
                                  ? '${d.avgCadence} spm'
                                  : '—',
                            ),
                          ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              InkWell(
                onTap: () => setState(() => _showGlossary = !_showGlossary),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isStrength
                              ? 'Penjelasan · 2 istilah'
                              : 'Penjelasan · 6 istilah',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        _showGlossary
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: t.muted,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showGlossary) ...[
                Divider(color: t.line, height: 1),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: isStrength
                        ? const [
                            _GlossaryItem(
                              term: 'hrTSS (Heart Rate Training Stress Score)',
                              desc:
                                  'Skor beban latihan berbasis detak jantung dan durasi sesi terhadap ambang LTHR Anda.',
                            ),
                            _GlossaryItem(
                              term: 'Zona HR (% LTHR)',
                              desc:
                                  'Distribusi waktu detak jantung di tiap zona intensitas (Z1–Z5) selama sesi strength berlangsung.',
                              isLast: true,
                            ),
                          ]
                        : const [
                            _GlossaryItem(
                              term: 'GAP (Grade Adjusted Pace)',
                              desc:
                                  'Perkiraan pace setara di jalan datar setelah memperhitungkan tanjakan dan turunan.',
                            ),
                            _GlossaryItem(
                              term: 'NGP (Normalized Graded Pace)',
                              desc:
                                  'Rata-rata bobot pace dari variasi kecepatan dan elevasi, menjadi dasar perhitungan rTSS.',
                            ),
                            _GlossaryItem(
                              term: 'rTSS & hrTSS',
                              desc:
                                  'Skor beban latihan dari kecepatan/pace (rTSS) dan detak jantung (hrTSS) relatif terhadap ambang Anda.',
                            ),
                            _GlossaryItem(
                              term: 'HR Drift (Decoupling)',
                              desc:
                                  'Persentase kenaikan detak jantung pada pace yang relatif stabil. Nilai > 5% menandakan kelelahan aerobik atau dehidrasi.',
                            ),
                            _GlossaryItem(
                              term: 'Efficiency Factor (EF)',
                              desc:
                                  'Rasio kecepatan terhadap detak jantung. Tren EF yang naik pada lari santai menunjukkan kebugaran aerobik membaik.',
                            ),
                            _GlossaryItem(
                              term: 'Intensity Factor (IF)',
                              desc:
                                  'Perbandingan intensitas sesi terhadap Threshold Pace Anda (1.00 = tepat di kecepatan ambang).',
                              isLast: true,
                            ),
                          ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox(
      width: 145,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: t.muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTheme.tabularNums(
              TextStyle(
                color: color ?? t.text,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlossaryItem extends StatelessWidget {
  const _GlossaryItem({
    required this.term,
    required this.desc,
    this.isLast = false,
  });

  final String term;
  final String desc;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            term,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            desc,
            style: TextStyle(color: t.muted, fontSize: 12.5, height: 1.4),
          ),
        ],
      ),
    );
  }
}
