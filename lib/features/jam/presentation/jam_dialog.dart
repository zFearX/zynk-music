import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/widgets/track_artwork.dart';
import '../../auth/controller/auth_controller.dart';
import '../controller/jam_controller.dart';

Future<void> showZynkJamDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _ZynkJamDialog(),
  );
}

class _ZynkJamDialog extends ConsumerStatefulWidget {
  const _ZynkJamDialog();

  @override
  ConsumerState<_ZynkJamDialog> createState() => _ZynkJamDialogState();
}

class _ZynkJamDialogState extends ConsumerState<_ZynkJamDialog> {
  final _codeCtrl = TextEditingController();

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jam = ref.watch(jamControllerProvider);
    final auth = ref.watch(authControllerProvider);
    final themeState = ref.watch(zynkThemeProvider);
    final myName = auth.user?.displayName ?? 'Você';

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.spatial_audio_off_rounded, color: themeState.accent),
          const SizedBox(width: 10),
          const Text('Zynk Jam • Ouvir Juntos'),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: jam.isInRoom
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: themeState.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: themeState.accent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                jam.isHost
                                    ? 'VOCÊ É O ANFITRIÃO'
                                    : 'CONECTADO NA SALA DE ${jam.hostName.toUpperCase()}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2,
                                  color: themeState.accent,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                jam.roomCode!,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w900),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: jam.roomCode!),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Código ${jam.roomCode} copiado! Mande para seus amigos.',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Copiar'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Ouvintes na sala (${jam.members.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: jam.members.map((member) {
                      final isHost = member == jam.hostName;
                      return Chip(
                        avatar: CircleAvatar(
                          backgroundColor:
                              themeState.accent.withValues(alpha: 0.25),
                          child: Text(
                            member.isNotEmpty ? member[0].toUpperCase() : '?',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: themeState.accent,
                            ),
                          ),
                        ),
                        label: Text(isHost ? '$member (Host)' : member),
                      );
                    }).toList(),
                  ),
                  if (jam.sharedQueue.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Sugestões enviadas para a fila (${jam.sharedQueue.length})',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 160),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: jam.sharedQueue.length,
                        itemBuilder: (_, i) {
                          final t = jam.sharedQueue[i];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: TrackArtwork(track: t, size: 36),
                            title: Text(
                              t.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(t.artist, maxLines: 1),
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    jam.isHost
                        ? 'Todas as músicas que você tocar sincronizam automaticamente com quem entrar na sala.'
                        : 'Sua reprodução acompanha o anfitrião automaticamente. Use o menu de qualquer música para enviar à fila da sala!',
                    style: TextStyle(
                      fontSize: 12,
                      color: themeState.preset.textSecondary,
                    ),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Crie uma sala para ouvir músicas sincronizado com sua namorada e amigos, ou digite um código para entrar.',
                    style: TextStyle(
                      fontSize: 13,
                      color: themeState.preset.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: jam.isLoading
                        ? null
                        : () => ref
                            .read(jamControllerProvider.notifier)
                            .createRoom(myName),
                    style: FilledButton.styleFrom(
                      backgroundColor: themeState.accent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    label: const Text(
                      'Criar nova sala Zynk Jam',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(child: Divider(color: themeState.preset.border)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          'ou entrar em uma sala',
                          style: TextStyle(
                            fontSize: 12,
                            color: themeState.preset.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(child: Divider(color: themeState.preset.border)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Código da sala',
                            hintText: 'ZYNK-1234',
                            prefixIcon: Icon(Icons.tag_rounded),
                          ),
                          onSubmitted: (_) => ref
                              .read(jamControllerProvider.notifier)
                              .joinRoom(
                                code: _codeCtrl.text,
                                userName: myName,
                              ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.tonal(
                        onPressed: jam.isLoading
                            ? null
                            : () => ref
                                .read(jamControllerProvider.notifier)
                                .joinRoom(
                                  code: _codeCtrl.text,
                                  userName: myName,
                                ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 16,
                          ),
                        ),
                        child: const Text('Entrar'),
                      ),
                    ],
                  ),
                  if (jam.error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      jam.error!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFFFCA5A5),
                      ),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        if (jam.isInRoom)
          TextButton.icon(
            onPressed: () => ref.read(jamControllerProvider.notifier).leaveRoom(),
            icon: const Icon(Icons.exit_to_app_rounded, size: 18),
            label: const Text('Sair da sala'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}
