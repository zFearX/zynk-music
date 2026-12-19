import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/models/playlist.dart';
import '../../../core/models/track.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/playlist_cover.dart';
import '../../../core/widgets/source_badge.dart';
import '../../../core/widgets/track_action_menu.dart';
import '../../../core/widgets/track_artwork.dart';
import '../../player/controller/player_controller.dart';
import '../../../services/sources/music_source_service.dart';
import '../controller/collab_playlist_controller.dart';
import '../controller/library_controller.dart';
import 'import_playlist_dialog.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, this.selectedPlaylistId});

  final String? selectedPlaylistId;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

enum _LibraryTab { playlists, collab, liked, local, all }

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  _LibraryTab _tab = _LibraryTab.playlists;
  String? _openPlaylistId;
  String? _openCollabCode;
  bool _isReorderingPlaylists = false;

  @override
  void initState() {
    super.initState();
    _openPlaylistId = widget.selectedPlaylistId;
  }

  @override
  void didUpdateWidget(covariant LibraryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedPlaylistId != oldWidget.selectedPlaylistId) {
      _openCollabCode = null;
      _openPlaylistId = widget.selectedPlaylistId;
    } else if (widget.selectedPlaylistId != null && _openCollabCode != null) {
      _openCollabCode = null;
      _openPlaylistId = widget.selectedPlaylistId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryControllerProvider);
    final collabState = ref.watch(collabPlaylistProvider);
    final creds = ref.watch(sourceCredentialsProvider);
    final themeState = ref.watch(zynkThemeProvider);

    if (_openCollabCode != null) {
      final cpl = collabState.playlists
          .where((p) => p.code == _openCollabCode)
          .firstOrNull;
      if (cpl != null) {
        return _CollabPlaylistDetailView(
          playlist: cpl,
          onBack: () => setState(() => _openCollabCode = null),
        );
      }
    }

    if (_openPlaylistId != null) {
      final playlist = library.playlists
          .where((p) => p.id == _openPlaylistId)
          .firstOrNull;
      if (playlist != null) {
        return _PlaylistDetailView(
          playlist: playlist,
          tracks: library.tracksForPlaylist(playlist),
          onBack: () => setState(() => _openPlaylistId = null),
          onConvertedToCollab: (code) => setState(() {
            _openPlaylistId = null;
            _tab = _LibraryTab.collab;
            _openCollabCode = code;
          }),
        );
      }
    }

    final isCompactMobile = MediaQuery.sizeOf(context).width < 680;

    Future<void> handleImportFiles() async {
      final count = await ref
          .read(libraryControllerProvider.notifier)
          .importLocalFiles();
      if (context.mounted && count > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count música(s) local importada(s)!')),
        );
      }
    }

    Future<void> handleImportFolder() async {
      final count = await ref
          .read(libraryControllerProvider.notifier)
          .importLocalFolder();
      if (context.mounted && count > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count música(s) importada(s) da pasta!')),
        );
      }
    }

    Future<void> handleSyncSpotify() async {
      try {
        final res = await ref
            .read(libraryControllerProvider.notifier)
            .importSpotifyLibrary();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Spotify sincronizado: ${res.tracksImported} faixas e ${res.playlistsImported} playlists!',
              ),
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erro: $e')),
          );
        }
      }
    }

    Future<void> handleImportPlaylist() async {
      final imported = await showImportPlaylistDialog(context, ref);
      if (context.mounted && imported != null) {
        setState(() => _openPlaylistId = imported.id);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Playlist "${imported.name}" importada com ${imported.trackIds.length} músicas!',
            ),
          ),
        );
      }
    }

    final tabChips = <Widget>[
      ChoiceChip(
        label: Text('Playlists (${library.playlists.length})'),
        selected: _tab == _LibraryTab.playlists,
        onSelected: (_) => setState(() => _tab = _LibraryTab.playlists),
      ),
      ChoiceChip(
        label: Text('Colaborativas (${collabState.playlists.length})'),
        selected: _tab == _LibraryTab.collab,
        onSelected: (_) {
          setState(() {
            _tab = _LibraryTab.collab;
            _isReorderingPlaylists = false;
          });
          ref.read(collabPlaylistProvider.notifier).refresh();
        },
      ),
      ChoiceChip(
        label: Text('Curtidas (${library.likedTracks.length})'),
        selected: _tab == _LibraryTab.liked,
        onSelected: (_) => setState(() {
          _tab = _LibraryTab.liked;
          _isReorderingPlaylists = false;
        }),
      ),
      ChoiceChip(
        label: Text('Locais (${library.localTracks.length})'),
        selected: _tab == _LibraryTab.local,
        onSelected: (_) => setState(() {
          _tab = _LibraryTab.local;
          _isReorderingPlaylists = false;
        }),
      ),
      ChoiceChip(
        label: Text('Todas (${library.tracks.length})'),
        selected: _tab == _LibraryTab.all,
        onSelected: (_) => setState(() {
          _tab = _LibraryTab.all;
          _isReorderingPlaylists = false;
        }),
      ),
    ];

    final libraryHeader = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isCompactMobile)
          Row(
            children: [
              Expanded(
                child: Text(
                  'Sua Biblioteca',
                  style: Theme.of(context).textTheme.headlineSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_tab == _LibraryTab.playlists && library.playlists.length > 1)
                IconButton(
                  tooltip: _isReorderingPlaylists
                      ? 'Concluir ordem'
                      : 'Reordenar playlists',
                  onPressed: () => setState(
                    () => _isReorderingPlaylists = !_isReorderingPlaylists,
                  ),
                  icon: Icon(
                    _isReorderingPlaylists
                        ? Icons.check_rounded
                        : Icons.swap_vert_rounded,
                    color: _isReorderingPlaylists ? themeState.accent : null,
                  ),
                ),
              PopupMenuButton<String>(
                tooltip: 'Criar ou importar',
                onSelected: (value) {
                  if (value == 'new') {
                    showCreatePlaylistDialog(context, ref);
                  } else if (value == 'import_pl') {
                    handleImportPlaylist();
                  } else if (value == 'import_files') {
                    handleImportFiles();
                  } else if (value == 'import_folder') {
                    handleImportFolder();
                  } else if (value == 'spotify') {
                    handleSyncSpotify();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'new',
                    child: Row(
                      children: [
                        Icon(Icons.add_rounded, size: 19),
                        SizedBox(width: 10),
                        Text('Nova Playlist'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'import_pl',
                    child: Row(
                      children: [
                        Icon(Icons.cloud_download_rounded, size: 19),
                        SizedBox(width: 10),
                        Text('Importar Playlist (Link)'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'import_files',
                    child: Row(
                      children: [
                        Icon(Icons.audio_file_rounded, size: 19),
                        SizedBox(width: 10),
                        Text('Importar Arquivos'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'import_folder',
                    child: Row(
                      children: [
                        Icon(Icons.create_new_folder_rounded, size: 19),
                        SizedBox(width: 10),
                        Text('Importar Pasta'),
                      ],
                    ),
                  ),
                  if (creds.isSpotifyConnected)
                    const PopupMenuItem(
                      value: 'spotify',
                      child: Row(
                        children: [
                          Icon(
                            Icons.graphic_eq_rounded,
                            size: 19,
                            color: Color(0xFF1DB954),
                          ),
                          SizedBox(width: 10),
                          Text('Sincronizar Spotify'),
                        ],
                      ),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: themeState.accent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_rounded,
                        size: 18,
                        color: themeState.accent.computeLuminance() > 0.42
                            ? const Color(0xFF090B10)
                            : Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Novo',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: themeState.accent.computeLuminance() > 0.42
                              ? const Color(0xFF090B10)
                              : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          )
        else
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 12,
            spacing: 12,
            children: [
              Text(
                'Sua Biblioteca',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: handleImportFiles,
                    icon: const Icon(Icons.audio_file_rounded, size: 18),
                    label: const Text('Importar Arquivos'),
                  ),
                  OutlinedButton.icon(
                    onPressed: handleImportFolder,
                    icon: const Icon(Icons.create_new_folder_rounded, size: 18),
                    label: const Text('Importar Pasta'),
                  ),
                  if (creds.isSpotifyConnected)
                    OutlinedButton.icon(
                      onPressed: handleSyncSpotify,
                      icon: const Icon(
                        Icons.graphic_eq_rounded,
                        size: 18,
                        color: Color(0xFF1DB954),
                      ),
                      label: const Text('Sincronizar Spotify'),
                    ),
                  OutlinedButton.icon(
                    onPressed: handleImportPlaylist,
                    icon: const Icon(Icons.cloud_download_rounded, size: 18),
                    label: const Text('Importar Playlist'),
                  ),
                  FilledButton.icon(
                    onPressed: () => showCreatePlaylistDialog(context, ref),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Nova Playlist'),
                  ),
                ],
              ),
            ],
          ),
        SizedBox(height: isCompactMobile ? 12 : 18),
        if (isCompactMobile)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int i = 0; i < tabChips.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  tabChips[i],
                ],
              ],
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...tabChips,
              if (_tab == _LibraryTab.playlists && library.playlists.isNotEmpty)
                _isReorderingPlaylists
                    ? FilledButton.tonalIcon(
                        onPressed: () =>
                            setState(() => _isReorderingPlaylists = false),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Concluir ordem'),
                      )
                    : OutlinedButton.icon(
                        onPressed: () {
                          if (library.playlists.length < 2) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Crie pelo menos 2 playlists para alterar a ordem.',
                                ),
                              ),
                            );
                            return;
                          }
                          setState(() => _isReorderingPlaylists = true);
                        },
                        icon: const Icon(Icons.swap_vert_rounded, size: 18),
                        label: const Text('Reordenar playlists'),
                      ),
            ],
          ),
        SizedBox(height: isCompactMobile ? 14 : 20),
      ],
    );

    if (_tab == _LibraryTab.playlists &&
        _isReorderingPlaylists &&
        library.playlists.length > 1) {
      return _ReorderablePlaylistsList(
        header: libraryHeader,
        playlists: library.playlists,
        onOpen: (id) => setState(() {
          _isReorderingPlaylists = false;
          _openPlaylistId = id;
        }),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 120),
      children: [
        libraryHeader,
        if (_tab == _LibraryTab.playlists)
          _PlaylistsGrid(
            playlists: library.playlists,
            onOpen: (id) => setState(() => _openPlaylistId = id),
          )
        else if (_tab == _LibraryTab.collab)
          _CollabPlaylistsSection(
            playlists: collabState.playlists,
            isLoading: collabState.isLoading,
            onOpen: (code) => setState(() => _openCollabCode = code),
          )
        else if (_tab == _LibraryTab.liked)
          _TrackListSection(
            tracks: library.likedTracks,
            emptyText: 'Curta músicas para montar sua coleção de favoritas.',
            themeState: themeState,
          )
        else if (_tab == _LibraryTab.local)
          _TrackListSection(
            tracks: library.localTracks,
            emptyText:
                'Nenhuma música local importada ainda. Use "Importar Arquivos" ou "Importar Pasta" acima para tocar MP3, FLAC, M4A e WAV sem anúncios.',
            themeState: themeState,
          )
        else
          _TrackListSection(
            tracks: library.tracks,
            emptyText: 'Sua biblioteca está vazia.',
            themeState: themeState,
          ),
      ],
    );
  }
}

