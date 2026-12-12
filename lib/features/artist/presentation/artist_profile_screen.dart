import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/models/track.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/track_action_menu.dart';
import '../../../core/widgets/track_artwork.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../library/controller/library_controller.dart';
import '../../player/controller/player_controller.dart';
import '../controller/artist_social_controller.dart';

class ArtistRouteTarget {
  const ArtistRouteTarget({this.artistId, this.artistName});

  final String? artistId;
  final String? artistName;

  @override
  bool operator ==(Object other) =>
      other is ArtistRouteTarget &&
      other.artistId == artistId &&
      other.artistName == artistName;

  @override
  int get hashCode => Object.hash(artistId, artistName);
}

final artistDetailProvider =
    FutureProvider.family<ArtistDetailResponse, ArtistRouteTarget>(
  (ref, target) async {
    final baseUrl = ref.watch(backendUrlProvider);
    final service = ref.read(zynkBackendServiceProvider);
    if (target.artistId != null && target.artistId!.isNotEmpty) {
      return service.fetchArtistDetail(
        baseUrl: baseUrl,
        artistId: target.artistId!,
      );
    }
    if (target.artistName != null && target.artistName!.isNotEmpty) {
      return service.fetchArtistByName(
        baseUrl: baseUrl,
        artistName: target.artistName!,
      );
    }
    return const ArtistDetailResponse();
  },
);

class ArtistProfileScreen extends ConsumerStatefulWidget {
  const ArtistProfileScreen({
    super.key,
    this.artistId,
    this.artistName,
  });

  final String? artistId;
  final String? artistName;

  @override
  ConsumerState<ArtistProfileScreen> createState() =>
      _ArtistProfileScreenState();
}

class _ArtistProfileScreenState extends ConsumerState<ArtistProfileScreen> {
  bool _showAllPopular = false;
  Color? _extractedBannerColor;
  String? _lastBannerUrl;
  String? _recordedArtistId;

