import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/models/track.dart';
import '../../../core/widgets/stage_mic_icon.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../controller/player_controller.dart';

typedef LyricsQuery = ({
  String id,
  String title,
  String artist,
  String album,
  int durationSec,
});

final trackLyricsProvider = FutureProvider.family<LyricsResult, LyricsQuery>(
  (ref, q) async {
    final baseUrl = ref.watch(backendUrlProvider);
    return ref.read(zynkBackendServiceProvider).fetchLyrics(
          baseUrl: baseUrl,
          title: q.title,
          artist: q.artist,
          album: q.album,
          durationSec: q.durationSec,
        );
  },
);

/// Side panel wrapper for desktop Karaoke Lyrics toggled via the Microphone
/// button in the bottom player bar.
class LyricsSidePanel extends ConsumerWidget {
  const LyricsSidePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = ref.watch(
      playerControllerProvider.select((s) => s.currentTrack),
    );
    final themeState = ref.watch(zynkThemeProvider);

    return Container(
      width: 360,
      decoration: BoxDecoration(
        color: themeState.preset.surface,
        border: Border(
          left: BorderSide(color: themeState.preset.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
            child: Row(
              children: [
                StageMicIcon(size: 21, color: themeState.accent, filled: true),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Letra Sincronizada',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (track != null)
                        Text(
                          '${track.title} • ${track.artist}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: themeState.preset.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Fechar letra',
                  onPressed: () => ref
                      .read(playerControllerProvider.notifier)
                      .toggleLyricsPanel(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: track == null
                ? Center(
                    child: Text(
                      'Toque uma música para acompanhar a letra.',
                      style: TextStyle(color: themeState.preset.textSecondary),
                    ),
                  )
                : SyncedLyricsView(track: track),
          ),
        ],
      ),
    );
  }
}

class SyncedLyricsView extends ConsumerStatefulWidget {
  const SyncedLyricsView({super.key, required this.track});

  final Track track;

  @override
  ConsumerState<SyncedLyricsView> createState() => _SyncedLyricsViewState();
}

class _SyncedLyricsViewState extends ConsumerState<SyncedLyricsView> {
  final _scrollCtrl = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};

  Timer? _frameTimer;
  int _lastActiveIndex = -1;
  DateTime _lastTick = DateTime.now();
  DateTime? _userScrollPauseUntil;

  // Drift-corrected clock so the spotlight glides smoothly at 50fps without
  // ever racing ahead during buffering or jumping on ~600ms YouTube polls.
  double _smoothPosMs = 0;
  int _lastReportedMs = 0;
  bool _isPlaying = false;
  int _syncOffsetMs = 0;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(playerControllerProvider);
    _lastReportedMs = initial.position.inMilliseconds;
    _smoothPosMs = _lastReportedMs.toDouble();
    _isPlaying = initial.isPlaying;
    _lastTick = DateTime.now();

    _frameTimer = Timer.periodic(const Duration(milliseconds: 20), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      final dtMs = now.difference(_lastTick).inMilliseconds.clamp(0, 100);
      _lastTick = now;

      final player = ref.read(playerControllerProvider);
      final latestMs = player.position.inMilliseconds;
      _isPlaying = player.isPlaying;

      // Advance smoothly at 1x speed while playing, but NEVER extrapolate more
      // than 650ms ahead of the last confirmed player timestamp (prevents
      // lyrics from racing ahead during buffering!).
      final maxExtrapolated = (_lastReportedMs + 650).toDouble();
      double nextPos = _isPlaying
          ? (_smoothPosMs + dtMs).clamp(0.0, maxExtrapolated)
          : _smoothPosMs;

      // Reconcile tightly with the player's latest reported position
      if (latestMs != _lastReportedMs) {
        _lastReportedMs = latestMs;
        final drift = latestMs - nextPos;
        if (drift.abs() >= 900) {
          // Real seek, track jump, or noticeable drift -> snap immediately
          nextPos = latestMs.toDouble();
        } else if (drift > 60) {
          nextPos += drift * 0.35;
        } else if (drift < -180) {
          // Ahead of real audio -> gently pull back into sync
          nextPos += drift * 0.45;
        }
      } else if (!_isPlaying) {
        final drift = latestMs - nextPos;
        if (drift.abs() > 60) nextPos = latestMs.toDouble();
      }

      if ((nextPos - _smoothPosMs).abs() >= 4) {
        setState(() => _smoothPosMs = nextPos.clamp(0, 86400000));
      }
    });
  }