class _PlaylistsGrid extends ConsumerWidget {
  const _PlaylistsGrid({
    required this.playlists,
    required this.onOpen,
  });

  final List<PlaylistModel> playlists;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryControllerProvider);

    if (playlists.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Center(child: Text('Crie sua primeira playlist acima.')),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 1040
            ? 5
            : (constraints.maxWidth >= 780
                ? 4
                : (constraints.maxWidth >= 520 ? 3 : 2));
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: playlists.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: 0.76,
          ),
          itemBuilder: (context, index) {
            final pl = playlists[index];
            final plTracks = library.tracksForPlaylist(pl);
            return PlaylistContextMenuRegion(
              playlist: pl,
              tracks: plTracks,
              onEdit: () => _showEditPlaylistDialog(context, ref, pl, plTracks),
              onDelete: () => ref
                  .read(libraryControllerProvider.notifier)
                  .deletePlaylist(pl.id),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onOpen(pl.id),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: LayoutBuilder(
                            builder: (ctx, box) {
                              final side = box.maxWidth < box.maxHeight
                                  ? box.maxWidth
                                  : box.maxHeight;
                              return Stack(
                                fit: StackFit.expand,
                                children: [
                                  PlaylistCover(
                                    playlist: pl,
                                    tracks: plTracks,
                                    width: side,
                                    height: side,
                                    borderRadius: 14,
                                    iconSize: 44,
                                  ),
                                  Positioned(
                                    right: 8,
                                    bottom: 8,
                                    child: FilledButton(
                                      onPressed: () {
                                        if (plTracks.isNotEmpty) {
                                          ref
                                              .read(
                                                playerControllerProvider
                                                    .notifier,
                                              )
                                              .playTrack(
                                                plTracks.first,
                                                contextQueue: plTracks,
                                              );
                                        }
                                      },
                                      style: FilledButton.styleFrom(
                                        shape: const CircleBorder(),
                                        padding: const EdgeInsets.all(10),
                                        minimumSize: const Size(40, 40),
                                        elevation: 6,
                                      ),
                                      child: const Icon(
                                        Icons.play_arrow_rounded,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          pl.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${pl.trackIds.length} músicas',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ReorderablePlaylistsList extends ConsumerWidget {
  const _ReorderablePlaylistsList({
    required this.header,
    required this.playlists,
    required this.onOpen,
  });

  final Widget header;
  final List<PlaylistModel> playlists;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryControllerProvider);
    final notifier = ref.read(libraryControllerProvider.notifier);

    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 120),
      autoScrollerVelocityScalar: 50,
      buildDefaultDragHandles: false,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 4),
            child: Text(
              'Arraste pelo ícone ≡ ou use as setas para mudar a ordem das suas playlists.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
      itemCount: playlists.length,
      onReorderItem: (oldIndex, newIndex) =>
          notifier.reorderPlaylists(oldIndex, newIndex),
      itemBuilder: (context, index) {
        final pl = playlists[index];
        final plTracks = library.tracksForPlaylist(pl);
        return Card(
          key: ValueKey('pl_order_${pl.id}'),
          margin: const EdgeInsets.symmetric(vertical: 4),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            leading: PlaylistCover(
              playlist: pl,
              tracks: plTracks,
              width: 46,
              height: 46,
              borderRadius: 12,
              iconSize: 22,
            ),
            title: Text(
              pl.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text('${pl.trackIds.length} músicas'),
            onTap: () => onOpen(pl.id),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Mover para cima',
                  icon: const Icon(Icons.keyboard_arrow_up_rounded),
                  onPressed: index == 0
                      ? null
                      : () => notifier.reorderPlaylists(index, index - 1),
                ),
                IconButton(
                  tooltip: 'Mover para baixo',
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  onPressed: index == playlists.length - 1
                      ? null
                      : () => notifier.reorderPlaylists(index, index + 1),
                ),
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(Icons.drag_handle_rounded, size: 22),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TrackListSection extends ConsumerWidget {
  const _TrackListSection({
    required this.tracks,
    required this.emptyText,
    required this.themeState,
  });

  final List<Track> tracks;
  final String emptyText;
  final ZynkThemeState themeState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playingInfo = ref.watch(
      playerControllerProvider.select((s) => (s.currentTrack?.id, s.isPlaying)),
    );
    final accent = themeState.accent;

    if (tracks.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Center(
            child: Text(
              emptyText,
              textAlign: TextAlign.center,
              style: TextStyle(color: themeState.preset.textSecondary),
            ),
          ),
        ),
      );
    }

    return Column(
      children: tracks.map((track) {
        final isCurrent = playingInfo.$1 == track.id;
        final isPlayingNow = isCurrent && playingInfo.$2;
        return TrackContextMenuRegion(
          track: track,
          contextQueue: tracks,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            decoration: isCurrent
                ? BoxDecoration(
                    color: accent.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: accent.withValues(alpha: 0.4)),
                  )
                : null,
            child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: TrackArtwork(track: track, size: 46, showSourceDot: true),
            title: Row(
              children: [
                if (isCurrent) ...[
                  Icon(
                    isPlayingNow
                        ? Icons.graphic_eq_rounded
                        : Icons.pause_rounded,
                    size: 16,
                    color: accent,
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                      color: isCurrent ? accent : null,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Row(
              children: [
                Flexible(
                  child: Text(
                    track.artist,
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
                  tooltip: 'Tocar a seguir',
                  icon: const Icon(Icons.playlist_play_rounded, size: 20),
                  onPressed: () {
                    ref.read(playerControllerProvider.notifier).playNext(track);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('"${track.title}" tocará a seguir.'),
                      ),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.more_vert_rounded, size: 20),
                  onPressed: () => showTrackActionSheet(
                    context,
                    ref,
                    track,
                    contextQueue: tracks,
                  ),
                ),
              ],
            ),
            onTap: () => ref
                .read(playerControllerProvider.notifier)
                .playTrack(track, contextQueue: tracks),
          ),
        ),
        );
      }).toList(),
    );
  }
}

class _PlaylistDetailView extends ConsumerStatefulWidget {
  const _PlaylistDetailView({
    required this.playlist,
    required this.tracks,
    required this.onBack,
    required this.onConvertedToCollab,
  });

  final PlaylistModel playlist;
  final List<Track> tracks;
  final VoidCallback onBack;
  final ValueChanged<String> onConvertedToCollab;

  @override
  ConsumerState<_PlaylistDetailView> createState() =>
      _PlaylistDetailViewState();
}

class _PlaylistDetailViewState extends ConsumerState<_PlaylistDetailView> {
  Color? _extractedBannerColor;
  String? _lastCoverKey;

  @override
  void initState() {
    super.initState();
    _extractCoverColor();
  }

  @override
  void didUpdateWidget(covariant _PlaylistDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _extractCoverColor();
  }

  String _currentCoverKey() {
    final custom = widget.playlist.coverImagePath;
    if (custom != null && custom.isNotEmpty) return 'file:$custom';
    final firstUrl =
        widget.tracks.isNotEmpty ? (widget.tracks.first.artworkUrl ?? '') : '';
    return 'net:$firstUrl';
  }

  Future<void> _extractCoverColor() async {
    final key = _currentCoverKey();
    if (key == _lastCoverKey) return;
    _lastCoverKey = key;

    ImageProvider? provider;
    final custom = widget.playlist.coverImagePath;
    if (custom != null && custom.isNotEmpty && File(custom).existsSync()) {
      provider = ResizeImage(FileImage(File(custom)), width: 64, height: 64);
    } else if (widget.tracks.isNotEmpty &&
        (widget.tracks.first.artworkUrl?.isNotEmpty ?? false)) {
      provider = ResizeImage(
        NetworkImage(widget.tracks.first.artworkUrl!),
        width: 64,
        height: 64,
      );
    }

    if (provider == null) {
      if (mounted) setState(() => _extractedBannerColor = null);
      return;
    }

    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: provider,
        brightness: Brightness.dark,
      );
      if (mounted && _currentCoverKey() == key) {
        setState(() => _extractedBannerColor = scheme.primary);
      }
    } catch (_) {
      if (mounted && _currentCoverKey() == key) {
        setState(() => _extractedBannerColor = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final playlist = widget.playlist;
    final tracks = widget.tracks;
    final onBack = widget.onBack;
    final themeState = ref.watch(zynkThemeProvider);
    final playingInfo = ref.watch(
      playerControllerProvider.select((s) => (s.currentTrack?.id, s.isPlaying)),
    );
    final bannerAccent = _extractedBannerColor ?? themeState.accent;
    final totalMs = tracks.fold<int>(0, (sum, t) => sum + t.durationMs);

    final playlistHeader = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('Voltar à Biblioteca'),
          ),
        ),
        const SizedBox(height: 10),
        AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              colors: [
                bannerAccent.withValues(alpha: 0.28),
                themeState.preset.surface,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(
              color: bannerAccent.withValues(alpha: 0.34),
            ),
          ),
          child: Wrap(
            spacing: 20,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Tooltip(
                message: 'Clique para alterar a capa da playlist',
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () =>
                      _showEditPlaylistDialog(context, ref, playlist, tracks),
                  child: Stack(
                    children: [
                      PlaylistCover(
                        playlist: playlist,
                        tracks: tracks,
                        width: 132,
                        height: 132,
                        borderRadius: 18,
                        iconSize: 52,
                      ),
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.68),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.photo_camera_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'PLAYLIST',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    playlist.name,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  if (playlist.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(playlist.description),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    '${tracks.length} faixas • ${formatMinutesReadable((totalMs / 60000).round())}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: tracks.isEmpty
                            ? null
                            : () => ref
                                .read(playerControllerProvider.notifier)
                                .playTrack(tracks.first, contextQueue: tracks),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Tocar'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: tracks.isEmpty
                            ? null
                            : () => ref
                                .read(playerControllerProvider.notifier)
                                .playShuffled(tracks),
                        icon: const Icon(Icons.shuffle_rounded, size: 18),
                        label: const Text('Aleatório'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final created = await ref
                              .read(collabPlaylistProvider.notifier)
                              .create(
                                name: playlist.name,
                                description: playlist.description,
                                coverImageUrl: playlist.coverImagePath,
                                initialTracks: tracks,
                              );
                          if (created != null) {
                            await ref
                                .read(libraryControllerProvider.notifier)
                                .deletePlaylist(playlist.id);
                            await Clipboard.setData(
                              ClipboardData(text: created.code),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Playlist convertida em colaborativa! Código ${created.code} copiado.',
                                  ),
                                ),
                              );
                            }
                            widget.onConvertedToCollab(created.code);
                          }
                        },
                        icon: const Icon(Icons.group_add_rounded, size: 18),
                        label: const Text('Tornar Colaborativa'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _showEditPlaylistDialog(context, ref, playlist, tracks),
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: const Text('Editar'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await ref
                              .read(libraryControllerProvider.notifier)
                              .deletePlaylist(playlist.id);
                          onBack();
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text('Excluir'),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (tracks.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 6),
            child: Text(
              'Arraste pelo ícone ≡ à direita para reordenar — a foto da 1ª música vira a capa da playlist.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );

    if (tracks.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 120),
        children: [
          playlistHeader,
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'Playlist vazia. Use o menu de qualquer música para adicionar aqui.',
              ),
            ),
          ),
        ],
      );
    }

    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 120),
      autoScrollerVelocityScalar: 50,
      buildDefaultDragHandles: false,
      header: playlistHeader,
      itemCount: tracks.length,
      onReorderItem: (oldIndex, newIndex) => ref
          .read(libraryControllerProvider.notifier)
          .reorderPlaylistTracks(playlist.id, oldIndex, newIndex),
      itemBuilder: (context, i) {
        final track = tracks[i];
        final isCurrent = playingInfo.$1 == track.id;
        final isPlayingNow = isCurrent && playingInfo.$2;
        final accent = themeState.accent;

        return Container(
          key: ValueKey('pl_${playlist.id}_${track.id}_$i'),
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: isCurrent
              ? BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.45),
                  ),
                )
              : null,
          child: TrackContextMenuRegion(
            track: track,
            contextQueue: tracks,
            playlistId: playlist.id,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 26,
                    child: isCurrent
                        ? Icon(
                            isPlayingNow
                                ? Icons.graphic_eq_rounded
                                : Icons.pause_rounded,
                            size: 20,
                            color: accent,
                          )
                        : Text(
                            '${i + 1}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  TrackArtwork(track: track, size: 46, showSourceDot: true),
                ],
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight:
                            isCurrent ? FontWeight.w800 : FontWeight.w600,
                        color: isCurrent ? accent : null,
                      ),
                    ),
                  ),
                  if (isCurrent) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        isPlayingNow ? 'Tocando' : 'Pausada',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Row(
                children: [
                  Flexible(
                    child: Text(
                      track.artist,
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
                  if (MediaQuery.sizeOf(context).width >= 520)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        formatDuration(track.duration),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Remover da playlist',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 20,
                    ),
                    onPressed: () async {
                      await ref
                          .read(libraryControllerProvider.notifier)
                          .removeTrackFromPlaylist(playlist.id, track.id);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '"${track.title}" removida da playlist.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.more_vert_rounded, size: 20),
                    onPressed: () => showTrackActionSheet(
                      context,
                      ref,
                      track,
                      contextQueue: tracks,
                      playlistId: playlist.id,
                    ),
                  ),
                  ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(Icons.drag_handle_rounded, size: 20),
                    ),
                  ),
                ],
              ),
              onTap: () => ref
                  .read(playerControllerProvider.notifier)
                  .playTrack(track, contextQueue: tracks),
            ),
          ),
        );
      },
    );
  }
}

