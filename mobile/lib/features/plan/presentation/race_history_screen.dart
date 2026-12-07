import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../data/plan_repository.dart';
import '../domain/plan_models.dart';

class RaceHistoryScreen extends ConsumerStatefulWidget {
  const RaceHistoryScreen({super.key});

  @override
  ConsumerState<RaceHistoryScreen> createState() => _RaceHistoryScreenState();
}

class _RaceHistoryScreenState extends ConsumerState<RaceHistoryScreen> {
  List<RaceHistoryItem> _items = const [];
  bool _loading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(planRepositoryProvider);
    final cached = await repo.loadCachedRaces();
    if (!mounted) return;
    if (cached.isNotEmpty) {
      setState(() {
        _items = cached;
        _loading = false;
      });
    }

    try {
      final fresh = await repo.fetchRaces();
      if (!mounted) return;
      setState(() {
        _items = fresh;
        _loading = false;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_items.isEmpty) {
          _errorMessage = extractApiErrorMessage(error);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Riwayat Race',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null && _items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_errorMessage!, style: TextStyle(color: t.hr)),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _load,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: t.accent,
                  onRefresh: _load,
                  child: _items.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text(
                                  'Belum ada race atau training block yang pernah dibuat.',
                                  style: TextStyle(color: t.muted, fontSize: 13.5),
                                ),
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final item = _items[index];
                            final result = item.resultActivity;
                            return Card(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: result != null
                                    ? () =>
                                        context.push('/activities/${result.id}')
                                    : null,
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              item.eventName,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: t.surface2,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border:
                                                  Border.all(color: t.line),
                                            ),
                                            child: Text(
                                              item.statusLabel,
                                              style: TextStyle(
                                                color: t.muted,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${formatDistanceKm(item.eventDistanceM, decimals: 1)} · ${formatShortYmdDate(item.eventDate)} · ${item.methodology.toUpperCase()}',
                                        style: AppTheme.tabularNums(
                                          TextStyle(
                                            color: t.muted,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                      if (result != null) ...[
                                        const SizedBox(height: 10),
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: t.accent
                                                .withValues(alpha: 0.10),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: t.accent
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.emoji_events_outlined,
                                                size: 18,
                                                color: t.accent,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  'Hasil: ${formatDurationClock(result.elapsedSec ?? result.movingSec)} (${formatPace(result.avgPaceSec)})',
                                                  style: AppTheme.tabularNums(
                                                    TextStyle(
                                                      color: t.accent,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              Icon(
                                                Icons.chevron_right,
                                                color: t.accent,
                                                size: 18,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