  Future<void> _extractBannerColor(String? url) async {
    if (url == null || url.isEmpty || url == _lastBannerUrl) return;
    _lastBannerUrl = url;
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: NetworkImage(url),
        brightness: Brightness.dark,
      );
      if (mounted && _lastBannerUrl == url) {
        setState(() => _extractedBannerColor = scheme.primary);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final target = ArtistRouteTarget(
      artistId: widget.artistId,
      artistName: widget.artistName,
    );
    final detailAsync = ref.watch(artistDetailProvider(target));
    final themeState = ref.watch(zynkThemeProvider);
    final followedArtists = ref.watch(followedArtistsProvider);
    final currentTrack = ref.watch(
      playerControllerProvider.select((s) => s.currentTrack),
    );
    final isPlaying = ref.watch(
      playerControllerProvider.select((s) => s.isPlaying),
    );

    return detailAsync.when(
      loading: () => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: themeState.accent),
            const SizedBox(height: 14),
            Text(
              'Carregando perfil do artista...',
              style: TextStyle(color: themeState.preset.textSecondary),
            ),
          ],
        ),
      ),
      error: (_, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.person_off_rounded, size: 48),
            const SizedBox(height: 12),
            const Text('Não foi possível carregar o perfil deste artista.'),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/search'),
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('Voltar'),
            ),
          ],
        ),
      ),
      data: (detail) {
        final artist = detail.artist;
        if (artist == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.music_off_rounded, size: 48),
                const SizedBox(height: 12),
                Text(
                  'Artista "${widget.artistName ?? ''}" não encontrado.',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () =>
                      context.canPop() ? context.pop() : context.go('/search'),
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Voltar para Busca'),
                ),
              ],
            ),
          );
        }

        // Record in recent artist history once loaded
        if (_recordedArtistId != artist.id) {
          _recordedArtistId = artist.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              ref
                  .read(recentArtistSearchesProvider.notifier)
                  .recordArtist(artist);
              _extractBannerColor(artist.bannerUrl ?? artist.pictureUrl);
            }
          });
        }

        final isFollowing = followedArtists.any((a) => a.id == artist.id);
        final heroTint = _extractedBannerColor ?? themeState.accent;
        final popularTracks = _showAllPopular
            ? detail.topTracks
            : detail.topTracks.take(5).toList();

        return CustomScrollView(
          slivers: [
            // 1. Spotify-style Full-Bleed Artist Hero Banner
            SliverToBoxAdapter(
              child: Container(
                height: 310,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      heroTint.withValues(alpha: 0.72),
                      heroTint.withValues(alpha: 0.28),
                      themeState.preset.background,
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (artist.bannerUrl != null)
                      Positioned(
                        right: -20,
                        top: -20,
                        bottom: -20,
                        width: 440,
                        child: ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            colors: [
                              Colors.transparent,
                              Colors.white,
                              Colors.white,
                            ],
                            stops: [0.0, 0.38, 1.0],
                          ).createShader(bounds),
                          blendMode: BlendMode.dstIn,
                          child: Image.network(
                            artist.bannerUrl!,
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    // Deep cinematic bottom scrim so text always pops
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withValues(alpha: 0.15),
                            Colors.black.withValues(alpha: 0.45),
                            themeState.preset.background,
                          ],
                          stops: const [0.0, 0.65, 1.0],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                    // Top-left back button
                    Positioned(
                      top: 16,
                      left: 20,
                      child: IconButton.filledTonal(
                        tooltip: 'Voltar',
                        onPressed: () => context.canPop()
                            ? context.pop()
                            : context.go('/search'),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: 0.45),
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    ),
                    // Artist info overlay bottom-left
                    Positioned(
                      left: 28,
                      right: 28,
                      bottom: 24,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (artist.pictureUrl != null) ...[
                            Container(
                              width: 112,
                              height: 112,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                  width: 2.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    blurRadius: 24,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: Image.network(
                                  artist.pictureUrl!,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(width: 20),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.verified_rounded,
                                      size: 18,
                                      color: themeState.accent,
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'Artista verificado',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  artist.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .displaySmall
                                      ?.copyWith(
                                        fontSize: 44,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                        height: 1.06,
                                        letterSpacing: -1.0,
                                      ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '${artist.formattedFans}${artist.albums > 0 ? ' • ${artist.albums} lançamentos' : ''}',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.85),
                                  ),
                                ),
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

            // 2. Spotify-style Action Bar (Big Play, Shuffle, Seguir/Seguindo)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 12, 28, 22),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: FilledButton(
                        onPressed: detail.topTracks.isEmpty
                            ? null
                            : () {
                                ref
                                    .read(playerControllerProvider.notifier)
                                    .playTrack(
                                      detail.topTracks.first,
                                      contextQueue: detail.topTracks,
                                    );
                              },
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                          backgroundColor: themeState.accent,
                          foregroundColor: Colors.black,
                        ),
                        child: const Icon(Icons.play_arrow_rounded, size: 32),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Ordem aleatória',
                      onPressed: detail.topTracks.isEmpty
                          ? null
                          : () {
                              final shuffled = [...detail.topTracks]..shuffle();
                              ref
                                  .read(playerControllerProvider.notifier)
                                  .playTrack(
                                    shuffled.first,
                                    contextQueue: shuffled,
                                  );
                            },
                      iconSize: 28,
                      icon: Icon(
                        Icons.shuffle_rounded,
                        color: themeState.preset.textSecondary,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final nowFollowing = await ref
                            .read(followedArtistsProvider.notifier)
                            .toggleFollow(artist);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                nowFollowing
                                    ? 'Você agora segue ${artist.name}!'
                                    : 'Você deixou de seguir ${artist.name}.',
                              ),
                            ),
                          );
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        backgroundColor: isFollowing
                            ? themeState.accent.withValues(alpha: 0.16)
                            : Colors.transparent,
                        side: BorderSide(
                          color: isFollowing
                              ? themeState.accent
                              : themeState.preset.border,
                          width: 1.5,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      icon: Icon(
                        isFollowing
                            ? Icons.check_rounded
                            : Icons.person_add_alt_1_rounded,
                        size: 18,
                        color: isFollowing
                            ? themeState.accent
                            : themeState.preset.textPrimary,
                      ),
                      label: Text(
                        isFollowing ? 'Seguindo' : 'Seguir',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: isFollowing
                              ? themeState.accent
                              : themeState.preset.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. Populares (Numbered Tracks with Right-Click Menu & Active Highlight)
            if (popularTracks.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 4, 28, 10),
                  child: Text(
                    'Populares',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList.builder(
                  itemCount: popularTracks.length,
                  itemBuilder: (context, index) {
                    final track = popularTracks[index];
                    final isCurrent = currentTrack?.id == track.id;
                    return _ArtistPopularTrackRow(
                      rank: index + 1,
                      track: track,
                      isCurrent: isCurrent,
                      isPlaying: isCurrent && isPlaying,
                      accent: themeState.accent,
                      secondaryText: themeState.preset.textSecondary,
                      contextQueue: detail.topTracks,
                    );
                  },
                ),
              ),
              if (detail.topTracks.length > 5)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 6, 28, 18),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(
                          () => _showAllPopular = !_showAllPopular,
                        ),
                        child: Text(
                          _showAllPopular ? 'Ver menos' : 'Ver mais',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
            ],

            // 4. Discografia (Álbuns & Singles)
            if (detail.albums.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 18, 28, 12),
                  child: Text(
                    'Discografia',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 222,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    itemCount: detail.albums.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (context, i) {
                      final album = detail.albums[i];
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => context.go(
                          '/search?q=${Uri.encodeQueryComponent('${artist.name} ${album.title}')}',
                        ),
                        child: Container(
                          width: 156,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: themeState.preset.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: themeState.preset.border
                                  .withValues(alpha: 0.6),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AspectRatio(
                                aspectRatio: 1,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: album.coverUrl != null
                                      ? Image.network(
                                          album.coverUrl!,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => Container(
                                            color: themeState
                                                .preset.surfaceElevated,
                                            child: const Icon(
                                                Icons.album_rounded),
                                          ),
                                        )
                                      : Container(
                                          color:
                                              themeState.preset.surfaceElevated,
                                          child:
                                              const Icon(Icons.album_rounded),
                                        ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                album.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${album.year.isNotEmpty ? '${album.year} • ' : ''}${album.typeLabel}',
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
                      );
                    },
                  ),
                ),
              ),
            ],

            // 5. Artistas parecidos
            if (detail.relatedArtists.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 26, 28, 12),
                  child: Text(
                    'Os fãs também curtem',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 182,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    itemCount: detail.relatedArtists.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 16),
                    itemBuilder: (context, i) {
                      final rel = detail.relatedArtists[i];
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => context.push('/artist/${rel.id}'),
                        child: SizedBox(
                          width: 126,
                          child: Column(
                            children: [
                              CircleAvatar(
                                radius: 56,
                                backgroundColor:
                                    themeState.preset.surfaceElevated,
                                backgroundImage: rel.pictureUrl != null
                                    ? NetworkImage(rel.pictureUrl!)
                                    : null,
                                child: rel.pictureUrl == null
                                    ? const Icon(Icons.person_rounded, size: 36)
                                    : null,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                rel.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                'Artista',
                                style: TextStyle(
                                  fontSize: 11.5,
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
              ),
            ],

            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        );
      },
    );
  }
}

class _ArtistPopularTrackRow extends ConsumerWidget {
  const _ArtistPopularTrackRow({
    required this.rank,
    required this.track,
    required this.isCurrent,
    required this.isPlaying,
    required this.accent,
    required this.secondaryText,
    required this.contextQueue,
  });

  final int rank;
  final Track track;
  final bool isCurrent;
  final bool isPlaying;
  final Color accent;
  final Color secondaryText;
  final List<Track> contextQueue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final libraryTrack = ref.watch(
      libraryControllerProvider.select(
        (s) => s.tracks.where((t) => t.id == track.id).firstOrNull,
      ),
    );
    final isLiked = libraryTrack?.isLiked ?? track.isLiked;

    return TrackContextMenuRegion(
      track: track.copyWith(isLiked: isLiked),
      contextQueue: contextQueue,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          await ref
              .read(libraryControllerProvider.notifier)
              .saveTrackToLibrary(track);
          await ref.read(playerControllerProvider.notifier).playTrack(
                track,
                contextQueue: contextQueue,
              );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: isCurrent ? accent.withValues(alpha: 0.12) : null,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: isCurrent
                    ? Icon(
                        isPlaying
                            ? Icons.graphic_eq_rounded
                            : Icons.pause_rounded,
                        size: 18,
                        color: accent,
                      )
                    : Text(
                        '$rank',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: secondaryText,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              TrackArtwork(track: track, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: isCurrent ? accent : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.album,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: secondaryText),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: isLiked ? 'Descurtir' : 'Curtir',
                onPressed: () async {
                  await ref
                      .read(libraryControllerProvider.notifier)
                      .saveTrackToLibrary(track);
                  await ref
                      .read(libraryControllerProvider.notifier)
                      .toggleLike(track.id);
                  ref
                      .read(playerControllerProvider.notifier)
                      .syncTrackLikedStatus(track.id, !isLiked);
                },
                icon: Icon(
                  isLiked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 19,
                  color: isLiked ? accent : secondaryText,
                ),
              ),
              SizedBox(
                width: 48,
                child: Text(
                  formatDuration(track.duration),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 12.5, color: secondaryText),
                ),
              ),
              IconButton(
                tooltip: 'Mais opções',
                onPressed: () => showTrackActionSheet(
                  context,
                  ref,
                  track.copyWith(isLiked: isLiked),
                  contextQueue: contextQueue,
                ),
                icon: Icon(
                  Icons.more_horiz_rounded,
                  size: 20,
                  color: secondaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