Future<void> _showEditPlaylistDialog(
  BuildContext context,
  WidgetRef ref,
  PlaylistModel playlist,
  List<Track> tracks,
) async {
  final nameCtrl = TextEditingController(text: playlist.name);
  final descCtrl = TextEditingController(text: playlist.description);
  String? selectedCoverPath = playlist.coverImagePath;
  bool clearCover = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          final previewModel = playlist.copyWith(
            coverImagePath: selectedCoverPath,
            clearCoverImagePath: clearCover,
          );
          return AlertDialog(
            title: const Text('Editar Playlist'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      PlaylistCover(
                        playlist: previewModel,
                        tracks: tracks,
                        width: 84,
                        height: 84,
                        borderRadius: 14,
                        iconSize: 36,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () async {
                                final picked = await ref
                                    .read(libraryControllerProvider.notifier)
                                    .pickPlaylistCoverImage();
                                if (picked != null) {
                                  setDialogState(() {
                                    selectedCoverPath = picked;
                                    clearCover = false;
                                  });
                                }
                              },
                              icon: const Icon(Icons.image_rounded, size: 18),
                              label: const Text('Escolher Foto'),
                            ),
                            const SizedBox(height: 6),
                            if ((selectedCoverPath != null &&
                                    selectedCoverPath!.isNotEmpty) &&
                                !clearCover)
                              TextButton.icon(
                                onPressed: () => setDialogState(() {
                                  selectedCoverPath = null;
                                  clearCover = true;
                                }),
                                icon: const Icon(
                                  Icons.restore_rounded,
                                  size: 16,
                                ),
                                label: const Text('Usar foto da 1ª música'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nome da playlist',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Descrição',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () async {
                  final newName = nameCtrl.text.trim();
                  if (newName.isEmpty) return;
                  await ref
                      .read(libraryControllerProvider.notifier)
                      .updatePlaylist(
                        playlist.id,
                        name: newName,
                        description: descCtrl.text,
                        coverImagePath: selectedCoverPath,
                        clearCoverImagePath: clearCover,
                      );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Salvar'),
              ),
            ],
          );
        },
      );
    },
  );
}

