import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/zynk_database.dart';
import '../../../core/models/music_source.dart';
import '../../../core/models/playlist.dart';
import '../../../core/models/track.dart';
import '../../../core/utils/formatters.dart';
import '../../../services/sources/music_source_service.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../../services/sync/cloud_sync_service.dart';
import '../../auth/controller/auth_controller.dart';

class LibraryState {
  const LibraryState({
    this.tracks = const [],
    this.playlists = const [],
    this.selectedSourceFilter,
    this.isLoading = true,
    this.remoteSearchResults = const [],
    this.remoteArtists = const [],
    this.remoteTopArtist,
    this.remoteTopArtistTracks = const [],
    this.isSearchingRemote = false,
    this.isLoadingArtist = false,
    this.remoteError,
  });

  final List<Track> tracks;
  final List<PlaylistModel> playlists;
  final MusicSource? selectedSourceFilter;
  final bool isLoading;
  final List<Track> remoteSearchResults;
  final List<ArtistProfile> remoteArtists;
  final ArtistProfile? remoteTopArtist;
  final List<Track> remoteTopArtistTracks;
  final bool isSearchingRemote;
  final bool isLoadingArtist;
  final String? remoteError;

  List<Track> get filteredTracks {
    if (selectedSourceFilter == null) return tracks;
    return tracks.where((t) => t.source == selectedSourceFilter).toList();
  }

  List<Track> get likedTracks => tracks.where((t) => t.isLiked).toList();

  List<Track> get localTracks =>
      tracks.where((t) => t.source == MusicSource.local).toList();

  List<Track> tracksForPlaylist(PlaylistModel playlist) {
    final map = {for (final t in tracks) t.id: t};
    return playlist.trackIds.map((id) => map[id]).whereType<Track>().toList();
  }

  LibraryState copyWith({
    List<Track>? tracks,
    List<PlaylistModel>? playlists,
    MusicSource? selectedSourceFilter,
    bool clearSourceFilter = false,
    bool? isLoading,
    List<Track>? remoteSearchResults,
    List<ArtistProfile>? remoteArtists,
    ArtistProfile? remoteTopArtist,
    bool clearRemoteTopArtist = false,
    List<Track>? remoteTopArtistTracks,
    bool? isSearchingRemote,
    bool? isLoadingArtist,
    String? remoteError,
    bool clearRemoteError = false,
  }) {
    return LibraryState(
      tracks: tracks ?? this.tracks,
      playlists: playlists ?? this.playlists,
      selectedSourceFilter: clearSourceFilter
          ? null
          : (selectedSourceFilter ?? this.selectedSourceFilter),
      isLoading: isLoading ?? this.isLoading,
      remoteSearchResults: remoteSearchResults ?? this.remoteSearchResults,
      remoteArtists: remoteArtists ?? this.remoteArtists,
      remoteTopArtist: clearRemoteTopArtist
          ? null
          : (remoteTopArtist ?? this.remoteTopArtist),
      remoteTopArtistTracks:
          remoteTopArtistTracks ?? this.remoteTopArtistTracks,
      isSearchingRemote: isSearchingRemote ?? this.isSearchingRemote,
      isLoadingArtist: isLoadingArtist ?? this.isLoadingArtist,
      remoteError:
          clearRemoteError ? null : (remoteError ?? this.remoteError),
    );
  }
}

class LibraryController extends Notifier<LibraryState> {
  static const _uuid = Uuid();

  @override
  LibraryState build() {
    _load();
    return const LibraryState();
  }

  ZynkDatabase get _db => ZynkDatabase.instance;

  void _scheduleCloudSync() {
    final user = ref.read(authControllerProvider).user;
    ref.read(cloudSyncProvider.notifier).scheduleAutoUpload(user);
  }

  Future<void> _load() async {
    final tracks = await _db.getAllTracks();
    final playlists = await _db.getAllPlaylists();
    state = state.copyWith(
      tracks: tracks,
      playlists: playlists,
      isLoading: false,
    );
  }

  Future<void> refresh() => _load();

  void setSourceFilter(MusicSource? source) {
    state = state.copyWith(
      selectedSourceFilter: source,
      clearSourceFilter: source == null,
    );
  }