  @override
  void didUpdateWidget(covariant SyncedLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.id != widget.track.id) {
      _lastActiveIndex = -1;
      _lineKeys.clear();
      _lastReportedMs = 0;
      _smoothPosMs = 0;
      _syncOffsetMs = 0;
      _userScrollPauseUntil = null;
      _lastTick = DateTime.now();
    }
  }

  @override
  void dispose() {
    _frameTimer?.cancel();
    _scrollCtrl.dispose();
    super.dispose();
  }

  GlobalKey _keyForLine(int index) =>
      _lineKeys.putIfAbsent(index, () => GlobalKey());

  void _scrollToActiveLine(int index) {
    if (!mounted || index < 0) return;
    if (_userScrollPauseUntil != null &&
        DateTime.now().isBefore(_userScrollPauseUntil!)) {
      return;
    }
    final ctx = _lineKeys[index]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      alignment: 0.34,
    );
  }

  @override
  Widget build(BuildContext context) {
    final liveDurSec = ref.watch(
      playerControllerProvider.select((s) => s.duration.inSeconds),
    );
    final effectiveDurSec =
        liveDurSec > 20 ? liveDurSec : widget.track.duration.inSeconds;
    final query = (
      id: widget.track.id,
      title: widget.track.title,
      artist: widget.track.artist,
      album: widget.track.album,
      durationSec: effectiveDurSec,
    );
    final lyricsAsync = ref.watch(trackLyricsProvider(query));
    final themeState = ref.watch(zynkThemeProvider);

    return lyricsAsync.when(
      loading: () => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Buscando letra sincronizada...'),
          ],
        ),
      ),
      error: (_, _) => const Center(
        child: Text('Não foi possível carregar a letra no momento.'),
      ),
      data: (lyrics) {
        if (lyrics.instrumental) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.music_note_rounded,
                  size: 42,
                  color: themeState.accent,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Faixa instrumental',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ],
            ),
          );
        }

        if (!lyrics.found) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Letra não encontrada para "${widget.track.title}".',
                textAlign: TextAlign.center,
                style: TextStyle(color: themeState.preset.textSecondary),
              ),
            ),
          );
        }

        if (lyrics.synced.isNotEmpty) {
          final currentMs = (_smoothPosMs + _syncOffsetMs).round();
          var activeIndex = -1;
          for (var i = 0; i < lyrics.synced.length; i++) {
            if (lyrics.synced[i].timeMs <= currentMs) {
              activeIndex = i;
            } else {
              break;
            }
          }

          if (activeIndex != _lastActiveIndex && activeIndex >= 0) {
            _lastActiveIndex = activeIndex;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _scrollToActiveLine(activeIndex);
            });
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      'Sincronia:',
                      style: TextStyle(
                        fontSize: 11,
                        color: themeState.preset.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Atrasar letra (-0.5s)',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.remove_rounded, size: 15),
                      onPressed: () => setState(() => _syncOffsetMs -= 500),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: _syncOffsetMs == 0
                          ? null
                          : () => setState(() => _syncOffsetMs = 0),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        child: Text(
                          '${_syncOffsetMs >= 0 ? '+' : ''}${(_syncOffsetMs / 1000).toStringAsFixed(1)}s',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _syncOffsetMs == 0
                                ? themeState.preset.textSecondary
                                : themeState.accent,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Adiantar letra (+0.5s)',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.add_rounded, size: 15),
                      onPressed: () => setState(() => _syncOffsetMs += 500),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: NotificationListener<UserScrollNotification>(
            onNotification: (notification) {
              if (notification.direction != ScrollDirection.idle) {
                _userScrollPauseUntil =
                    DateTime.now().add(const Duration(seconds: 4));
              }
              return false;
            },
            child: SingleChildScrollView(
              controller: _scrollCtrl,
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: List.generate(lyrics.synced.length, (i) {
                  final line = lyrics.synced[i];
                  final isActive = i == activeIndex;
                  final isPast = i < activeIndex;

                  double lineProgress = 0.0;
                  if (isActive) {
                    final startMs = line.timeMs;
                    final nextStartMs = (i + 1 < lyrics.synced.length)
                        ? lyrics.synced[i + 1].timeMs
                        : startMs + 4000;
                    final spanMs = (nextStartMs - startMs).clamp(900, 9000);
                    lineProgress =
                        (((_smoothPosMs + _syncOffsetMs) - startMs) / spanMs)
                            .clamp(0.0, 1.0);
                  }

                  return KeyedSubtree(
                    key: _keyForLine(i),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        _userScrollPauseUntil = null;
                        _smoothPosMs = line.timeMs.toDouble();
                        _lastReportedMs = line.timeMs;
                        ref
                            .read(playerControllerProvider.notifier)
                            .seek(Duration(milliseconds: line.timeMs));
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(vertical: 3),
                        padding: EdgeInsets.symmetric(
                          vertical: isActive ? 11 : 8,
                          horizontal: 12,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: isActive
                              ? themeState.accent.withValues(alpha: 0.11)
                              : Colors.transparent,
                          border: isActive
                              ? Border.all(
                                  color:
                                      themeState.accent.withValues(alpha: 0.25),
                                )
                              : null,
                        ),
                        child: isActive
                            ? _KaraokeGlowLine(
                                text: line.text,
                                progress: lineProgress,
                                accent: themeState.accent,
                                dimColor: themeState.preset.textPrimary
                                    .withValues(alpha: 0.34),
                              )
                            : Text(
                                line.text,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                  height: 1.38,
                                  color: isPast
                                      ? themeState.preset.textSecondary
                                          .withValues(alpha: 0.48)
                                      : themeState.preset.textPrimary
                                          .withValues(alpha: 0.78),
                                ),
                              ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
              ),
            ],
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Text(
            lyrics.plain,
            style: TextStyle(
              fontSize: 15.5,
              height: 1.65,
              color: themeState.preset.textPrimary,
            ),
          ),
        );
      },
    );
  }
}

