import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/models/playlist.dart';
import '../controller/library_controller.dart';

Future<PlaylistModel?> showImportPlaylistDialog(
  BuildContext context,
  WidgetRef ref,
) {
  return showDialog<PlaylistModel>(
    context: context,
    builder: (_) => const _ImportPlaylistDialog(),
  );
}

class _ImportPlaylistDialog extends ConsumerStatefulWidget {
  const _ImportPlaylistDialog();

  @override
  ConsumerState<_ImportPlaylistDialog> createState() =>
      _ImportPlaylistDialogState();
}

class _ImportPlaylistDialogState extends ConsumerState<_ImportPlaylistDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _urlCtrl = TextEditingController();
  final _listNameCtrl = TextEditingController();
  final _listBodyCtrl = TextEditingController();

  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _urlCtrl.dispose();
    _listNameCtrl.dispose();
    _listBodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitUrl() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) {
      setState(() => _error = 'Cole o link da playlist do YouTube ou Spotify.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final playlist = await ref
          .read(libraryControllerProvider.notifier)
          .importPlaylistFromUrl(url);
      if (mounted) Navigator.pop(context, playlist);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _submitTextList() async {
    final name = _listNameCtrl.text.trim();
    final body = _listBodyCtrl.text.trim();
    if (body.isEmpty) {
      setState(() => _error = 'Cole pelo menos uma música (uma por linha).');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final playlist = await ref
          .read(libraryControllerProvider.notifier)
          .importPlaylistFromText(
            name: name.isEmpty ? 'Minha Playlist Importada' : name,
            text: body,
          );
      if (mounted) Navigator.pop(context, playlist);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(zynkThemeProvider);

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.cloud_download_rounded, color: themeState.accent),
          const SizedBox(width: 10),
          const Text('Importar Playlist'),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TabBar(
              controller: _tabCtrl,
              onTap: (_) => setState(() => _error = null),
              tabs: const [
                Tab(text: 'Link YouTube / Spotify'),
                Tab(text: 'Colar Lista de Músicas'),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 220,
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  // Tab 1: Direct URL (YouTube / YouTube Music / Spotify)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cole o link de qualquer playlist pública (ou não listada) do YouTube, YouTube Music ou Spotify:',
                        style: TextStyle(
                          fontSize: 13,
                          color: themeState.preset.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _urlCtrl,
                        enabled: !_isLoading,
                        decoration: const InputDecoration(
                          labelText: 'URL da playlist',
                          hintText:
                              'https://www.youtube.com/playlist?list=... ou https://open.spotify.com/playlist/...',
                          prefixIcon: Icon(Icons.link_rounded),
                        ),
                        onSubmitted: (_) => _submitUrl(),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '• YouTube / YT Music: importa até 100 faixas reais automaticamente.\n'
                        '• Spotify: usa sua conexão oficial (caso o Spotify peça Premium, use a aba "Colar Lista de Músicas").',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: themeState.preset.textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),

                  // Tab 2: Paste text list (1 song per line)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _listNameCtrl,
                        enabled: !_isLoading,
                        decoration: const InputDecoration(
                          labelText: 'Nome da playlist',
                          hintText: 'Ex: Sertanejo 2026, Treino...',
                          prefixIcon: Icon(Icons.queue_music_rounded),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: TextField(
                          controller: _listBodyCtrl,
                          enabled: !_isLoading,
                          expands: true,
                          maxLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          decoration: const InputDecoration(
                            labelText: 'Músicas (1 por linha)',
                            hintText:
                                'Marília Mendonça - Leão\nMatuê - Máquina do Tempo\nThe Weeknd - Blinding Lights',
                            alignLabelWithHint: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFFFCA5A5),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _isLoading
              ? null
              : () {
                  if (_tabCtrl.index == 0) {
                    _submitUrl();
                  } else {
                    _submitTextList();
                  }
                },
          icon: _isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_rounded, size: 18),
          label: Text(_isLoading ? 'Importando...' : 'Importar'),
        ),
      ],
    );
  }
}
