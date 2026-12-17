import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/jam/controller/jam_controller.dart';
import '../../features/library/controller/collab_playlist_controller.dart';
import '../../features/library/controller/library_controller.dart';
import '../../features/player/controller/player_controller.dart';
import '../../services/sources/zynk_backend_service.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import 'playlist_cover.dart';
import 'source_badge.dart';
import 'track_artwork.dart';
import 'mp3_download_dialog.dart';

String buildShareTrackUrl(String baseUrl, Track track) {
  final cleanBase = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;
  return Uri.parse('$cleanBase/app').replace(
    queryParameters: {
      'playTitle': track.title,
      'playArtist': track.artist,
      if (track.artworkUrl != null && track.artworkUrl!.isNotEmpty)
        'playArt': track.artworkUrl!,
      if (track.sourceUri.isNotEmpty) 'playUri': track.sourceUri,
      'playId': track.id,
    },
  ).toString();
}

/// Wraps any Track card or list tile to provide a rich desktop right-click
/// context menu positioned directly at the cursor.
class TrackContextMenuRegion extends ConsumerWidget {
  const TrackContextMenuRegion({
    super.key,
    required this.track,
    required this.child,
    this.contextQueue,
    this.playlistId,
  });

  final Track track;
  final Widget child;
  final List<Track>? contextQueue;
  final String? playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapDown: (details) => showTrackContextMenu(
        context,
        ref,
        track,
        details.globalPosition,
        contextQueue: contextQueue,
        playlistId: playlistId,
      ),
      child: child,
    );
  }
}

/// Wraps any Playlist tile/card to provide desktop right-click actions.
class PlaylistContextMenuRegion extends ConsumerWidget {
  const PlaylistContextMenuRegion({
    super.key,
    required this.playlist,
    required this.tracks,
    required this.child,
    this.onEdit,
    this.onDelete,
  });

  final PlaylistModel playlist;
  final List<Track> tracks;
  final Widget child;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapDown: (details) async {
        final overlay =
            Overlay.of(context).context.findRenderObject() as RenderBox?;
        final pos = details.globalPosition;
        final rect = RelativeRect.fromLTRB(
          pos.dx,
          pos.dy,
          (overlay?.size.width ?? pos.dx) - pos.dx,
          (overlay?.size.height ?? pos.dy) - pos.dy,
        );

        final choice = await showMenu<String>(
          context: context,
          position: rect,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          items: [
            if (tracks.isNotEmpty)
              const PopupMenuItem(
                value: 'play',
                child: _CtxItem(Icons.play_arrow_rounded, 'Tocar playlist'),
              ),
            if (tracks.isNotEmpty)
              const PopupMenuItem(
                value: 'shuffle',
                child: _CtxItem(Icons.shuffle_rounded, 'Tocar no aleatório'),
              ),
            const PopupMenuItem(
              value: 'open',
              child: _CtxItem(Icons.open_in_new_rounded, 'Abrir playlist'),
            ),
            if (onEdit != null)
              const PopupMenuItem(
                value: 'edit',
                child: _CtxItem(Icons.edit_rounded, 'Editar nome e capa'),
              ),
            if (onDelete != null)
              const PopupMenuItem(
                value: 'delete',
                child: _CtxItem(
                  Icons.delete_outline_rounded,
                  'Excluir playlist',
                  destructive: true,
                ),
              ),
          ],
        );

        if (!context.mounted || choice == null) return;
        switch (choice) {
          case 'play':
            if (tracks.isNotEmpty) {
              ref
                  .read(playerControllerProvider.notifier)
                  .playTrack(tracks.first, contextQueue: tracks);
            }
          case 'shuffle':
            if (tracks.isNotEmpty) {
              final shuffled = [...tracks]..shuffle();
              ref
                  .read(playerControllerProvider.notifier)
                  .playTrack(shuffled.first, contextQueue: shuffled);
            }
          case 'open':
            context.go('/library?playlist=${playlist.id}');
          case 'edit':
            onEdit?.call();
          case 'delete':
            onDelete?.call();
        }
      },
      child: child,
    );
  }
}