/// Renders a lyric verse with a smooth luminous spotlight sweeping strictly
/// ONE visual line at a time (line 1 -> line 2 -> line 3), never lighting
/// two wrapped lines simultaneously.
class _KaraokeGlowLine extends StatelessWidget {
  const _KaraokeGlowLine({
    required this.text,
    required this.progress,
    required this.accent,
    required this.dimColor,
  });

  final String text;
  final double progress;
  final Color accent;
  final Color dimColor;

  List<String> _splitIntoVisualLines(
    String input,
    TextStyle style,
    double maxWidth,
    TextDirection textDirection,
  ) {
    if (input.isEmpty || maxWidth <= 0) return [input];
    final painter = TextPainter(
      text: TextSpan(text: input, style: style),
      textDirection: textDirection,
    )..layout(maxWidth: maxWidth);

    final metrics = painter.computeLineMetrics();
    if (metrics.length <= 1) return [input];

    final lines = <String>[];
    var startOffset = 0;
    for (var i = 0; i < metrics.length; i++) {
      final lineMetric = metrics[i];
      final y = lineMetric.baseline - (lineMetric.ascent * 0.35);
      final endOffset = (i == metrics.length - 1)
          ? input.length
          : painter
              .getPositionForOffset(Offset(maxWidth, y))
              .offset
              .clamp(startOffset, input.length);

      if (endOffset > startOffset) {
        final slice = input.substring(startOffset, endOffset).trim();
        if (slice.isNotEmpty) lines.add(slice);
        startOffset = endOffset;
      }
    }
    return lines.isEmpty ? [input] : lines;
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w800,
      height: 1.35,
      color: Colors.white,
      shadows: [
        Shadow(
          color: accent.withValues(alpha: 0.45),
          blurRadius: 12,
        ),
      ],
    );

    final dimStyle = TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w800,
      height: 1.35,
      color: dimColor,
    );

    final litStyle = TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w800,
      height: 1.35,
      color: accent,
      shadows: [
        Shadow(
          color: accent.withValues(alpha: 0.42),
          blurRadius: 10,
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final visualLines = _splitIntoVisualLines(
          text,
          baseStyle,
          constraints.maxWidth,
          Directionality.of(context),
        );

        final totalChars = visualLines
            .fold<int>(0, (sum, l) => sum + l.length)
            .clamp(1, 100000);
        final p = progress.clamp(0.0, 1.0);

        var cursorChars = 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: visualLines.map((lineText) {
            final lineStart = cursorChars / totalChars;
            cursorChars += lineText.length;
            final lineEnd = cursorChars / totalChars;

            if (p <= lineStart) {
              return Text(lineText, maxLines: 1, style: dimStyle);
            }
            if (p >= lineEnd) {
              return Text(lineText, maxLines: 1, style: litStyle);
            }

            final localP =
                ((p - lineStart) / (lineEnd - lineStart)).clamp(0.0, 1.0);
            final leadStart = (localP - 0.16).clamp(0.0, 1.0);
            final beamCenter = localP;
            final trailEnd = (localP + 0.08).clamp(0.0, 1.0);

            return ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) {
                return LinearGradient(
                  colors: [
                    accent,
                    Colors.white,
                    Colors.white,
                    dimColor,
                  ],
                  stops: [
                    leadStart,
                    beamCenter,
                    (beamCenter + 0.02).clamp(0.0, 1.0),
                    trailEnd,
                  ],
                ).createShader(bounds);
              },
              child: Text(lineText, maxLines: 1, style: baseStyle),
            );
          }).toList(),
        );
      },
    );
  }
}