class _CollabPlaylistsSection extends ConsumerWidget {
  const _CollabPlaylistsSection({
    required this.playlists,
    required this.isLoading,
    required this.onOpen,
  });

  final List<CollabPlaylist> playlists;
  final bool isLoading;
  final ValueChanged<String> onOpen;

  Future<void> _showCreateCollabDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nova Playlist Colaborativa'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nome da playlist',
            hintText: 'Ex: Viagem com a galera',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.isEmpty) return;
              final created = await ref
                  .read(collabPlaylistProvider.notifier)
                  .create(name: name);
              if (ctx.mounted) Navigator.pop(ctx);
              if (created != null && context.mounted) {
                await Clipboard.setData(ClipboardData(text: created.code));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Colaborativa criada! Código ${created.code} copiado.',
                      ),
                    ),
                  );
                }
                onOpen(created.code);
              }
            },
            child: const Text('Criar'),
          ),
        ],
      ),
    );
  }

  Future<void> _showJoinCollabDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Entrar em Playlist Colaborativa'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Código de convite',
            hintText: 'Ex: COLLAB-4821',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              final raw = ctrl.text.trim();
              if (raw.isEmpty) return;
              try {
                final joined = await ref
                    .read(collabPlaylistProvider.notifier)
                    .join(raw);
                if (ctx.mounted) Navigator.pop(ctx);
                if (joined != null) onOpen(joined.code);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        e.toString().replaceFirst('Exception: ', ''),
                      ),
                    ),
                  );
                }
              }
            },
            child: const Text('Entrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(zynkThemeProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _showCreateCollabDialog(context, ref),
              icon: const Icon(Icons.group_add_rounded, size: 18),
              label: const Text('Criar Colaborativa'),
            ),
            OutlinedButton.icon(
              onPressed: () => _showJoinCollabDialog(context, ref),
              icon: const Icon(Icons.vpn_key_rounded, size: 18),
              label: const Text('Entrar com código'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (isLoading && playlists.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          )
        else if (playlists.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Crie uma playlist colaborativa e envie o código COLLAB para seus amigos adicionarem músicas juntos!',
                textAlign: TextAlign.center,
                style: TextStyle(color: themeState.preset.textSecondary),
              ),
            ),
          )
        else
          for (final pl in playlists)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                onTap: () => onOpen(pl.code),
                leading: _CollabCoverBox(
                  coverSource: pl.coverImageUrl,
                  fallbackArtworkUrl: pl.tracks.isNotEmpty
                      ? pl.tracks.first.artworkUrl
                      : null,
                  accent: themeState.accent,
                  size: 48,
                  borderRadius: 12,
                ),
                title: Text(
                  pl.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${pl.code} • ${pl.tracks.length} músicas • ${pl.memberIds.length} participante(s)',
                ),
                trailing: IconButton(
                  tooltip: 'Copiar código',
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: pl.code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Código ${pl.code} copiado!')),
                    );
                  },
                ),
              ),
            ),
      ],
    );
  }
}

