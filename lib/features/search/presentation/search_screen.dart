import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/models/music_source.dart';
import '../../../core/models/track.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/source_badge.dart';
import '../../../core/widgets/track_action_menu.dart';
import '../../../core/widgets/track_artwork.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../library/controller/library_controller.dart';
import '../../player/controller/player_controller.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _ctrl;
  MusicSource? _sourceFilter;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialQuery);
    if (widget.initialQuery.trim().isNotEmpty) {
      Future.microtask(() => _runOnlineSearch(widget.initialQuery));
    }
  }

  @override
  void didUpdateWidget(covariant SearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery != oldWidget.initialQuery &&
        widget.initialQuery.isNotEmpty) {
      _ctrl.text = widget.initialQuery;
      _runOnlineSearch(widget.initialQuery);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      ref.read(libraryControllerProvider.notifier).searchOfficialApis('');
      return;
    }
    if (value.trim().length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 220), () {
      _runOnlineSearch(value);
    });
  }

  Future<void> _runOnlineSearch(String query) async {
    if (!mounted) return;
    await ref.read(libraryControllerProvider.notifier).searchOfficialApis(
          query,
          sourceFilter: _sourceFilter == MusicSource.local ? null : _sourceFilter,
        );
  }

  Future<void> _playRemoteTrack(Track track, List<Track> queue) async {
    await ref.read(libraryControllerProvider.notifier).saveTrackToLibrary(track);
    await ref
        .read(playerControllerProvider.notifier)
        .playTrack(track, contextQueue: queue);
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryControllerProvider);
    final currentTrackId = ref.watch(
      playerControllerProvider.select((s) => s.currentTrack?.id),
    );
    final themeState = ref.watch(zynkThemeProvider);
    final query = _ctrl.text.trim().toLowerCase();

    final localMatches = library.tracks.where((track) {
      if (_sourceFilter != null && track.source != _sourceFilter) return false;
      if (query.isEmpty) return true;
      return track.title.toLowerCase().contains(query) ||
          track.artist.toLowerCase().contains(query) ||
          track.album.toLowerCase().contains(query);
    }).toList();

    final remoteMatches = library.remoteSearchResults.where((track) {
      if (_sourceFilter != null && track.source != _sourceFilter) return false;
      return true;
    }).toList();

    final topArtist = library.remoteTopArtist;
    final topArtistTracks = library.remoteTopArtistTracks;
    final suggestedArtists = library.remoteArtists;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 150),
      children: [
        Text('Buscar', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text(
          'Pesquise artistas ou músicas — veja o perfil, as mais em alta e dê play automático.',
          style: TextStyle(color: themeState.preset.textSecondary),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _ctrl,
          onChanged: _onQueryChanged,
          onSubmitted: _runOnlineSearch,
          decoration: InputDecoration(
            hintText: 'Ex: Marília Mendonça, Matuê, The Weeknd, Jorge & Mateus...',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: library.isSearchingRemote
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    ),
                  )
                : (_ctrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _ctrl.clear();
                          setState(() {});
                          ref
                              .read(libraryControllerProvider.notifier)
                              .searchOfficialApis('');
                        },
                      )
                    : null),
          ),
        ),
        const SizedBox(height: 12),

        // Instant suggestion pills for matching artists while searching
        if (query.isNotEmpty && suggestedArtists.isNotEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    'Sugestões:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: themeState.preset.textSecondary,
                    ),
                  ),
                ),
                ...suggestedArtists.map((artist) {
                  final selected = topArtist?.id == artist.id;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: artist.pictureUrl != null
                          ? CircleAvatar(
                              backgroundImage: NetworkImage(artist.pictureUrl!),
                            )
                          : const Icon(Icons.person_rounded, size: 16),
                      label: Text(
                        artist.name,
                        style: TextStyle(
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                      backgroundColor: selected
                          ? themeState.accent.withValues(alpha: 0.22)
                          : null,
                      onPressed: () => ref
                          .read(libraryControllerProvider.notifier)
                          .selectArtistSpotlight(artist),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Source filter chips
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Tudo'),
              selected: _sourceFilter == null,
              onSelected: (_) {
                setState(() => _sourceFilter = null);
                if (_ctrl.text.trim().length >= 2) {
                  _runOnlineSearch(_ctrl.text);
                }
              },
            ),
            ...MusicSource.values
                .where((s) => s != MusicSource.spotify)
                .map((s) {
              return ChoiceChip(
                avatar: Icon(s.icon, size: 15, color: s.badgeColor),
                label: Text(s.label),
                selected: _sourceFilter == s,
                onSelected: (_) {
                  setState(() => _sourceFilter = s);
                  if (_ctrl.text.trim().length >= 2 && s != MusicSource.local) {
                    _runOnlineSearch(_ctrl.text);
                  }
                },
              );
            }),
          ],
        ),

        if (library.remoteError != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: themeState.accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border:
                  Border.all(color: themeState.accent.withValues(alpha: 0.35)),
            ),
            child: Text(
              library.remoteError!,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
        const SizedBox(height: 22),

        // Quick browse tiles when search bar is empty
        if (query.isEmpty) ...[
          Text(
            'Buscas Rápidas',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: const [
              _MoodTile(label: 'Marília Mendonça', color: Color(0xFFEC4899)),
              _MoodTile(label: 'Matuê', color: Color(0xFF9D6BFF)),
              _MoodTile(label: 'The Weeknd', color: Color(0xFFFF3B5C)),
              _MoodTile(label: 'Henrique & Juliano', color: Color(0xFFFF8A00)),
              _MoodTile(label: 'Billie Eilish', color: Color(0xFF1DB954)),
              _MoodTile(label: 'Veigh', color: Color(0xFF00E5FF)),
            ].map((tile) {
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  _ctrl.text = tile.label;
                  setState(() {});
                  _runOnlineSearch(tile.label);
                },
                child: tile,
              );
            }).toList(),
          ),
          const SizedBox(height: 26),
        ],

        // SPOTIFY-STYLE ARTIST SPOTLIGHT + TOP TRACKS OF THE ARTIST
        if (query.isNotEmpty && topArtist != null) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 820;
              final artistCard = _ArtistSpotlightCard(
                artist: topArtist,
                accent: themeState.accent,
                isLoading: library.isLoadingArtist,
                hasTracks: topArtistTracks.isNotEmpty,
                onPlayAll: () {
                  if (topArtistTracks.isNotEmpty) {
                    _playRemoteTrack(topArtistTracks.first, topArtistTracks);
                  }
                },
                onQueueAll: () {
                  for (final t in topArtistTracks) {
                    ref.read(playerControllerProvider.notifier).addToQueue(t);
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${topArtistTracks.length} músicas de ${topArtist.name} adicionadas à fila.',
                      ),
                    ),
                  );
                },
              );

              final topTracksSection = _ArtistTopTracksCard(
                artistName: topArtist.name,
                tracks: topArtistTracks,
                isLoading: library.isLoadingArtist,
                currentTrackId: currentTrackId,
                onPlay: (t) => _playRemoteTrack(t, topArtistTracks),
                onPlayNext: (t) {
                  ref.read(playerControllerProvider.notifier).playNext(t);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('"${t.title}" tocará a seguir.')),
                  );
                },
                onMore: (t) => showTrackActionSheet(
                  context,
                  ref,
                  t,
                  contextQueue: topArtistTracks,
                ),
              );

              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 310, child: artistCard),
                    const SizedBox(width: 18),
                    Expanded(child: topTracksSection),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  artistCard,
                  const SizedBox(height: 16),
                  topTracksSection,
                ],
              );
            },
          ),
          const SizedBox(height: 24),
        ],

        // Other matching artists row
        if (query.isNotEmpty && suggestedArtists.length > 1) ...[
          Text(
            'Artistas relacionados',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 152,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: suggestedArtists.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final artist = suggestedArtists[index];
                final selected = topArtist?.id == artist.id;
                return SizedBox(
                  width: 128,
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: selected
                            ? themeState.accent
                            : themeState.preset.border,
                        width: selected ? 1.8 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => ref
                          .read(libraryControllerProvider.notifier)
                          .selectArtistSpotlight(artist),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircleAvatar(
                              radius: 38,
                              backgroundColor:
                                  themeState.accent.withValues(alpha: 0.2),
                              backgroundImage: artist.pictureUrl != null
                                  ? NetworkImage(artist.pictureUrl!)
                                  : null,
                              child: artist.pictureUrl == null
                                  ? const Icon(Icons.person_rounded, size: 32)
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
                                fontSize: 12.5,
                              ),
                            ),
                            Text(
                              artist.formattedFans,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
        ],

        // Online Tracks & Videos
        if (query.isNotEmpty &&
            (library.isSearchingRemote || remoteMatches.isNotEmpty)) ...[
          Row(
            children: [
              Text(
                'Músicas & Vídeos (${remoteMatches.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (library.isSearchingRemote) ...[
                const SizedBox(width: 10),
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          ...remoteMatches.map((track) {
            final isCurrent = currentTrackId == track.id;
            return _SearchTrackRow(
              track: track,
              isCurrent: isCurrent,
              onPlay: () => _playRemoteTrack(track, remoteMatches),
              onPlayNext: () {
                ref.read(playerControllerProvider.notifier).playNext(track);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('"${track.title}" tocará a seguir.')),
                );
              },
              onMore: () => showTrackActionSheet(
                context,
                ref,
                track,
                contextQueue: remoteMatches,
              ),
            );
          }),
          const SizedBox(height: 24),
        ],

        if (localMatches.isNotEmpty || query.isEmpty) ...[
          Text(
            'Na sua biblioteca (${localMatches.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          if (localMatches.isEmpty &&
              remoteMatches.isEmpty &&
              topArtist == null &&
              !library.isSearchingRemote)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  query.isEmpty
                      ? 'Suas músicas salvas e tocadas aparecerão aqui.'
                      : 'Nenhuma música encontrada para "${_ctrl.text}".',
                  style: TextStyle(color: themeState.preset.textSecondary),
                ),
              ),
            )
          else
            ...localMatches.map((track) {
              final isCurrent = currentTrackId == track.id;
              return _SearchTrackRow(
                track: track,
                isCurrent: isCurrent,
                onPlay: () => ref
                    .read(playerControllerProvider.notifier)
                    .playTrack(track, contextQueue: localMatches),
                onPlayNext: () {
                  ref.read(playerControllerProvider.notifier).playNext(track);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('"${track.title}" tocará a seguir.')),
                  );
                },
                onMore: () => showTrackActionSheet(
                  context,
                  ref,
                  track,
                  contextQueue: localMatches,
                ),
              );
            }),
        ],
      ],
    );
  }
}