  Future<void> toggleLike(String trackId) async {
    final idx = state.tracks.indexWhere((t) => t.id == trackId);
    if (idx == -1) return;
    final current = state.tracks[idx];
    final updated = current.copyWith(isLiked: !current.isLiked);
    final nextList = [...state.tracks]..[idx] = updated;
    state = state.copyWith(tracks: nextList);
    await _db.setTrackLiked(trackId, updated.isLiked);
    _scheduleCloudSync();
  }

  Future<void> saveTrackToLibrary(Track track) async {
    final exists = state.tracks.any((t) => t.id == track.id);
    if (!exists) {
      state = state.copyWith(tracks: [track, ...state.tracks]);
    }
    await _db.upsertTrack(track);
    _scheduleCloudSync();
  }

  Future<int> importLocalFiles() async {
    final imported =
        await ref.read(musicSourceServiceProvider).pickLocalAudioFiles();
    if (imported.isEmpty) return 0;
    await _db.upsertTracks(imported);
    await _load();
    return imported.length;
  }

  Future<int> importLocalFolder() async {
    final imported =
        await ref.read(musicSourceServiceProvider).pickLocalAudioFolder();
    if (imported.isEmpty) return 0;
    await _db.upsertTracks(imported);
    await _load();
    return imported.length;
  }

  Future<PlaylistModel> createPlaylist({
    required String name,
    String description = '',
    List<String> initialTrackIds = const [],
  }) async {
    final playlist = PlaylistModel(
      id: 'pl_${_uuid.v4()}',
      name: name.trim(),
      description: description.trim(),
      coverColorValue: deterministicAccentColor(name),
      trackIds: initialTrackIds,
      createdAt: DateTime.now(),
      sortOrder: 0,
    );
    final nextList = [
      playlist,
      for (var i = 0; i < state.playlists.length; i++)
        state.playlists[i].copyWith(sortOrder: i + 1),
    ];
    await _db.savePlaylist(playlist);
    await _db.savePlaylistsOrder(nextList);
    state = state.copyWith(playlists: nextList);
    _scheduleCloudSync();
    return playlist;
  }

  Future<String?> pickPlaylistCoverImage() async {
    final files = await FilePicker.pickFiles(
      type: FileType.image,
      dialogTitle: 'Escolher capa personalizada da playlist',
    );
    if (files.isEmpty) return null;
    return files.first.path;
  }

  Future<void> updatePlaylist(
    String playlistId, {
    required String name,
    required String description,
    String? coverImagePath,
    bool clearCoverImagePath = false,
  }) async {
    final idx = state.playlists.indexWhere((p) => p.id == playlistId);
    if (idx == -1) return;
    final updated = state.playlists[idx].copyWith(
      name: name.trim(),
      description: description.trim(),
      coverImagePath: coverImagePath,
      clearCoverImagePath: clearCoverImagePath,
    );
    final list = [...state.playlists]..[idx] = updated;
    state = state.copyWith(playlists: list);
    await _db.savePlaylist(updated);
    _scheduleCloudSync();
  }

  Future<void> renamePlaylist(
    String playlistId, {
    required String name,
    required String description,
  }) =>
      updatePlaylist(playlistId, name: name, description: description);

  Future<void> deletePlaylist(String playlistId) async {
    final list = state.playlists.where((p) => p.id != playlistId).toList();
    state = state.copyWith(playlists: list);
    await _db.deletePlaylist(playlistId);
    _scheduleCloudSync();
  }

  Future<bool> addTrackToPlaylist(String playlistId, Track track) async {
    await saveTrackToLibrary(track);
    final idx = state.playlists.indexWhere((p) => p.id == playlistId);
    if (idx == -1) return false;
    final playlist = state.playlists[idx];
    if (playlist.trackIds.contains(track.id)) return false;

    final updated = playlist.copyWith(
      trackIds: [...playlist.trackIds, track.id],
    );
    final list = [...state.playlists]..[idx] = updated;
    state = state.copyWith(playlists: list);
    await _db.savePlaylist(updated);
    _scheduleCloudSync();
    return true;
  }