Future<void> showTrackContextMenu(
  BuildContext context,
  WidgetRef ref,
  Track track,
  Offset globalPosition, {
  List<Track>? contextQueue,
  String? playlistId,
}) async {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  final rect = RelativeRect.fromLTRB(
    globalPosition.dx,
    globalPosition.dy,
    (overlay?.size.width ?? globalPosition.dx) - globalPosition.dx,
    (overlay?.size.height ?? globalPosition.dy) - globalPosition.dy,
  );

  final inJam = ref.read(jamControllerProvider).isInRoom;
  final saved = ref
      .read(libraryControllerProvider)
      .tracks
      .where((t) => t.id == track.id)
      .firstOrNull;
  final isLiked = saved?.isLiked ?? track.isLiked;

  final choice = await showMenu<String>(
    context: context,
    position: rect,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    items: [
      const PopupMenuItem(
        value: 'play',
        child: _CtxItem(Icons.play_arrow_rounded, 'Tocar agora'),
      ),
      const PopupMenuItem(
        value: 'play_next',
        child: _CtxItem(Icons.playlist_play_rounded, 'Tocar a seguir'),
      ),
      const PopupMenuItem(
        value: 'queue',
        child: _CtxItem(Icons.queue_music_rounded, 'Adicionar à fila'),
      ),
      if (inJam)
        const PopupMenuItem(
          value: 'jam',
          child: _CtxItem(
            Icons.spatial_audio_off_rounded,
            'Enviar para o Zynk Jam',
          ),
        ),
      const PopupMenuDivider(height: 8),
      PopupMenuItem(
        value: 'like',
        child: _CtxItem(
          isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          isLiked ? 'Remover das Curtidas' : 'Curtir música',
        ),
      ),
      const PopupMenuItem(
        value: 'playlist',
        child: _CtxItem(Icons.playlist_add_rounded, 'Adicionar à playlist'),
      ),
      const PopupMenuItem(
        value: 'artist',
        child: _CtxItem(Icons.person_search_rounded, 'Ir para o artista'),
      ),
      const PopupMenuItem(
        value: 'lyrics',
        child: _CtxItem(Icons.lyrics_rounded, 'Abrir letra sincronizada'),
      ),
      const PopupMenuItem(
        value: 'share_link',
        child: _CtxItem(Icons.share_rounded, 'Compartilhar link da música'),
      ),
      const PopupMenuItem(
        value: 'copy',
        child: _CtxItem(Icons.copy_rounded, 'Copiar nome da música'),
      ),
      const PopupMenuItem(
        value: 'download_mp3',
        child: _CtxItem(Icons.download_rounded, 'Baixar MP3'),
      ),
      if (playlistId != null) ...[
        const PopupMenuDivider(height: 8),
        const PopupMenuItem(
          value: 'remove_playlist',
          child: _CtxItem(
            Icons.remove_circle_outline_rounded,
            'Remover desta playlist',
            destructive: true,
          ),
        ),
      ],
    ],
  );

  if (!context.mounted || choice == null) return;
  switch (choice) {
    case 'download_mp3':
      await showMp3DownloadDialog(context, ref, track);
    case 'play':
      await ref
          .read(libraryControllerProvider.notifier)
          .saveTrackToLibrary(track);
      await ref
          .read(playerControllerProvider.notifier)
          .playTrack(track, contextQueue: contextQueue);
    case 'play_next':
      ref.read(playerControllerProvider.notifier).playNext(track);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"${track.title}" tocará a seguir.')),
        );
      }
    case 'queue':
      ref.read(playerControllerProvider.notifier).addToQueue(track);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"${track.title}" adicionada à fila.')),
        );
      }
    case 'jam':
      await ref.read(jamControllerProvider.notifier).addTrackToRoomQueue(track);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('"${track.title}" enviada para a sala Zynk Jam!'),
          ),
        );
      }
    case 'like':
      await ref
          .read(libraryControllerProvider.notifier)
          .saveTrackToLibrary(track);
      await ref.read(libraryControllerProvider.notifier).toggleLike(track.id);
      ref
          .read(playerControllerProvider.notifier)
          .syncTrackLikedStatus(track.id, !isLiked);
    case 'playlist':
      await showAddToPlaylistDialog(context, ref, track);
    case 'artist':
      context.push('/artist?name=${Uri.encodeQueryComponent(track.artist)}');
    case 'lyrics':
      await ref
          .read(libraryControllerProvider.notifier)
          .saveTrackToLibrary(track);
      final current = ref.read(playerControllerProvider).currentTrack;
      if (current?.id != track.id) {
        await ref
            .read(playerControllerProvider.notifier)
            .playTrack(track, contextQueue: contextQueue);
      }
      if (!ref.read(playerControllerProvider).showLyricsPanel) {
        ref.read(playerControllerProvider.notifier).toggleLyricsPanel();
      }
    case 'share_link':
      final baseUrl = ref.read(backendUrlProvider);
      final shareUrl = buildShareTrackUrl(baseUrl, track);
      await Clipboard.setData(ClipboardData(text: shareUrl));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Link da música copiado! Cole no WhatsApp ou Discord.'),
          ),
        );
      }
    case 'copy':
      await Clipboard.setData(
        ClipboardData(text: '${track.artist} - ${track.title}'),
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nome da música copiado!')),
        );
      }
    case 'remove_playlist':
      if (playlistId != null) {
        await ref
            .read(libraryControllerProvider.notifier)
            .removeTrackFromPlaylist(playlistId, track.id);
      }
  }
}