class _ArtistSpotlightCard extends StatelessWidget {
  const _ArtistSpotlightCard({
    required this.artist,
    required this.accent,
    required this.isLoading,
    required this.hasTracks,
    required this.onPlayAll,
    required this.onQueueAll,
  });

  final ArtistProfile artist;
  final Color accent;
  final bool isLoading;
  final bool hasTracks;
  final VoidCallback onPlayAll;
  final VoidCallback onQueueAll;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.25),
            Theme.of(context).cardColor,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 44,
                backgroundColor: accent.withValues(alpha: 0.2),
                backgroundImage: artist.pictureUrl != null
                    ? NetworkImage(artist.pictureUrl!)
                    : null,
                child: artist.pictureUrl == null
                    ? const Icon(Icons.person_rounded, size: 42)
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'ARTISTA',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      artist.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      artist.formattedFans,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: !hasTracks || isLoading ? null : onPlayAll,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text(
                  'Tocar mais em alta',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              OutlinedButton.icon(
                onPressed: !hasTracks || isLoading ? null : onQueueAll,
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                icon: const Icon(Icons.queue_music_rounded, size: 18),
                label: const Text('Fila'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ArtistTopTracksCard extends StatelessWidget {
  const _ArtistTopTracksCard({
    required this.artistName,
    required this.tracks,
    required this.isLoading,
    required this.currentTrackId,
    required this.onPlay,
    required this.onPlayNext,
    required this.onMore,
  });

  final String artistName;
  final List<Track> tracks;
  final bool isLoading;
  final String? currentTrackId;
  final ValueChanged<Track> onPlay;
  final ValueChanged<Track> onPlayNext;
  final ValueChanged<Track> onMore;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_fire_department_rounded,
                    size: 20, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mais em alta de $artistName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (tracks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('Sem faixas em destaque no momento.'),
              )
            else
              ...List.generate(tracks.take(6).length, (i) {
                final track = tracks[i];
                final isCurrent = track.id == currentTrackId;
                return ListTile(
                  dense: true,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  tileColor: isCurrent ? accent.withValues(alpha: 0.14) : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  leading: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 20,
                        child: Text(
                          '${i + 1}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: isCurrent ? accent : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TrackArtwork(track: track, size: 42),
                    ],
                  ),
                  title: Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: isCurrent ? accent : null,
                    ),
                  ),
                  subtitle: Text(
                    track.album,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatDuration(track.duration),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      IconButton(
                        tooltip: 'Tocar a seguir',
                        icon: const Icon(Icons.playlist_play_rounded, size: 19),
                        onPressed: () => onPlayNext(track),
                      ),
                      IconButton(
                        icon: const Icon(Icons.more_vert_rounded, size: 19),
                        onPressed: () => onMore(track),
                      ),
                    ],
                  ),
                  onTap: () => onPlay(track),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _SearchTrackRow extends StatelessWidget {
  const _SearchTrackRow({
    required this.track,
    required this.isCurrent,
    required this.onPlay,
    required this.onPlayNext,
    required this.onMore,
  });

  final Track track;
  final bool isCurrent;
  final VoidCallback onPlay;
  final VoidCallback onPlayNext;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      tileColor: isCurrent ? accent.withValues(alpha: 0.12) : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      leading: TrackArtwork(track: track, size: 50, showSourceDot: true),
      title: Text(
        track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: isCurrent ? accent : null,
        ),
      ),
      subtitle: Row(
        children: [
          Flexible(
            child: Text(
              '${track.artist} • ${track.album}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          SourceBadge(source: track.source, compact: true),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatDuration(track.duration),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          IconButton(
            tooltip: 'Tocar a seguir (Play Next)',
            icon: const Icon(Icons.playlist_play_rounded, size: 20),
            onPressed: onPlayNext,
          ),
          IconButton(
            icon: const Icon(Icons.more_vert_rounded, size: 20),
            onPressed: onMore,
          ),
        ],
      ),
      onTap: onPlay,
    );
  }
}

class _MoodTile extends StatelessWidget {
  const _MoodTile({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 176,
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.72),
            color.withValues(alpha: 0.25),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 14,
        ),
      ),
    );
  }
}