class _CollabCoverBox extends StatelessWidget {
  const _CollabCoverBox({
    required this.coverSource,
    required this.accent,
    this.fallbackArtworkUrl,
    this.size = 48,
    this.borderRadius = 12,
  });

  final String? coverSource;
  final String? fallbackArtworkUrl;
  final Color accent;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final src = (coverSource ?? '').trim();
    Widget? img;
    if (src.startsWith('data:image/')) {
      final comma = src.indexOf(',');
      if (comma != -1) {
        try {
          final bytes = base64Decode(src.substring(comma + 1));
          img = Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _placeholder(),
          );
        } catch (_) {}
      }
    } else if (src.startsWith('http://') || src.startsWith('https://')) {
      img = Image.network(
        src,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    } else if (src.isNotEmpty && File(src).existsSync()) {
      img = Image.file(
        File(src),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    } else if ((fallbackArtworkUrl ?? '').trim().startsWith('http')) {
      img = Image.network(
        fallbackArtworkUrl!.trim(),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: img ?? _placeholder(),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      color: accent.withValues(alpha: 0.16),
      alignment: Alignment.center,
      child: Icon(
        Icons.group_rounded,
        color: accent,
        size: size * 0.48,
      ),
    );
  }
}

Future<void> _showEditCollabDialog(
  BuildContext context,
  WidgetRef ref,
  CollabPlaylist playlist,
) async {
  final nameCtrl = TextEditingController(text: playlist.name);
  final descCtrl = TextEditingController(text: playlist.description);
  String? selectedCover = playlist.coverImageUrl;
  bool clearCover = false;
  bool saving = false;
  final accent = ref.read(zynkThemeProvider).accent;

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Text('Editar Playlist Colaborativa'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _CollabCoverBox(
                        coverSource: clearCover ? null : selectedCover,
                        fallbackArtworkUrl: playlist.tracks.isNotEmpty
                            ? playlist.tracks.first.artworkUrl
                            : null,
                        accent: accent,
                        size: 84,
                        borderRadius: 14,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final picked = await ref
                                          .read(
                                            libraryControllerProvider.notifier,
                                          )
                                          .pickPlaylistCoverImage();
                                      if (picked != null) {
                                        setDialogState(() {
                                          selectedCover = picked;
                                          clearCover = false;
                                        });
                                      }
                                    },
                              icon: const Icon(Icons.image_rounded, size: 18),
                              label: const Text('Escolher Foto'),
                            ),
                            if ((selectedCover ?? '').isNotEmpty &&
                                !clearCover) ...[
                              const SizedBox(height: 6),
                              TextButton.icon(
                                onPressed: saving
                                    ? null
                                    : () => setDialogState(() {
                                          selectedCover = null;
                                          clearCover = true;
                                        }),
                                icon: const Icon(
                                  Icons.restore_rounded,
                                  size: 16,
                                ),
                                label: const Text('Remover foto'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nome da playlist',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Descrição (opcional)',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final newName = nameCtrl.text.trim();
                        if (newName.isEmpty) return;
                        setDialogState(() => saving = true);
                        await ref
                            .read(collabPlaylistProvider.notifier)
                            .updateMeta(
                              playlist.code,
                              name: newName,
                              description: descCtrl.text.trim(),
                              coverImageUrl: clearCover ? null : selectedCover,
                              clearCover: clearCover,
                            );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                child: Text(saving ? 'Salvando...' : 'Salvar'),
              ),
            ],
          );
        },
      );
    },
  );
}

