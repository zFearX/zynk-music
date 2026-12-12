import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/models/track.dart';
import '../../../core/widgets/track_artwork.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../artist/controller/artist_social_controller.dart';
import '../../library/controller/library_controller.dart';
import '../../player/controller/player_controller.dart';

/// Top-bar instant search input with a live autocomplete dropdown that appears
/// as the user types (showing matching artists with circular HD photos and
/// tracks BEFORE pressing Enter).
class TopSearchBar extends ConsumerStatefulWidget {
  const TopSearchBar({super.key});

  @override
  ConsumerState<TopSearchBar> createState() => _TopSearchBarState();
}

class _TopSearchBarState extends ConsumerState<TopSearchBar> {
  final _ctrl = TextEditingController();
  final _focusNode = FocusNode();
  final _layerLink = LayerLink();

  OverlayEntry? _overlayEntry;
  Timer? _debounce;
  bool _isLoading = false;
  List<ArtistProfile> _artists = const [];
  List<Track> _tracks = const [];
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _removeOverlay();
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus) {
      // Short delay so tap events inside the dropdown fire before removal
      Future.delayed(const Duration(milliseconds: 160), () {
        if (mounted && !_focusNode.hasFocus) {
          _removeOverlay();
        }
      });
    } else if (_ctrl.text.trim().length >= 2) {
      _showOrUpdateOverlay();
    }
  }

  void _onTextChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.length < 2) {
      _artists = const [];
      _tracks = const [];
      _isLoading = false;
      _removeOverlay();
      setState(() {});
      return;
    }

    _isLoading = true;
    _showOrUpdateOverlay();

    _debounce = Timer(const Duration(milliseconds: 200), () async {
      final seq = ++_requestSeq;
      final baseUrl = ref.read(backendUrlProvider);
      final res = await ref
          .read(zynkBackendServiceProvider)
          .suggest(baseUrl: baseUrl, query: q);
      if (!mounted || seq != _requestSeq) return;
      _artists = res.artists;
      _tracks = res.tracks;
      _isLoading = false;
      if (_focusNode.hasFocus && _ctrl.text.trim().length >= 2) {
        _showOrUpdateOverlay();
      }
    });
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _showOrUpdateOverlay() {
    if (_overlayEntry == null) {
      _overlayEntry = OverlayEntry(builder: _buildDropdown);
      Overlay.of(context).insert(_overlayEntry!);
    } else {
      _overlayEntry!.markNeedsBuild();
    }
  }

  void _submitSearch(String query) {
    final clean = query.trim();
    _removeOverlay();
    _focusNode.unfocus();
    if (clean.isEmpty) return;
    context.go('/search?q=${Uri.encodeComponent(clean)}');
  }

  Future<void> _selectArtist(ArtistProfile artist) async {
    _ctrl.text = artist.name;
    _removeOverlay();
    _focusNode.unfocus();
    ref.read(recentArtistSearchesProvider.notifier).recordArtist(artist);
    context.push('/artist/${artist.id}');
  }

  Future<void> _playTrack(Track track) async {
    _removeOverlay();
    _focusNode.unfocus();
    await ref.read(libraryControllerProvider.notifier).saveTrackToLibrary(track);
    await ref
        .read(playerControllerProvider.notifier)
        .playTrack(track, contextQueue: _tracks);
  }

  Widget _buildDropdown(BuildContext context) {
    final themeState = ref.read(zynkThemeProvider);

    return Positioned(
      width: 410,
      child: CompositedTransformFollower(
        link: _layerLink,
        showWhenUnlinked: false,
        offset: const Offset(0, 46),
        child: Material(
          color: themeState.preset.surface,
          elevation: 14,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Container(
            constraints: const BoxConstraints(maxHeight: 420),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: themeState.preset.border),
            ),
            child: _isLoading && _artists.isEmpty && _tracks.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 12),
                        Text('Buscando artistas e músicas...'),
                      ],
                    ),
                  )
                : (_artists.isEmpty && _tracks.isEmpty)
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Nenhuma sugestão para "${_ctrl.text}". Aperte Enter para busca completa.',
                          style: TextStyle(
                            fontSize: 13,
                            color: themeState.preset.textSecondary,
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_artists.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                                child: Text(
                                  'ARTISTAS',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                    color: themeState.accent,
                                  ),
                                ),
                              ),
                              ..._artists.take(3).map((artist) {
                                return ListTile(
                                  dense: true,
                                  leading: CircleAvatar(
                                    radius: 20,
                                    backgroundColor: themeState.accent
                                        .withValues(alpha: 0.2),
                                    backgroundImage: artist.pictureUrl != null
                                        ? NetworkImage(artist.pictureUrl!)
                                        : null,
                                    child: artist.pictureUrl == null
                                        ? const Icon(Icons.person_rounded)
                                        : null,
                                  ),
                                  title: Text(
                                    artist.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Artista • ${artist.formattedFans}',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  trailing: const Icon(
                                    Icons.north_west_rounded,
                                    size: 16,
                                  ),
                                  onTap: () => _selectArtist(artist),
                                );
                              }),
                            ],
                            if (_tracks.isNotEmpty) ...[
                              if (_artists.isNotEmpty)
                                const Divider(height: 10),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                                child: Text(
                                  'MÚSICAS',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                    color: themeState.preset.textSecondary,
                                  ),
                                ),
                              ),
                              ..._tracks.take(4).map((track) {
                                return ListTile(
                                  dense: true,
                                  leading: TrackArtwork(track: track, size: 38),
                                  title: Text(
                                    track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    track.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  trailing: Icon(
                                    Icons.play_arrow_rounded,
                                    color: themeState.accent,
                                  ),
                                  onTap: () => _playTrack(track),
                                );
                              }),
                            ],
                            const Divider(height: 8),
                            ListTile(
                              dense: true,
                              leading: const Icon(Icons.search_rounded, size: 18),
                              title: Text(
                                'Ver todos os resultados para "${_ctrl.text.trim()}"',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: themeState.accent,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                              onTap: () => _submitSearch(_ctrl.text),
                            ),
                          ],
                        ),
                      ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(zynkThemeProvider);

    return CompositedTransformTarget(
      link: _layerLink,
      child: SizedBox(
        width: 380,
        height: 40,
        child: TextField(
          controller: _ctrl,
          focusNode: _focusNode,
          onChanged: _onTextChanged,
          onSubmitted: _submitSearch,
          decoration: InputDecoration(
            hintText: 'Pesquise artistas ou músicas (ex: Marília Mendonça)...',
            prefixIcon: const Icon(Icons.search_rounded, size: 19),
            suffixIcon: _ctrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 17),
                    onPressed: () {
                      _ctrl.clear();
                      _artists = const [];
                      _tracks = const [];
                      _removeOverlay();
                      setState(() {});
                    },
                  )
                : null,
            contentPadding: const EdgeInsets.symmetric(vertical: 0),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide(color: themeState.preset.border),
            ),
          ),
        ),
      ),
    );
  }
}
