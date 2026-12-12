import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/models/music_source.dart';
import '../../../core/models/playlist.dart';
import '../../../core/models/track.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/playlist_cover.dart';
import '../../../core/widgets/source_badge.dart';
import '../../../core/widgets/track_action_menu.dart';
import '../../../core/widgets/track_artwork.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../artist/controller/artist_social_controller.dart';
import '../../auth/controller/auth_controller.dart';
import '../../library/controller/library_controller.dart';
import '../../library/presentation/import_playlist_dialog.dart';
import '../../player/controller/player_controller.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryControllerProvider);
    final playingInfo = ref.watch(
      playerControllerProvider.select((s) => (s.currentTrack?.id, s.isPlaying)),
    );
    final auth = ref.watch(authControllerProvider);
    final trendingAsync = ref.watch(trendingTracksProvider);
    final themeState = ref.watch(zynkThemeProvider);
    final followedArtists = ref.watch(followedArtistsProvider);

    if (library.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final tracks = library.filteredTracks;
    final quickPicks = tracks.take(9).toList();
    final likedTracks = library.likedTracks.take(8).toList();
    final userName = auth.user?.displayName ?? 'Você';

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 120),
      children: [
        // Greeting + Source Chips (YouTube Music feel)
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${timeOfDayGreeting()}, $userName',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Suas músicas, playlists, letras sincronizadas e Zynk Jam.',
                  style: TextStyle(color: themeState.preset.textSecondary),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Tudo'),
                  selected: library.selectedSourceFilter == null,
                  onSelected: (_) => ref
                      .read(libraryControllerProvider.notifier)
                      .setSourceFilter(null),
                ),
                ...MusicSource.values
                    .where((s) => s != MusicSource.spotify)
                    .map((source) {
                  return ChoiceChip(
                    avatar: Icon(source.icon, size: 15, color: source.badgeColor),
                    label: Text(source.label),
                    selected: library.selectedSourceFilter == source,
                    onSelected: (_) => ref
                        .read(libraryControllerProvider.notifier)
                        .setSourceFilter(source),
                  );
                }),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Trending Real Tracks with Studio Covers from Zynk Backend
        trendingAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (trending) {
            if (trending.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Em Alta Agora',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    TextButton.icon(
                      onPressed: () => ref
                          .read(playerControllerProvider.notifier)
                          .playTrack(trending.first, contextQueue: trending),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Tocar Top'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 224,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: trending.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (context, index) {
                      final track = trending[index];
                      return TrackContextMenuRegion(
                        track: track,
                        contextQueue: trending,
                        child: _TrackCarouselCard(
                          track: track,
                          onTap: () async {
                            await ref
                                .read(libraryControllerProvider.notifier)
                                .saveTrackToLibrary(track);
                            await ref
                                .read(playerControllerProvider.notifier)
                                .playTrack(track, contextQueue: trending);
                          },
                          onMore: () => showTrackActionSheet(
                            context,
                            ref,
                            track,
                            contextQueue: trending,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 28),
              ],
            );
          },
        ),

        // Quick Picks Grid (YouTube Music style: 1-click play)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Escolhas Rápidas',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            TextButton.icon(
              onPressed: tracks.isEmpty
                  ? null
                  : () => ref
                      .read(playerControllerProvider.notifier)
                      .playTrack(tracks.first, contextQueue: tracks),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Tocar tudo'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (quickPicks.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  Icon(Icons.folder_open_rounded,
                      size: 32, color: themeState.accent),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Nenhuma faixa nesta fonte ainda',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Importe arquivos MP3/FLAC na Biblioteca ou selecione outra fonte acima.',
                          style:
                              TextStyle(color: themeState.preset.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () => context.go('/library'),
                    child: const Text('Ir à Biblioteca'),
                  ),
                ],
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1020
                  ? 3
                  : (constraints.maxWidth >= 620 ? 2 : 1);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: quickPicks.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 10,
                  mainAxisExtent: 68,
                ),
                itemBuilder: (context, index) {
                  final track = quickPicks[index];
                  final isCurrent = playingInfo.$1 == track.id;
                  return TrackContextMenuRegion(
                    track: track,
                    contextQueue: quickPicks,
                    child: _QuickPickTile(
                      track: track,
                      isCurrent: isCurrent,
                      isPlaying: isCurrent && playingInfo.$2,
                      onTap: () => ref
                          .read(playerControllerProvider.notifier)
                          .playTrack(track, contextQueue: quickPicks),
                      onPlayNext: () {
                        ref
                            .read(playerControllerProvider.notifier)
                            .playNext(track);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('"${track.title}" tocará a seguir.'),
                          ),
                        );
                      },
                      onMore: () => showTrackActionSheet(
                        context,
                        ref,
                        track,
                        contextQueue: quickPicks,
                      ),
                    ),
                  );
                },
              );
            },
          ),

        const SizedBox(height: 30),

        if (followedArtists.isNotEmpty) ...[
          Text(
            'Artistas que você segue',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 158,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: followedArtists.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final artist = followedArtists[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => context.push('/artist/${artist.id}'),
                  child: SizedBox(
                    width: 112,
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 48,
                          backgroundColor:
                              themeState.accent.withValues(alpha: 0.2),
                          backgroundImage: artist.pictureUrl != null
                              ? NetworkImage(artist.pictureUrl!)
                              : null,
                          child: artist.pictureUrl == null
                              ? const Icon(Icons.person_rounded, size: 36)
                              : null,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          artist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          'Artista',
                          style: TextStyle(
                            fontSize: 11,
                            color: themeState.preset.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 26),
        ],

        // Your Playlists Carousel (Spotify style)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Suas Playlists',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    final imported =
                        await showImportPlaylistDialog(context, ref);
                    if (context.mounted && imported != null) {
                      context.go('/library?playlist=${imported.id}');
                    }
                  },
                  icon: const Icon(Icons.cloud_download_rounded, size: 18),
                  label: const Text('Importar'),
                ),
                TextButton.icon(
                  onPressed: () => showCreatePlaylistDialog(context, ref),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Nova Playlist'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (library.playlists.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(Icons.queue_music_rounded,
                      size: 30, color: themeState.accent),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Você ainda não tem playlists',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Importe uma playlist do YouTube/Spotify por link ou crie a sua primeira agora.',
                          style:
                              TextStyle(color: themeState.preset.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () async {
                      final imported =
                          await showImportPlaylistDialog(context, ref);
                      if (context.mounted && imported != null) {
                        context.go('/library?playlist=${imported.id}');
                      }
                    },
                    icon: const Icon(Icons.cloud_download_rounded, size: 18),
                    label: const Text('Importar'),
                  ),
                ],
              ),
            ),
          )
        else
          SizedBox(
            height: 210,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: library.playlists.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final playlist = library.playlists[index];
                final plTracks = library.tracksForPlaylist(playlist);
                return _PlaylistCarouselCard(
                  playlist: playlist,
                  tracks: plTracks,
                  onTap: () => context.go('/library?playlist=${playlist.id}'),
                  onPlay: () {
                    if (plTracks.isNotEmpty) {
                      ref
                          .read(playerControllerProvider.notifier)
                          .playTrack(plTracks.first, contextQueue: plTracks);
                    }
                  },
                );
              },
            ),
          ),

        if (likedTracks.isNotEmpty) ...[
          const SizedBox(height: 30),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Curtidas em Destaque',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              TextButton(
                onPressed: () => context.go('/library'),
                child: const Text('Ver todas'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 224,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: likedTracks.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final track = likedTracks[index];
                return _TrackCarouselCard(
                  track: track,
                  onTap: () => ref
                      .read(playerControllerProvider.notifier)
                      .playTrack(track, contextQueue: likedTracks),
                  onMore: () => showTrackActionSheet(
                    context,
                    ref,
                    track,
                    contextQueue: likedTracks,
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _QuickPickTile extends StatelessWidget {
  const _QuickPickTile({
    required this.track,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onPlayNext,
    required this.onMore,
  });

  final Track track;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onPlayNext;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Material(
      color: isCurrent
          ? accent.withValues(alpha: 0.14)
          : Theme.of(context).cardColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isCurrent
                  ? accent.withValues(alpha: 0.55)
                  : Theme.of(context).dividerColor.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            children: [
              TrackArtwork(track: track, size: 48, showSourceDot: true),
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
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: isCurrent ? accent : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (isPlaying)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(Icons.graphic_eq_rounded, color: accent, size: 20),
                ),
              IconButton(
                tooltip: 'Tocar a seguir (Play Next)',
                onPressed: onPlayNext,
                icon: const Icon(Icons.playlist_play_rounded, size: 20),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                tooltip: 'Mais opções',
                onPressed: onMore,
                icon: const Icon(Icons.more_vert_rounded, size: 19),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistCarouselCard extends StatelessWidget {
  const _PlaylistCarouselCard({
    required this.playlist,
    required this.tracks,
    required this.onTap,
    required this.onPlay,
  });

  final PlaylistModel playlist;
  final List<Track> tracks;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 176,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    PlaylistCover(
                      playlist: playlist,
                      tracks: tracks,
                      width: 152,
                      height: 112,
                      borderRadius: 12,
                      iconSize: 42,
                    ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: FilledButton(
                        onPressed: onPlay,
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: const EdgeInsets.all(8),
                          minimumSize: const Size(36, 36),
                        ),
                        child: const Icon(Icons.play_arrow_rounded, size: 20),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  playlist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  '${playlist.trackIds.length} faixas',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackCarouselCard extends StatelessWidget {
  const _TrackCarouselCard({
    required this.track,
    required this.onTap,
    required this.onMore,
  });

  final Track track;
  final VoidCallback onTap;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 164,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onMore,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TrackArtwork(track: track, size: 138, borderRadius: 12),
                const SizedBox(height: 10),
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(width: 4),
                    SourceBadge(source: track.source, compact: true),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
