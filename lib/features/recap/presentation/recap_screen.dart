import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/database/zynk_database.dart';
import '../../../core/models/music_source.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/source_badge.dart';
import '../controller/recap_controller.dart';

class RecapScreen extends ConsumerWidget {
  const RecapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(recapPeriodProvider);
    final summaryAsync = ref.watch(recapControllerProvider);
    final themeState = ref.watch(zynkThemeProvider);

    return summaryAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Erro ao carregar Recap: $err')),
      data: (summary) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 120),
          children: [
            // Hero Banner (Vibrant Aura Card — zero heavy blur/loops)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  colors: [
                    themeState.accent.withValues(alpha: 0.34),
                    themeState.secondaryAccent.withValues(alpha: 0.24),
                    themeState.preset.surface,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(
                  color: themeState.accent.withValues(alpha: 0.42),
                ),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 16,
                spacing: 16,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: themeState.accent.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'ZYNK RECAP • TEMPO REAL',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                                color: themeState.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (summary.totalPlays > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: themeState.secondaryAccent
                                    .withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                _musicalVibeLabel(summary),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: themeState.secondaryAccent,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Seu resumo musical (${period.label})',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Contabiliza exatamente os minutos que você realmente ouviu (mín. 15s por faixa).',
                        style: TextStyle(color: themeState.preset.textSecondary),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: summary.totalPlays == 0
                            ? null
                            : () => _openStoriesModal(
                                  context,
                                  summary,
                                  themeState,
                                ),
                        style: FilledButton.styleFrom(
                          backgroundColor: themeState.accent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        icon: const Icon(Icons.auto_awesome_rounded),
                        label: const Text(
                          'Ver Modo Stories',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (summary.totalPlays > 0)
                        IconButton(
                          tooltip: 'Zerar meu Recap',
                          onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Zerar Recap?'),
                                content: const Text(
                                  'Isso limpa seu histórico de estatísticas neste aparelho para começar do zero.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancelar'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Zerar'),
                                  ),
                                ],
                              ),
                            );
                            if (confirm == true) {
                              await ZynkDatabase.instance.clearPlayEvents();
                              ref.invalidate(recapControllerProvider);
                            }
                          },
                          icon: const Icon(Icons.restart_alt_rounded),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Period Chips
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: RecapPeriod.values.map((p) {
                final selected = p == period;
                return ChoiceChip(
                  label: Text(p.label),
                  selected: selected,
                  onSelected: (_) =>
                      ref.read(recapPeriodProvider.notifier).select(p),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            // KPI Row
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 820 ? 4 : 2;
                return GridView.count(
                  crossAxisCount: cols,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: constraints.maxWidth >= 820 ? 1.85 : 1.55,
                  children: [
                    _KpiCard(
                      label: 'Tempo ouvido',
                      value: formatMinutesReadable(summary.totalMinutes),
                      icon: Icons.timer_rounded,
                      color: themeState.accent,
                    ),
                    _KpiCard(
                      label: 'Reproduções',
                      value: '${summary.totalPlays}',
                      icon: Icons.play_arrow_rounded,
                      color: const Color(0xFF1DB954),
                    ),
                    _KpiCard(
                      label: 'Turno favorito',
                      value: summary.favoriteDayPart,
                      icon: Icons.nights_stay_rounded,
                      color: const Color(0xFF9D6BFF),
                    ),
                    _KpiCard(
                      label: 'Fonte #1',
                      value: summary.topSource?.label ?? '—',
                      icon: summary.topSource?.icon ?? Icons.graphic_eq_rounded,
                      color: summary.topSource?.badgeColor ??
                          const Color(0xFFFF3B5C),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            // Source Split + Day Time Chart
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 840;
                final sourceCard = _SourceBreakdownCard(summary: summary);
                final timeCard = _TimeOfDayCard(summary: summary);
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: sourceCard),
                      const SizedBox(width: 16),
                      Expanded(child: timeCard),
                    ],
                  );
                }
                return Column(
                  children: [
                    sourceCard,
                    const SizedBox(height: 16),
                    timeCard,
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            // Top Tracks & Top Artists
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 840;
                final tracksCard = _RankingCard(
                  title: 'Top Músicas',
                  icon: Icons.music_note_rounded,
                  items: summary.topTracks,
                );
                final artistsCard = _RankingCard(
                  title: 'Top Artistas',
                  icon: Icons.person_rounded,
                  items: summary.topArtists,
                );
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: tracksCard),
                      const SizedBox(width: 16),
                      Expanded(child: artistsCard),
                    ],
                  );
                }
                return Column(
                  children: [
                    tracksCard,
                    const SizedBox(height: 16),
                    artistsCard,
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  String _musicalVibeLabel(RecapSummary summary) {
    if (summary.favoriteDayPart == 'Madrugada') return 'CORUJA DA MADRUGADA';
    if (summary.favoriteDayPart == 'Noite') return 'VIBE NOTURNA';
    if (summary.favoriteDayPart == 'Manhã') return 'ENERGIA MATINAL';
    if (summary.totalMinutes >= 180) return 'MARATONISTA MUSICAL';
    return 'EXPLORADOR SONORO';
  }

  void _openStoriesModal(
    BuildContext context,
    RecapSummary summary,
    ZynkThemeState themeState,
  ) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (_) => _RecapStoriesDialog(
        summary: summary,
        accent: themeState.accent,
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.16),
            Theme.of(context).cardColor,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: color.withValues(alpha: 0.28),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceBreakdownCard extends StatelessWidget {
  const _SourceBreakdownCard({required this.summary});

  final RecapSummary summary;

  @override
  Widget build(BuildContext context) {
    final total = summary.totalPlays == 0 ? 1 : summary.totalPlays;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Divisão por Fonte',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            ...MusicSource.values.map((source) {
              final count = summary.sourcePlays[source] ?? 0;
              final ratio = count / total;
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SourceBadge(source: source, compact: true),
                        Text(
                          '$count plays (${(ratio * 100).round()}%)',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 8,
                        color: source.badgeColor,
                        backgroundColor:
                            source.badgeColor.withValues(alpha: 0.14),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _TimeOfDayCard extends StatelessWidget {
  const _TimeOfDayCard({required this.summary});

  final RecapSummary summary;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final maxVal = summary.timeBucketPlays.values
        .fold<int>(1, (a, b) => a > b ? a : b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Horários que você mais ouve',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 138,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: summary.timeBucketPlays.entries.map((entry) {
                  final frac = (entry.value / maxVal).clamp(0.08, 1.0);
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${entry.value}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Flexible(
                            child: FractionallySizedBox(
                              heightFactor: frac,
                              child: Container(
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  gradient: LinearGradient(
                                    colors: [
                                      accent,
                                      accent.withValues(alpha: 0.45),
                                    ],
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            entry.key,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankingCard extends StatelessWidget {
  const _RankingCard({
    required this.title,
    required this.icon,
    required this.items,
  });

  final String title;
  final IconData icon;
  final List<RankedStat> items;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 14),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Toque algumas músicas para gerar seu ranking.'),
              )
            else
              ...List.generate(items.length, (i) {
                final stat = items[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
                        child: Text(
                          '#${i + 1}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: i == 0
                                ? Theme.of(context).colorScheme.primary
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stat.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              stat.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SourceBadge(source: stat.source, compact: true),
                      const SizedBox(width: 10),
                      Text(
                        '${stat.playCount}x',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _RecapStoriesDialog extends StatefulWidget {
  const _RecapStoriesDialog({
    required this.summary,
    required this.accent,
  });

  final RecapSummary summary;
  final Color accent;

  @override
  State<_RecapStoriesDialog> createState() => _RecapStoriesDialogState();
}

class _RecapStoriesDialogState extends State<_RecapStoriesDialog> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    final slides = <_StorySlideData>[
      _StorySlideData(
        tag: 'ZYNK RECAP • ${s.period.label.toUpperCase()}',
        headline: formatMinutesReadable(s.totalMinutes),
        subtitle:
            'ouvidos em ${s.totalPlays} reproduções de ${s.uniqueTracks} músicas diferentes.',
        colors: [widget.accent, const Color(0xFF1E1B4B)],
        icon: Icons.headphones_rounded,
      ),
      _StorySlideData(
        tag: 'SEU SOM #1',
        headline: s.topTracks.isNotEmpty ? s.topTracks.first.name : 'Sem dados',
        subtitle: s.topTracks.isNotEmpty
            ? '${s.topTracks.first.subtitle} — tocada ${s.topTracks.first.playCount}x'
            : 'Comece a ouvir para destravar.',
        colors: [const Color(0xFF1DB954), const Color(0xFF0A2E1A)],
        icon: Icons.music_note_rounded,
      ),
      _StorySlideData(
        tag: 'ARTISTA EM DESTAQUE',
        headline:
            s.topArtists.isNotEmpty ? s.topArtists.first.name : 'Sem dados',
        subtitle: s.topArtists.isNotEmpty
            ? '${s.topArtists.first.playCount} reproduções • ${formatMinutesReadable(s.topArtists.first.totalMinutes)}'
            : 'Descubra seu artista favorito.',
        colors: [const Color(0xFF9D6BFF), const Color(0xFF1C1036)],
        icon: Icons.auto_awesome_rounded,
      ),
      _StorySlideData(
        tag: 'SUA VIBE DE HORÁRIO',
        headline: 'Clima de ${s.favoriteDayPart}',
        subtitle:
            'Fonte favorita: ${s.topSource?.label ?? 'Mista'} • Continue explorando no Zynk Music!',
        colors: [const Color(0xFFFF3B5C), const Color(0xFF2B0A16)],
        icon: Icons.nights_stay_rounded,
      ),
    ];

    final current = slides[_index];

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400, maxHeight: 620),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: current.colors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: List.generate(slides.length, (i) {
                          return Expanded(
                            child: Container(
                              height: 4,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(
                                color: i <= _index
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            current.tag,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5,
                              letterSpacing: 1.5,
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded,
                                color: Colors.white),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(current.icon, size: 38, color: Colors.white),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        current.headline,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          height: 1.12,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        current.subtitle,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 15.5,
                          height: 1.45,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: _index > 0
                                ? () => setState(() => _index--)
                                : null,
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.chevron_left_rounded),
                            label: const Text('Anterior'),
                          ),
                          FilledButton.icon(
                            onPressed: () {
                              if (_index < slides.length - 1) {
                                setState(() => _index++);
                              } else {
                                Navigator.pop(context);
                              }
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.black,
                            ),
                            icon: Icon(
                              _index < slides.length - 1
                                  ? Icons.chevron_right_rounded
                                  : Icons.check_rounded,
                            ),
                            label: Text(
                              _index < slides.length - 1
                                  ? 'Próximo'
                                  : 'Concluir',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StorySlideData {
  const _StorySlideData({
    required this.tag,
    required this.headline,
    required this.subtitle,
    required this.colors,
    required this.icon,
  });

  final String tag;
  final String headline;
  final String subtitle;
  final List<Color> colors;
  final IconData icon;
}
