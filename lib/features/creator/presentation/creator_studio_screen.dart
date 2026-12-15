import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/theme/zynk_theme.dart';
import '../../../core/models/music_source.dart';
import '../../../core/models/track.dart';
import '../../../core/widgets/track_artwork.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../auth/controller/auth_controller.dart';
import '../../player/controller/player_controller.dart';

class CreatorStudioScreen extends ConsumerStatefulWidget {
  const CreatorStudioScreen({super.key});

  @override
  ConsumerState<CreatorStudioScreen> createState() =>
      _CreatorStudioScreenState();
}

class _CreatorStudioScreenState extends ConsumerState<CreatorStudioScreen> {
  final _titleCtrl = TextEditingController();
  final _linkCtrl = TextEditingController();
  final _lyricsCtrl = TextEditingController();
  String _genre = 'Trap';
  String? _selectedAudioPath;
  String? _selectedAudioName;
  String? _selectedCoverPath;
  String? _selectedCoverName;
  bool _isUploading = false;
  bool _isLoadingMine = true;
  List<Track> _myTracks = const [];

  static const _genres = [
    'Trap',
    'Funk',
    'Arrocha',
    'Sertanejo',
    'Pop',
    'Rock',
    'Eletrônica',
    'MPB',
    'Independente',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMyTracks());
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _linkCtrl.dispose();
    _lyricsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMyTracks() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) {
      if (mounted) setState(() => _isLoadingMine = false);
      return;
    }
    setState(() => _isLoadingMine = true);
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final uri = Uri.parse('$baseUrl/api/creators/tracks').replace(
        queryParameters: {'creatorId': user.id},
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final raw = (data['tracks'] as List<dynamic>?) ?? const [];
        final parsed = raw
            .whereType<Map<String, dynamic>>()
            .map(
              (m) => Track(
                id: (m['id'] ?? '').toString(),
                title: (m['title'] as String?) ?? 'Sem título',
                artist: (m['artist'] as String?) ?? user.displayName,
                album: (m['album'] as String?) ?? 'Criador Zynk',
                durationMs: (m['durationMs'] as num?)?.toInt() ?? 180000,
                source: MusicSource.fromString(
                  (m['source'] as String?) ?? 'catalog',
                ),
                sourceUri: (m['sourceUri'] as String?) ?? '',
                artworkUrl: m['artworkUrl'] as String?,
                accentColorValue:
                    (m['accentColorValue'] as num?)?.toInt() ?? 0xFF22D3EE,
                addedAt: DateTime.now(),
              ),
            )
            .toList();
        if (mounted) setState(() => _myTracks = parsed);
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _isLoadingMine = false);
    }
  }

  Future<void> _pickAudioFile() async {
    final files = await FilePicker.pickFiles(
      type: Platform.isAndroid ? FileType.audio : FileType.custom,
      allowedExtensions:
          Platform.isAndroid ? null : const ['mp3', 'm4a', 'wav'],
      dialogTitle: 'Escolher arquivo de áudio da sua música',
    );
    if (files.isEmpty) return;
    final path = files.first.path;
    if (path == null || path.isEmpty) return;
    setState(() {
      _selectedAudioPath = path;
      _selectedAudioName = p.basename(path);
      if (_titleCtrl.text.trim().isEmpty) {
        _titleCtrl.text = p.basenameWithoutExtension(path);
      }
    });
  }

  Future<void> _pickCoverImage() async {
    final files = await FilePicker.pickFiles(
      type: FileType.image,
      dialogTitle: 'Escolher foto da capa da música',
    );
    if (files.isEmpty) return;
    final path = files.first.path;
    if (path == null || path.isEmpty) return;
    setState(() {
      _selectedCoverPath = path;
      _selectedCoverName = p.basename(path);
    });
  }

  Future<void> _publishTrack() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final title = _titleCtrl.text.trim();
    final link = _linkCtrl.text.trim();

    if (title.isEmpty) {
      _snack('Digite o nome da sua música.');
      return;
    }
    if (_selectedAudioPath == null && link.isEmpty) {
      _snack('Escolha um arquivo MP3/M4A/WAV ou cole o link do YouTube.');
      return;
    }

    setState(() => _isUploading = true);
    try {
      String? audioBase64;
      String? audioExt;
      if (_selectedAudioPath != null) {
        final file = File(_selectedAudioPath!);
        final bytes = await file.readAsBytes();
        if (bytes.length > 14 * 1024 * 1024) {
          _snack('Arquivo maior que 14 MB. Comprima em MP3 e tente novamente.');
          setState(() => _isUploading = false);
          return;
        }
        audioBase64 = base64Encode(bytes);
        audioExt = p.extension(_selectedAudioPath!).replaceFirst('.', '');
      }

      String? artworkBase64;
      String? artworkExt;
      if (_selectedCoverPath != null) {
        final coverFile = File(_selectedCoverPath!);
        final coverBytes = await coverFile.readAsBytes();
        if (coverBytes.length > 4 * 1024 * 1024) {
          _snack('Foto da capa maior que 4 MB. Escolha uma imagem menor.');
          setState(() => _isUploading = false);
          return;
        }
        artworkBase64 = base64Encode(coverBytes);
        artworkExt = p.extension(_selectedCoverPath!).replaceFirst('.', '');
      }

      final baseUrl = ref.read(backendUrlProvider);
      final resp = await http
          .post(
            Uri.parse('$baseUrl/api/creators/tracks'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'creatorId': user.id,
              'creatorName': user.displayName,
              'creatorPhotoUrl': user.photoUrl,
              'title': title,
              'genre': _genre,
              'audioBase64': audioBase64,
              'audioExt': audioExt,
              'audioUrl': link,
              'artworkUrl': user.photoUrl,
              'artworkBase64': artworkBase64,
              'artworkExt': artworkExt,
              'lyrics': _lyricsCtrl.text.trim(),
            }),
          )
          .timeout(const Duration(seconds: 45));

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        _titleCtrl.clear();
        _linkCtrl.clear();
        _lyricsCtrl.clear();
        setState(() {
          _selectedAudioPath = null;
          _selectedAudioName = null;
          _selectedCoverPath = null;
          _selectedCoverName = null;
        });
        _snack('Música publicada! Já aparece no seu Perfil e em Buscar.');
        await _loadMyTracks();
      } else {
        _snack((data['error'] as String?) ?? 'Erro ao publicar música.');
      }
    } catch (e) {
      _snack('Falha ao publicar: ${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _deleteTrack(Track track) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final uri = Uri.parse(
        '$baseUrl/api/creators/tracks/${Uri.encodeComponent(track.id)}',
      ).replace(queryParameters: {'creatorId': user.id});
      await http.delete(uri).timeout(const Duration(seconds: 12));
      setState(() {
        _myTracks = _myTracks.where((t) => t.id != track.id).toList();
      });
      _snack('Música removida.');
    } catch (_) {}
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(zynkThemeProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 130),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              colors: [
                themeState.accent.withValues(alpha: 0.28),
                themeState.secondaryAccent.withValues(alpha: 0.14),
                themeState.preset.surface,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(
              color: themeState.accent.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.mic_external_on_rounded, color: themeState.accent),
                  const SizedBox(width: 8),
                  Text(
                    'ESTÚDIO CRIADOR ZYNK',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.6,
                      color: themeState.accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Poste suas músicas autorais no Zynk Music',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Suas faixas aparecem direto no seu Perfil e podem ser encontradas por qualquer pessoa na aba Buscar.',
                style: TextStyle(color: themeState.preset.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // Publish Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nova Música',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nome da música',
                    hintText: 'Ex: Madrugada em Salvador',
                    prefixIcon: Icon(Icons.music_note_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Estilo / Gênero',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: themeState.preset.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in _genres)
                      ChoiceChip(
                        label: Text(g),
                        selected: _genre == g,
                        onSelected: (_) => setState(() => _genre = g),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _isUploading ? null : _pickAudioFile,
                      icon: const Icon(Icons.audio_file_rounded, size: 18),
                      label: Text(
                        _selectedAudioName ?? 'Enviar arquivo (MP3 / M4A / WAV)',
                      ),
                    ),
                    if (_selectedAudioPath != null)
                      IconButton(
                        tooltip: 'Remover arquivo',
                        onPressed: () => setState(() {
                          _selectedAudioPath = null;
                          _selectedAudioName = null;
                        }),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _linkCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ou cole o link do YouTube da sua música (opcional)',
                    hintText: 'https://youtu.be/...',
                    prefixIcon: Icon(Icons.link_rounded),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Capa da música (opcional)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: themeState.preset.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (_selectedCoverPath != null &&
                        File(_selectedCoverPath!).existsSync())
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          File(_selectedCoverPath!),
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                        ),
                      ),
                    FilledButton.tonalIcon(
                      onPressed: _isUploading ? null : _pickCoverImage,
                      icon: const Icon(Icons.image_rounded, size: 18),
                      label: Text(
                        _selectedCoverName ?? 'Escolher foto da capa',
                      ),
                    ),
                    if (_selectedCoverPath != null)
                      IconButton(
                        tooltip: 'Remover capa',
                        onPressed: () => setState(() {
                          _selectedCoverPath = null;
                          _selectedCoverName = null;
                        }),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _lyricsCtrl,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'Letra da música (opcional)',
                    hintText:
                        'Cole a letra aqui (texto normal ou sincronizada com [00:15] Linha...)',
                    alignLabelWithHint: true,
                    prefixIcon: Padding(
                      padding: EdgeInsets.only(bottom: 56),
                      child: Icon(Icons.lyrics_rounded),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _isUploading ? null : _publishTrack,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                    icon: _isUploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.publish_rounded),
                    label: Text(
                      _isUploading
                          ? 'Publicando...'
                          : 'Publicar no Zynk Music',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Published Tracks
        Text(
          'Suas músicas publicadas (${_myTracks.length})',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        if (_isLoadingMine)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_myTracks.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Você ainda não postou nenhuma música. Publique a primeira acima!',
                style: TextStyle(color: themeState.preset.textSecondary),
              ),
            ),
          )
        else
          for (final track in _myTracks)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: TrackArtwork(track: track, size: 46, borderRadius: 10),
                title: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  track.album,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Tocar',
                      onPressed: () => ref
                          .read(playerControllerProvider.notifier)
                          .playTrack(track, contextQueue: _myTracks),
                      icon: Icon(
                        Icons.play_circle_fill_rounded,
                        color: themeState.accent,
                        size: 30,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Excluir',
                      onPressed: () => _deleteTrack(track),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: Color(0xFFFF5C77),
                      ),
                    ),
                  ],
                ),
                onTap: () => ref
                    .read(playerControllerProvider.notifier)
                    .playTrack(track, contextQueue: _myTracks),
              ),
            ),
      ],
    );
  }
}
