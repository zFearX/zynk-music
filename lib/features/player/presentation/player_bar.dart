import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/source_badge.dart';
import '../../../core/widgets/stage_mic_icon.dart';
import '../../../core/widgets/track_action_menu.dart';
import '../../../core/widgets/track_artwork.dart';
import '../../library/controller/library_controller.dart';
import '../controller/player_controller.dart';
import 'now_playing_screen.dart';

void openNowPlayingModal(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => const NowPlayingScreen(),
    ),
  );
}

class DesktopPlayerBar extends ConsumerWidget {
  const DesktopPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerControllerProvider);
    final notifier = ref.read(playerControllerProvider.notifier);
    final themeState = ref.watch(zynkThemeProvider);
    final track = player.currentTrack;

    final maxMs =
        player.duration.inMilliseconds > 0 ? player.duration.inMilliseconds : 1;
    final posMs = player.position.inMilliseconds.clamp(0, maxMs);

    return Container(
      height: 88,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: themeState.preset.surface,
        border: Border(
          top: BorderSide(color: themeState.preset.border),
        ),
      ),
      child: Row(
        children: [
          // Left: current track
          Expanded(
            flex: 3,
            child: track == null
                ? Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: themeState.preset.surfaceElevated,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.music_note_rounded,
                          color: themeState.preset.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Escolha uma música para tocar',
                        style: TextStyle(color: themeState.preset.textSecondary),
                      ),
                    ],
                  )
                : TrackContextMenuRegion(
                    track: track,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => openNowPlayingModal(context),
                      child: Row(
                        children: [
                          TrackArtwork(track: track, size: 52, showSourceDot: true),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Flexible(
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(4),
                                        onTap: () => context.push(
                                          '/artist?name=${Uri.encodeQueryComponent(track.artist)}',
                                        ),
                                        child: Text(
                                          track.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color:
                                                themeState.preset.textSecondary,
                                            decoration:
                                                TextDecoration.underline,
                                            decorationColor: themeState
                                                .preset.textSecondary
                                                .withValues(alpha: 0.4),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SourceBadge(
                                      source: track.source,
                                      compact: true,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        IconButton(
                          tooltip: 'Curtir',
                          onPressed: () async {
                            await ref
                                .read(libraryControllerProvider.notifier)
                                .toggleLike(track.id);
                            notifier.syncTrackLikedStatus(
                              track.id,
                              !track.isLiked,
                            );
                          },
                          icon: Icon(
                            track.isLiked
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: track.isLiked
                                ? const Color(0xFFFF3B5C)
                                : themeState.preset.textSecondary,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    ),
                  ),
          ),

          // Center: playback controls + seek
          Expanded(
            flex: 4,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Aleatório',
                      onPressed: notifier.toggleShuffle,
                      icon: Icon(
                        Icons.shuffle_rounded,
                        size: 19,
                        color: player.shuffle
                            ? themeState.accent
                            : themeState.preset.textSecondary,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Anterior',
                      onPressed: track == null ? null : notifier.previous,
                      icon: const Icon(Icons.skip_previous_rounded, size: 26),
                    ),
                    const SizedBox(width: 4),
                    FilledButton(
                      onPressed: track == null || player.isResolvingYouTube
                          ? null
                          : notifier.togglePlayPause,
                      style: FilledButton.styleFrom(
                        backgroundColor: themeState.accent,
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(10),
                        minimumSize: const Size(42, 42),
                      ),
                      child: player.isResolvingYouTube
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.black,
                              ),
                            )
                          : Icon(
                              player.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 24,
                            ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Próxima',
                      onPressed: track == null ? null : notifier.next,
                      icon: const Icon(Icons.skip_next_rounded, size: 26),
                    ),
                    IconButton(
                      tooltip: 'Repetir',
                      onPressed: notifier.cycleRepeat,
                      icon: Icon(
                        player.repeatMode == ZynkRepeatMode.one
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        size: 19,
                        color: player.repeatMode != ZynkRepeatMode.off
                            ? themeState.accent
                            : themeState.preset.textSecondary,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Text(
                      formatDuration(player.position),
                      style: TextStyle(
                        fontSize: 11,
                        color: themeState.preset.textSecondary,
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: Theme.of(context).sliderTheme.copyWith(
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 10,
                              ),
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 5,
                              ),
                            ),
                        child: Slider(
                          value: posMs.toDouble(),
                          min: 0,
                          max: maxMs.toDouble(),
                          onChanged: track == null
                              ? null
                              : (v) => notifier.seek(
                                    Duration(milliseconds: v.round()),
                                  ),
                        ),
                      ),
                    ),
                    Text(
                      formatDuration(player.duration),
                      style: TextStyle(
                        fontSize: 11,
                        color: themeState.preset.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Right: notice, volume, queue toggle, fullscreen
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (player.playbackNotice != null && track != null)
                  Tooltip(
                    message: player.playbackNotice!,
                    child: IconButton(
                      onPressed: () => launchUrl(
                        Uri.https('www.youtube.com', '/results', {
                          'search_query': '${track.artist} ${track.title}',
                        }),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(
                        Icons.open_in_new_rounded,
                        size: 18,
                        color: Color(0xFFFF8A00),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: 'Letra da música',
                  onPressed: notifier.toggleLyricsPanel,
                  icon: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StageMicIcon(
                        size: 21,
                        filled: player.showLyricsPanel,
                        color: player.showLyricsPanel
                            ? themeState.accent
                            : themeState.preset.textSecondary,
                      ),
                      if (player.showLyricsPanel)
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: themeState.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Fila (${player.combinedQueue.length})',
                  onPressed: notifier.toggleQueuePanel,
                  icon: Badge(
                    isLabelVisible: player.playNextQueue.isNotEmpty,
                    label: Text('${player.playNextQueue.length}'),
                    child: Icon(
                      Icons.queue_music_rounded,
                      color: player.showQueuePanel
                          ? themeState.accent
                          : themeState.preset.textSecondary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: player.isMuted ? 'Ativar som' : 'Mutar',
                  onPressed: notifier.toggleMute,
                  icon: Icon(
                    player.isMuted || player.volume == 0
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    size: 20,
                    color: themeState.preset.textSecondary,
                  ),
                ),
                SizedBox(
                  width: 96,
                  child: Slider(
                    value: player.isMuted ? 0 : player.volume,
                    onChanged: notifier.setVolume,
                  ),
                ),
                IconButton(
                  tooltip: 'Tela cheia',
                  onPressed:
                      track == null ? null : () => openNowPlayingModal(context),
                  icon: Icon(
                    Icons.open_in_full_rounded,
                    size: 19,
                    color: themeState.preset.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MobileMiniPlayer extends ConsumerWidget {
  const MobileMiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerControllerProvider);
    final notifier = ref.read(playerControllerProvider.notifier);
    final themeState = ref.watch(zynkThemeProvider);
    final track = player.currentTrack;

    if (track == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Material(
        color: themeState.preset.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        elevation: 6,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => openNowPlayingModal(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    TrackArtwork(track: track, size: 44, showSourceDot: true),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: themeState.preset.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: notifier.togglePlayPause,
                      icon: Icon(
                        player.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 28,
                      ),
                    ),
                    IconButton(
                      onPressed: notifier.next,
                      icon: const Icon(Icons.skip_next_rounded, size: 26),
                    ),
                  ],
                ),
              ),
              ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(16)),
                child: LinearProgressIndicator(
                  value: player.progress,
                  minHeight: 2.5,
                  color: themeState.accent,
                  backgroundColor: Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