  Future<void> removeTrackFromPlaylist(String playlistId, String trackId) async {
    final idx = state.playlists.indexWhere((p) => p.id == playlistId);
    if (idx == -1) return;
    final playlist = state.playlists[idx];
    final updated = playlist.copyWith(
      trackIds: playlist.trackIds.where((id) => id != trackId).toList(),
    );
    final list = [...state.playlists]..[idx] = updated;
    state = state.copyWith(playlists: list);
    await _db.savePlaylist(updated);
    _scheduleCloudSync();
  }

  Future<void> reorderPlaylists(int oldIndex, int newIndex) async {
    final list = [...state.playlists];
    if (oldIndex < 0 || oldIndex >= list.length) return;
    final moved = list.removeAt(oldIndex);
    list.insert(newIndex.clamp(0, list.length), moved);

    final reindexed = [
      for (var i = 0; i < list.length; i++) list[i].copyWith(sortOrder: i),
    ];
    state = state.copyWith(playlists: reindexed);
    await _db.savePlaylistsOrder(reindexed);
    _scheduleCloudSync();
  }

  Future<void> reorderPlaylistTracks(
    String playlistId,
    int oldIndex,
    int newIndex,
  ) async {
    final idx = state.playlists.indexWhere((p) => p.id == playlistId);
    if (idx == -1) return;
    final playlist = state.playlists[idx];
    final trackIds = [...playlist.trackIds];
    if (oldIndex < 0 || oldIndex >= trackIds.length) return;
    final moved = trackIds.removeAt(oldIndex);
    trackIds.insert(newIndex.clamp(0, trackIds.length), moved);

    final updated = playlist.copyWith(trackIds: trackIds);
    final list = [...state.playlists]..[idx] = updated;
    state = state.copyWith(playlists: list);
    await _db.savePlaylist(updated);
    _scheduleCloudSync();
  }

  Future<PlaylistModel> importPlaylistFromUrl(String url) async {
    final baseUrl = ref.read(backendUrlProvider);
    String? spToken;
    try {
      spToken = await ref
          .read(sourceCredentialsProvider.notifier)
          .getValidSpotifyAccessToken();
    } catch (_) {}

    final imported = await ref
        .read(zynkBackendServiceProvider)
        .importPlaylistByUrl(
          baseUrl: baseUrl,
          playlistUrl: url,
          spotifyAccessToken: spToken,
        );

    if (imported.tracks.isEmpty) {
      throw Exception('Nenhuma música válida foi encontrada nessa playlist.');
    }

    await _db.upsertTracks(imported.tracks);
    final playlist = PlaylistModel(
      id: 'pl_${_uuid.v4()}',
      name: imported.name,
      description: imported.description,
      coverColorValue: imported.source.badgeColor.toARGB32(),
      trackIds: imported.tracks.map((t) => t.id).toList(),
      createdAt: DateTime.now(),
    );
    await _db.savePlaylist(playlist);
    await _load();
    _scheduleCloudSync();
    return playlist;
  }

  Future<PlaylistModel> importPlaylistFromText({
    required String name,
    required String text,
  }) async {
    final baseUrl = ref.read(backendUrlProvider);
    final imported = await ref
        .read(zynkBackendServiceProvider)
        .importPlaylistFromTextList(
          baseUrl: baseUrl,
          name: name,
          text: text,
        );

    if (imported.tracks.isEmpty) {
      throw Exception('Nenhuma música foi encontrada a partir dessa lista.');
    }

    await _db.upsertTracks(imported.tracks);
    final playlist = PlaylistModel(
      id: 'pl_${_uuid.v4()}',
      name: imported.name,
      description: imported.description,
      coverColorValue: deterministicAccentColor(imported.name),
      trackIds: imported.tracks.map((t) => t.id).toList(),
      createdAt: DateTime.now(),
    );
    await _db.savePlaylist(playlist);
    await _load();
    _scheduleCloudSync();
    return playlist;
  }

