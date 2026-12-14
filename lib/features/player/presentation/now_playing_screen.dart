import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/pocket_mode_overlay.dart';
import '../../../core/widgets/source_badge.dart';
import '../../../core/widgets/track_action_menu.dart';
import '../../../core/widgets/track_artwork.dart';
import '../../../services/platform/android_playback_bridge.dart';
import '../../library/controller/library_controller.dart';
import '../controller/player_controller.dart';
import 'lyrics_view.dart';
import 'queue_panel.dart';

class NowPlayingScreen extends ConsumerStatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  ConsumerState<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends ConsumerState<NowPlayingScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerControllerProvider);
    final notifier = ref.read(playerControllerProvider.notifier);
    final themeState = ref.watch(zynkThemeProvider);
    final track = player.currentTrack;

    if (track == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Nenhuma música tocando no momento.')),
      );
    }

    final glowColor =
        themeState.dynamicPlayerColor ? track.accentColor : themeState.accent;
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              glowColor.withValues(alpha: 0.34),
              themeState.preset.background,
              themeState.preset.background,
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Minimizar',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                    ),
                    const Spacer(),
                    Column(
                      children: [
                        Text(
                          'TOCANDO AGORA',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                            color: themeState.preset.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        SourceBadge(source: track.source, compact: true),
                      ],
                    ),
                    const Spacer(),
                    if (Platform.isAndroid)
                      IconButton(
                        tooltip: 'Picture-in-Picture',
                        onPressed: () {
                          Navigator.pop(context);
                          AndroidPlaybackBridge.enterPip();
                        },
                        icon: const Icon(Icons.picture_in_picture_alt_rounded),
                      ),
                    if (!isWide)
                      IconButton(
                        tooltip: 'Modo Bolso (Tela Preta OLED)',
                        onPressed: () {
                          Navigator.pop(context);
                          ref.read(pocketModeProvider.notifier).enable();
                        },
                        icon: const Icon(Icons.bedtime_outlined),
                      ),
                    IconButton(
                      tooltip: 'Opções da faixa',
                      onPressed: () => showTrackActionSheet(context, ref, track),
                      icon: const Icon(Icons.more_vert_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: isWide
                    ? Row(
                        children: [
                          Expanded(
                            flex: 6,
                            child: _PlayerCenterStage(
                              player: player,
                              notifier: notifier,
                              accent: glowColor,
                            ),
                          ),
                          Expanded(
                            flex: 4,
                            child: Container(
                              margin: const EdgeInsets.fromLTRB(0, 12, 24, 24),
                              decoration: BoxDecoration(
                                color: themeState.preset.surface
                                    .withValues(alpha: 0.78),
                                borderRadius: BorderRadius.circular(22),
                                border:
                                    Border.all(color: themeState.preset.border),
                              ),
                              child: Column(
                                children: [
                                  TabBar(
                                    controller: _tabController,
                                    labelPadding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    tabs: const [
                                      Tab(text: 'Letra'),
                                      Tab(text: 'A seguir'),
                                      Tab(text: 'Detalhes'),
                                    ],
                                  ),
                                  Expanded(
                                    child: TabBarView(
                                      controller: _tabController,
                                      children: [
                                        SyncedLyricsView(track: track),
                                        const QueuePanel(
                                            isEmbeddedInModal: true),
                                        _TrackDetailsTab(player: player),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(
                            flex: 6,
                            child: _PlayerCenterStage(
                              player: player,
                              notifier: notifier,
                              accent: glowColor,
                            ),
                          ),
                          TabBar(
                            controller: _tabController,
                            tabs: const [
                              Tab(text: 'Letra'),
                              Tab(text: 'A seguir'),
                              Tab(text: 'Detalhes'),
                            ],
                          ),
                          Expanded(
                            flex: 3,
                            child: TabBarView(
                              controller: _tabController,
                              children: [
                                SyncedLyricsView(track: track),
                                const QueuePanel(isEmbeddedInModal: true),
                                _TrackDetailsTab(player: player),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayerCenterStage extends ConsumerWidget {
  const _PlayerCenterStage({
    required this.player,
    required this.notifier,
    required this.accent,
  });

  final PlayerState player;
  final PlayerController notifier;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = player.currentTrack!;
    final maxMs =
        player.duration.inMilliseconds > 0 ? player.duration.inMilliseconds : 1;
    final posMs = player.position.inMilliseconds.clamp(0, maxMs);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.35),
                      blurRadius: 42,
                      offset: const Offset(0, 18),
                    ),
                  ],
                ),
                child: TrackArtwork(
                  track: track,
                  size: 250,
                  borderRadius: 24,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${track.artist} • ${track.album}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium,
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
                      notifier.syncTrackLikedStatus(track.id, !track.isLiked);
                    },
                    icon: Icon(
                      track.isLiked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: track.isLiked ? const Color(0xFFFF3B5C) : null,
                      size: 28,
                    ),
                  ),
                ],
              ),
              if (player.isSimulatedPreview) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Modo Preview de Catálogo • Importe MP3/FLAC ou conecte conta oficial',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Slider(
                value: posMs.toDouble(),
                min: 0,
                max: maxMs.toDouble(),
                onChanged: (val) =>
                    notifier.seek(Duration(milliseconds: val.round())),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      formatDuration(player.position),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text(
                      formatDuration(player.duration),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Aleatório',
                    onPressed: notifier.toggleShuffle,
                    icon: Icon(
                      Icons.shuffle_rounded,
                      color: player.shuffle ? accent : null,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Anterior',
                    onPressed: notifier.previous,
                    icon: const Icon(Icons.skip_previous_rounded, size: 36),
                  ),
                  FilledButton(
                    onPressed: notifier.togglePlayPause,
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      shape: const CircleBorder(),
                      padding: const EdgeInsets.all(18),
                    ),
                    child: Icon(
                      player.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 36,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Próxima',
                    onPressed: notifier.next,
                    icon: const Icon(Icons.skip_next_rounded, size: 36),
                  ),
                  IconButton(
                    tooltip: 'Repetir',
                    onPressed: notifier.cycleRepeat,
                    icon: Icon(
                      player.repeatMode == ZynkRepeatMode.one
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded,
                      color: player.repeatMode != ZynkRepeatMode.off ? accent : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackDetailsTab extends StatelessWidget {
  const _TrackDetailsTab({required this.player});

  final PlayerState player;

  @override
  Widget build(BuildContext context) {
    final track = player.currentTrack!;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        _DetailRow(label: 'Título', value: track.title),
        _DetailRow(label: 'Artista', value: track.artist),
        _DetailRow(label: 'Álbum', value: track.album),
        _DetailRow(label: 'Fonte', value: track.source.label),
        _DetailRow(
          label: 'Duração',
          value: formatDuration(player.duration),
        ),
        _DetailRow(
          label: 'Reprodução',
          value: player.isUsingYouTubeEmbed
              ? 'YouTube Oficial'
              : (player.isSimulatedPreview
                  ? 'Prévia de estúdio (30s)'
                  : 'Áudio local / Alta definição'),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  letterSpacing: 1,
                ),
          ),
          const SizedBox(height: 3),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
