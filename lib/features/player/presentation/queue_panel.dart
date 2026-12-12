import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/widgets/source_badge.dart';
import '../../../core/widgets/track_action_menu.dart';
import '../../../core/widgets/track_artwork.dart';
import '../controller/player_controller.dart';

class QueuePanel extends ConsumerWidget {
  const QueuePanel({
    super.key,
    this.isEmbeddedInModal = false,
  });

  final bool isEmbeddedInModal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerControllerProvider);
    final notifier = ref.read(playerControllerProvider.notifier);
    final themeState = ref.watch(zynkThemeProvider);

    return Container(
      width: isEmbeddedInModal ? double.infinity : 330,
      decoration: isEmbeddedInModal
          ? null
          : BoxDecoration(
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
                const Icon(Icons.queue_music_rounded, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Fila de Reprodução',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                if (player.combinedQueue.isNotEmpty)
                  TextButton(
                    onPressed: notifier.clearQueue,
                    child: const Text('Limpar'),
                  ),
                if (!isEmbeddedInModal)
                  IconButton(
                    tooltip: 'Fechar fila',
                    onPressed: notifier.toggleQueuePanel,
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                Icon(
                  Icons.all_inclusive_rounded,
                  size: 17,
                  color: player.autoplayEnabled
                      ? themeState.accent
                      : themeState.preset.textSecondary,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Auto-Play contínuo',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
                Switch(
                  value: player.autoplayEnabled,
                  onChanged: (_) => notifier.toggleAutoplay(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                if (player.currentTrack != null) ...[
                  _SectionLabel(
                    label: 'Tocando agora',
                    accent: themeState.accent,
                  ),
                  const SizedBox(height: 6),
                  TrackContextMenuRegion(
                    track: player.currentTrack!,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: themeState.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: themeState.accent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          TrackArtwork(track: player.currentTrack!, size: 44),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  player.currentTrack!.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  player.currentTrack!.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          SourceBadge(
                            source: player.currentTrack!.source,
                            compact: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                if (player.playNextQueue.isNotEmpty) ...[
                  _SectionLabel(
                    label: 'Tocar a seguir (Play Next)',
                    accent: const Color(0xFFFF8A00),
                  ),
                  const SizedBox(height: 6),
                  ...List.generate(player.playNextQueue.length, (i) {
                    final track = player.playNextQueue[i];
                    return TrackContextMenuRegion(
                      track: track,
                      child: ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                        leading: TrackArtwork(track: track, size: 38),
                        title: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          tooltip: 'Remover',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => notifier.removeFromPlayNext(i),
                        ),
                        onTap: () {
                          notifier.removeFromPlayNext(i);
                          notifier.playTrack(track);
                        },
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                ],
                _SectionLabel(
                  label: 'Próximas na fila (${player.upNextQueue.length})',
                  accent: themeState.preset.textSecondary,
                ),
                const SizedBox(height: 6),
                if (player.upNextQueue.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 20,
                      horizontal: 8,
                    ),
                    child: Text(
                      'Nenhuma faixa na fila. Use o menu de qualquer música para "Tocar a seguir" ou "Adicionar à fila".',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: themeState.preset.textSecondary,
                          ),
                    ),
                  )
                else
                  ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    itemCount: player.upNextQueue.length,
                    onReorderItem: notifier.reorderUpNext,
                    itemBuilder: (context, index) {
                      final track = player.upNextQueue[index];
                      return TrackContextMenuRegion(
                        key: ValueKey('queue_${track.id}_$index'),
                        track: track,
                        contextQueue: player.upNextQueue,
                        child: ListTile(
                          dense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 6),
                        leading: TrackArtwork(track: track, size: 38),
                        title: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 17),
                              onPressed: () => notifier.removeFromUpNext(index),
                            ),
                            ReorderableDragStartListener(
                              index: index,
                              child: const Icon(
                                Icons.drag_handle_rounded,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                        onTap: () {
                          notifier.removeFromUpNext(index);
                          notifier.playTrack(track);
                        },
                      ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
        color: accent,
      ),
    );
  }
}