  Future<({int tracksImported, int playlistsImported})>
      importSpotifyLibrary() async {
    final token = await ref
        .read(sourceCredentialsProvider.notifier)
        .getValidSpotifyAccessToken();
    if (token == null || token.isEmpty) {
      throw Exception('Conecte sua conta do Spotify primeiro em Ajustes.');
    }

    final service = ref.read(musicSourceServiceProvider);
    final likedTracks = await service.fetchSpotifyLikedTracks(token);
    final bundles = await service.fetchSpotifyPlaylistsWithTracks(token);

    final allTracks = <String, Track>{
      for (final t in likedTracks) t.id: t,
    };
    for (final bundle in bundles) {
      for (final t in bundle.tracks) {
        allTracks.putIfAbsent(t.id, () => t);
      }
    }

    await _db.upsertTracks(allTracks.values.toList());
    for (final bundle in bundles) {
      await _db.savePlaylist(bundle.playlist);
    }

    await _load();
    return (
      tracksImported: allTracks.length,
      playlistsImported: bundles.length,
    );
  }

  Future<void> selectArtistSpotlight(ArtistProfile artist) async {
    state = state.copyWith(
      remoteTopArtist: artist,
      isLoadingArtist: true,
    );
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final res = await ref
          .read(zynkBackendServiceProvider)
          .fetchArtistTopTracks(baseUrl: baseUrl, artistId: artist.id);
      state = state.copyWith(
        remoteTopArtist: res.artist ?? artist,
        remoteTopArtistTracks: res.topTracks,
        isLoadingArtist: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingArtist: false);
    }
  }

  Future<void> searchOfficialApis(
    String query, {
    MusicSource? sourceFilter,
  }) async {
    final q = query.trim();
    if (q.isEmpty) {
      state = state.copyWith(
        remoteSearchResults: const [],
        remoteArtists: const [],
        clearRemoteTopArtist: true,
        remoteTopArtistTracks: const [],
        isSearchingRemote: false,
        clearRemoteError: true,
      );
      return;
    }

    state = state.copyWith(isSearchingRemote: true, clearRemoteError: true);

    // 1. Primary path: Zynk Backend (zero API key setup for users!)
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final resp = await ref.read(zynkBackendServiceProvider).search(
            baseUrl: baseUrl,
            query: q,
            filter: sourceFilter,
          );
      state = state.copyWith(
        remoteSearchResults: resp.tracks,
        remoteArtists: resp.artists,
        remoteTopArtist: resp.topArtist,
        clearRemoteTopArtist: resp.topArtist == null,
        remoteTopArtistTracks: resp.topArtistTracks,
        isSearchingRemote: false,
        remoteError: resp.tracks.isEmpty &&
                resp.topArtistTracks.isEmpty &&
                resp.errors.isNotEmpty
            ? resp.errors.join(' • ')
            : null,
      );
      return;
    } catch (_) {
      // Fall through to optional local user credentials if backend is offline
    }

    final creds = ref.read(sourceCredentialsProvider);
    final service = ref.read(musicSourceServiceProvider);

    if (!creds.isSpotifyConnected && !creds.hasYoutubeKey) {
      state = state.copyWith(
        remoteSearchResults: const [],
        isSearchingRemote: false,
        remoteError:
            'Sem conexão no momento. Verifique sua internet e tente novamente.',
      );
      return;
    }

    final results = <Track>[];
    final errors = <String>[];

    if (creds.isSpotifyConnected) {
      try {
        final validToken = await ref
            .read(sourceCredentialsProvider.notifier)
            .getValidSpotifyAccessToken();
        if (validToken != null && validToken.isNotEmpty) {
          results.addAll(
            await service.searchSpotifyOfficial(
              query: q,
              accessToken: validToken,
            ),
          );
        }
      } catch (e) {
        errors.add('Spotify: $e');
      }
    }

    if (creds.hasYoutubeKey) {
      try {
        results.addAll(
          await service.searchYouTubeOfficial(
            query: q,
            apiKey: creds.youtubeApiKey,
          ),
        );
      } catch (e) {
        errors.add('YouTube: $e');
      }
    }

    state = state.copyWith(
      remoteSearchResults: results,
      isSearchingRemote: false,
      remoteError: errors.isEmpty ? null : errors.join(' • '),
    );
  }
}

final libraryControllerProvider =
    NotifierProvider<LibraryController, LibraryState>(LibraryController.new);