class _CollabPlaylistDetailView extends ConsumerWidget {
  const _CollabPlaylistDetailView({
    required this.playlist,
    required this.onBack,
  });

  final CollabPlaylist playlist;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(zynkThemeProvider);
    final tracks = playlist.tracks;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 120),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('Voltar às Colaborativas'),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              colors: [
                themeState.accent.withValues(alpha: 0.24),
                themeState.preset.surface,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: themeState.accent.withValues(alpha: 0.35)),
          ),
          child: Wrap(
            spacing: 20,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Tooltip(
                message: 'Clique para alterar a foto da playlist colaborativa',
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _showEditCollabDialog(context, ref, playlist),
                  child: Stack(
                    children: [
                      _CollabCoverBox(
                        coverSource: playlist.coverImageUrl,
                        fallbackArtworkUrl: tracks.isNotEmpty
                            ? tracks.first.artworkUrl
                            : null,
                        accent: themeState.accent,
                        size: 120,
                        borderRadius: 18,
                      ),
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.68),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.photo_camera_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PLAYLIST COLABORATIVA • ${playlist.code}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                      color: themeState.preset.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    playlist.name,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  if (playlist.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(playlist.description),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    'Criada por ${playlist.ownerName} • ${playlist.memberIds.length} participante(s) • ${tracks.length} faixas',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: tracks.isEmpty
                            ? null
                            : () => ref
                                .read(playerControllerProvider.notifier)
                                .playTrack(tracks.first, contextQueue: tracks),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Tocar'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: playlist.code));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Código ${playlist.code} copiado! Mande para seus amigos.',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 17),
                        label: Text('Copiar ${playlist.code}'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _showEditCollabDialog(context, ref, playlist),
                        icon: const Icon(Icons.edit_rounded, size: 17),
                        label: const Text('Editar'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            ref.read(collabPlaylistProvider.notifier).refresh(),
                        icon: const Icon(Icons.refresh_rounded, size: 17),
                        label: const Text('Atualizar'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await ref
                              .read(collabPlaylistProvider.notifier)
                              .leaveOrDelete(playlist.code);
                          onBack();
                        },
                        icon: const Icon(Icons.exit_to_app_rounded, size: 17),
                        label: const Text('Sair / Excluir'),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (tracks.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Ainda sem músicas. Use "Adicionar à playlist" em qualquer faixa para colocar aqui!',
                ),
              ),
            ),
          )
        else
          for (final track in tracks)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: TrackArtwork(track: track, size: 46, showSourceDot: true),
              title: Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: 'Remover da colaborativa',
                icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                onPressed: () => ref
                    .read(collabPlaylistProvider.notifier)
                    .removeTrack(playlist.code, track.id),
              ),
              onTap: () => ref
                  .read(playerControllerProvider.notifier)
                  .playTrack(track, contextQueue: tracks),
            ),
      ],
    );
  }
}
