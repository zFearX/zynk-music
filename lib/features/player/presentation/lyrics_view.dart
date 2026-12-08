import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/models/track.dart';
import '../../../core/widgets/stage_mic_icon.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../controller/player_controller.dart';

final trackLyricsProvider = FutureProvider.family<LyricsResult, Track>(
  (ref, track) async {
    final baseUrl = ref.watch(backendUrlProvider);
    return ref.read(zynkBackendServiceProvider).fetchLyrics(
          baseUrl: baseUrl,
          title: track.title,
          artist: track.artist,
          album: track.album,
          durationSec: track.duration.inSeconds,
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
  Timer? _frameTimer;
  int _lastActiveIndex = -1;

  // High-frequency interpolated clock for silky 30-60fps letter-by-letter sweep
  int _anchorPosMs = 0;
  DateTime _anchorTime = DateTime.now();
  bool _isPlaying = false;
  int _smoothPosMs = 0;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(playerControllerProvider);
    _anchorPosMs = initial.position.inMilliseconds;
    _smoothPosMs = _anchorPosMs;
    _isPlaying = initial.isPlaying;
    _anchorTime = DateTime.now();

    _frameTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      if (!mounted) return;
      final player = ref.read(playerControllerProvider);
      final latestMs = player.position.inMilliseconds;

      if (latestMs != _anchorPosMs || player.isPlaying != _isPlaying) {
        _anchorPosMs = latestMs;
        _isPlaying = player.isPlaying;
        _anchorTime = DateTime.now();
      }

      final elapsed =
          _isPlaying ? DateTime.now().difference(_anchorTime).inMilliseconds : 0;
      final nextSmooth = _anchorPosMs + elapsed.clamp(0, 1200);
      if (nextSmooth != _smoothPosMs) {
        setState(() => _smoothPosMs = nextSmooth);
      }
    });
  }

  @override
  void didUpdateWidget(covariant SyncedLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.id != widget.track.id) {
      _lastActiveIndex = -1;
      _anchorPosMs = 0;
      _smoothPosMs = 0;
      _anchorTime = DateTime.now();
    }
  }

  @override
  void dispose() {
    _frameTimer?.cancel();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToIndex(int index) {
    if (!_scrollCtrl.hasClients || index < 0) return;
    final targetOffset = (index * 58.0 - 110.0).clamp(
      0.0,
      _scrollCtrl.position.maxScrollExtent,
    );
    _scrollCtrl.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lyricsAsync = ref.watch(trackLyricsProvider(widget.track));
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
                Icon(Icons.music_note_rounded, size: 42, color: themeState.accent),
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
          var activeIndex = -1;
          for (var i = 0; i < lyrics.synced.length; i++) {
            if (lyrics.synced[i].timeMs <= _smoothPosMs + 180) {
              activeIndex = i;
            } else {
              break;
            }
          }

          if (activeIndex != _lastActiveIndex && activeIndex >= 0) {
            _lastActiveIndex = activeIndex;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _scrollToIndex(activeIndex);
            });
          }

          return ListView.builder(
            controller: _scrollCtrl,
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 64),
            itemCount: lyrics.synced.length,
            itemBuilder: (context, i) {
              final line = lyrics.synced[i];
              final isActive = i == activeIndex;
              final isPast = i < activeIndex;

              double lineProgress = 0.0;
              if (isActive) {
                final startMs = line.timeMs;
                final nextStartMs = (i + 1 < lyrics.synced.length)
                    ? lyrics.synced[i + 1].timeMs
                    : startMs + 4000;
                final spanMs = (nextStartMs - startMs).clamp(900, 8000);
                lineProgress = ((_smoothPosMs - startMs) / spanMs).clamp(0.0, 1.0);
              }

              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => ref
                    .read(playerControllerProvider.notifier)
                    .seek(Duration(milliseconds: line.timeMs)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  padding: EdgeInsets.symmetric(
                    vertical: isActive ? 12 : 9,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: isActive
                        ? themeState.accent.withValues(alpha: 0.11)
                        : Colors.transparent,
                    border: isActive
                        ? Border.all(
                            color: themeState.accent.withValues(alpha: 0.25),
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
                                    .withValues(alpha: 0.5)
                                : themeState.preset.textPrimary
                                    .withValues(alpha: 0.78),
                          ),
                        ),
                ),
              );
            },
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

/// Renders a lyric verse with a smooth luminous spotlight sweeping across each
/// letter as the singer progresses through the line (Apple Music Sing style).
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

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    final leadStart = (p - 0.14).clamp(0.0, 1.0);
    final beamCenter = p.clamp(0.0, 1.0);
    final trailEnd = (p + 0.08).clamp(0.0, 1.0);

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
      child: Text(
        text,
        style: TextStyle(
          fontSize: 20.5,
          fontWeight: FontWeight.w800,
          height: 1.35,
          color: Colors.white,
          shadows: [
            Shadow(
              color: accent.withValues(alpha: 0.55),
              blurRadius: 14,
            ),
          ],
        ),
      ),
    );
  }
}
