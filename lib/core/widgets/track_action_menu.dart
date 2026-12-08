import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/jam/controller/jam_controller.dart';
import '../../features/library/controller/library_controller.dart';
import '../../features/player/controller/player_controller.dart';
import '../models/track.dart';
import 'playlist_cover.dart';
import 'source_badge.dart';
import 'track_artwork.dart';

Future<void> showTrackActionSheet(
  BuildContext context,
  WidgetRef ref,
  Track track, {
  List<Track>? contextQueue,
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
                leading: const Icon(Icons.play_arrow_rounded),
                title: const Text('Tocar agora'),
                onTap: () {
                  Navigator.pop(ctx);
                  ref.read(playerControllerProvider.notifier).playTrack(
                        track,
                        contextQueue: contextQueue,
                      );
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
                leading: const Icon(Icons.playlist_add_rounded),
                title: const Text('Adicionar à playlist'),
                onTap: () {
                  Navigator.pop(ctx);
                  showAddToPlaylistDialog(context, ref, track);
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
              if (playlists.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Você ainda não tem playlists.'),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: playlists.length,
                    itemBuilder: (_, index) {
                      final pl = playlists[index];
                      final alreadyIn = pl.trackIds.contains(track.id);
                      return ListTile(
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
                        trailing: alreadyIn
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
                      );
                    },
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
              await showCreatePlaylistDialog(
                context,
                ref,
                initialTrack: track,
              );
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
              await ref.read(libraryControllerProvider.notifier).createPlaylist(
                    name: name,
                    description: descCtrl.text,
                    initialTrackIds:
                        initialTrack != null ? [initialTrack.id] : const [],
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