class _CtxItem extends StatelessWidget {
  const _CtxItem(this.icon, this.label, {this.destructive = false});

  final IconData icon;
  final String label;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? const Color(0xFFFF5C77) : null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

Future<void> showTrackActionSheet(
  BuildContext context,
  WidgetRef ref,
  Track track, {
  List<Track>? contextQueue,
  String? playlistId,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: TrackArtwork(track: track, size: 48),
                title: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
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
              ),
              const Divider(height: 12),
              ListTile(
                leading: const Icon(Icons.download_rounded),
                title: const Text('Baixar MP3'),
                onTap: () {
                  Navigator.pop(ctx);
                  showMp3DownloadDialog(context, ref, track);
                },
              ),
              ListTile(
                leading: const Icon(Icons.play_arrow_rounded),
                title: const Text('Tocar agora'),
                onTap: () {
                  Navigator.pop(ctx);
                  ref
                      .read(playerControllerProvider.notifier)
                      .playTrack(track, contextQueue: contextQueue);
                },
              ),
              ListTile(
                leading: const Icon(Icons.playlist_play_rounded),
                title: const Text('Tocar a seguir (Play Next)'),
                onTap: () {
                  Navigator.pop(ctx);
                  ref.read(playerControllerProvider.notifier).playNext(track);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('"${track.title}" tocará a seguir.'),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.queue_music_rounded),
                title: const Text('Adicionar à fila'),
                onTap: () {
                  Navigator.pop(ctx);
                  ref.read(playerControllerProvider.notifier).addToQueue(track);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('"${track.title}" adicionada à fila.'),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_search_rounded),
                title: const Text('Ir para o perfil do artista'),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push(
                    '/artist?name=${Uri.encodeQueryComponent(track.artist)}',
                  );
                },
              ),
              if (ref.read(jamControllerProvider).isInRoom)
                ListTile(
                  leading: Icon(
                    Icons.spatial_audio_off_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Enviar para a fila do Zynk Jam'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ref
                        .read(jamControllerProvider.notifier)
                        .addTrackToRoomQueue(track);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '"${track.title}" enviada para a sala Zynk Jam!',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ListTile(
                leading: const Icon(Icons.share_rounded),
                title: const Text('Compartilhar link da música'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final baseUrl = ref.read(backendUrlProvider);
                  final shareUrl = buildShareTrackUrl(baseUrl, track);
                  await Clipboard.setData(ClipboardData(text: shareUrl));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Link da música copiado! Cole no WhatsApp ou Discord.',
                        ),
                      ),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add_rounded),
                title: const Text('Adicionar à playlist'),
                onTap: () {
                  Navigator.pop(ctx);
                  showAddToPlaylistDialog(context, ref, track);
                },
              ),
              if (playlistId != null)
                ListTile(
                  leading: const Icon(
                    Icons.remove_circle_outline_rounded,
                    color: Color(0xFFFF5C77),
                  ),
                  title: const Text(
                    'Remover desta playlist',
                    style: TextStyle(
                      color: Color(0xFFFF5C77),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ref
                        .read(libraryControllerProvider.notifier)
                        .removeTrackFromPlaylist(playlistId, track.id);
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
              ListTile(
                leading: Icon(
                  track.isLiked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: track.isLiked ? const Color(0xFFFF3B5C) : null,
                ),
                title: Text(
                  track.isLiked ? 'Remover das Curtidas' : 'Curtir música',
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ref
                      .read(libraryControllerProvider.notifier)
                      .saveTrackToLibrary(track);
                  await ref
                      .read(libraryControllerProvider.notifier)
                      .toggleLike(track.id);
                  ref
                      .read(playerControllerProvider.notifier)
                      .syncTrackLikedStatus(track.id, !track.isLiked);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> showAddToPlaylistDialog(
  BuildContext context,
  WidgetRef ref,
  Track track,
) async {
  final libraryState = ref.read(libraryControllerProvider);
  final playlists = libraryState.playlists;
  final collabPlaylists = ref.read(collabPlaylistProvider).playlists;

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: const Text('Adicionar à playlist'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (playlists.isEmpty && collabPlaylists.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Você ainda não tem playlists.'),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final pl in playlists)
                        ListTile(
                          leading: PlaylistCover(
                            playlist: pl,
                            tracks: libraryState.tracksForPlaylist(pl),
                            width: 38,
                            height: 38,
                            borderRadius: 8,
                            iconSize: 20,
                          ),
                          title: Text(pl.name),
                          subtitle: Text('${pl.trackIds.length} faixas'),
                          trailing: pl.trackIds.contains(track.id)
                              ? const Icon(Icons.check_circle_rounded, size: 20)
                              : const Icon(Icons.add_rounded),
                          onTap: () async {
                            final added = await ref
                                .read(libraryControllerProvider.notifier)
                                .addTrackToPlaylist(pl.id, track);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    added
                                        ? 'Adicionada em "${pl.name}".'
                                        : 'Já está em "${pl.name}".',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      if (collabPlaylists.isNotEmpty) ...[
                        const Divider(height: 16),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                          child: Text(
                            'PLAYLISTS COLABORATIVAS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                        for (final cpl in collabPlaylists)
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.16),
                              child: Icon(
                                Icons.group_rounded,
                                size: 20,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            title: Text(cpl.name),
                            subtitle: Text(
                              '${cpl.code} • ${cpl.tracks.length} faixas',
                            ),
                            trailing: const Icon(Icons.add_rounded),
                            onTap: () async {
                              final ok = await ref
                                  .read(collabPlaylistProvider.notifier)
                                  .addTrack(cpl.code, track);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? 'Adicionada na colaborativa "${cpl.name}".'
                                          : 'Não foi possível adicionar.',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              await showCreatePlaylistDialog(context, ref, initialTrack: track);
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Nova Playlist'),
          ),
        ],
      );
    },
  );
}

Future<void> showCreatePlaylistDialog(
  BuildContext context,
  WidgetRef ref, {
  Track? initialTrack,
}) async {
  final nameCtrl = TextEditingController();
  final descCtrl = TextEditingController();

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: const Text('Nova Playlist'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nome da playlist',
                  hintText: 'Ex: Treino Pesado, Chill de Domingo...',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Descrição (opcional)',
                  hintText: 'Clima ou objetivo dessa playlist',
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
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              if (initialTrack != null) {
                await ref
                    .read(libraryControllerProvider.notifier)
                    .saveTrackToLibrary(initialTrack);
              }
              await ref
                  .read(libraryControllerProvider.notifier)
                  .createPlaylist(
                    name: name,
                    description: descCtrl.text,
                    initialTrackIds: initialTrack != null
                        ? [initialTrack.id]
                        : const [],
                  );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Criar'),
          ),
        ],
      );
    },
  );
}
