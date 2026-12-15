import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/music_source.dart';
import '../../core/models/playlist.dart';
import '../../core/models/track.dart';
import '../../core/utils/formatters.dart';
import 'spotify_auth_service.dart';

class SourceCredentials {
  const SourceCredentials({
    this.spotifyClientId = '',
    this.spotifyAccessToken = '',
    this.spotifyRefreshToken = '',
    this.spotifyTokenExpiresAt,
    this.youtubeApiKey = '',
  });

  final String spotifyClientId;
  final String spotifyAccessToken;
  final String spotifyRefreshToken;
  final DateTime? spotifyTokenExpiresAt;
  final String youtubeApiKey;

  bool get hasSpotifyToken => spotifyAccessToken.trim().isNotEmpty;
  bool get hasSpotifyClientId => spotifyClientId.trim().isNotEmpty;
  bool get isSpotifyConnected =>
      hasSpotifyToken || spotifyRefreshToken.trim().isNotEmpty;
  bool get hasYoutubeKey => youtubeApiKey.trim().isNotEmpty;

  bool get isSpotifyTokenExpired {
    if (spotifyTokenExpiresAt == null) return false;
    return DateTime.now().isAfter(spotifyTokenExpiresAt!);
  }

  SourceCredentials copyWith({
    String? spotifyClientId,
    String? spotifyAccessToken,
    String? spotifyRefreshToken,
    DateTime? spotifyTokenExpiresAt,
    bool clearSpotifyExpiresAt = false,
    String? youtubeApiKey,
  }) {
    return SourceCredentials(
      spotifyClientId: spotifyClientId ?? this.spotifyClientId,
      spotifyAccessToken: spotifyAccessToken ?? this.spotifyAccessToken,
      spotifyRefreshToken: spotifyRefreshToken ?? this.spotifyRefreshToken,
      spotifyTokenExpiresAt: clearSpotifyExpiresAt
          ? null
          : (spotifyTokenExpiresAt ?? this.spotifyTokenExpiresAt),
      youtubeApiKey: youtubeApiKey ?? this.youtubeApiKey,
    );
  }
}

class SourceCredentialsNotifier extends Notifier<SourceCredentials> {
  static const _kSpClient = 'zynk_spotify_client_id';
  static const _kSpToken = 'zynk_spotify_access_token';
  static const _kSpRefresh = 'zynk_spotify_refresh_token';
  static const _kSpExpires = 'zynk_spotify_expires_at';
  static const _kYtKey = 'zynk_youtube_api_key';

  final _spotifyAuth = SpotifyAuthService();

  @override
  SourceCredentials build() {
    _restore();
    return const SourceCredentials();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final expiresMs = prefs.getInt(_kSpExpires);
    state = SourceCredentials(
      spotifyClientId: prefs.getString(_kSpClient) ?? '',
      spotifyAccessToken: prefs.getString(_kSpToken) ?? '',
      spotifyRefreshToken: prefs.getString(_kSpRefresh) ?? '',
      spotifyTokenExpiresAt: expiresMs != null
          ? DateTime.fromMillisecondsSinceEpoch(expiresMs)
          : null,
      youtubeApiKey: prefs.getString(_kYtKey) ?? '',
    );
  }

  Future<void> save({
    required String spotifyClientId,
    String? spotifyAccessToken,
    required String youtubeApiKey,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final cleanSpClient = spotifyClientId.trim();
    final cleanYtKey = youtubeApiKey.trim();
    await prefs.setString(_kSpClient, cleanSpClient);
    await prefs.setString(_kYtKey, cleanYtKey);
    if (spotifyAccessToken != null) {
      await prefs.setString(_kSpToken, spotifyAccessToken.trim());
    }
    state = state.copyWith(
      spotifyClientId: cleanSpClient,
      spotifyAccessToken: spotifyAccessToken?.trim() ?? state.spotifyAccessToken,
      youtubeApiKey: cleanYtKey,
    );
  }

  Future<void> connectSpotifyPkce({String? clientIdOverride}) async {
    final clientId = (clientIdOverride ?? state.spotifyClientId).trim();
    final result = await _spotifyAuth.authorizeWithPkce(clientId: clientId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSpClient, clientId);
    await prefs.setString(_kSpToken, result.accessToken);
    await prefs.setString(_kSpRefresh, result.refreshToken);
    await prefs.setInt(_kSpExpires, result.expiresAt.millisecondsSinceEpoch);

    state = state.copyWith(
      spotifyClientId: clientId,
      spotifyAccessToken: result.accessToken,
      spotifyRefreshToken: result.refreshToken,
      spotifyTokenExpiresAt: result.expiresAt,
    );
  }

  Future<void> disconnectSpotify() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kSpToken);
    await prefs.remove(_kSpRefresh);
    await prefs.remove(_kSpExpires);
    state = state.copyWith(
      spotifyAccessToken: '',
      spotifyRefreshToken: '',
      clearSpotifyExpiresAt: true,
    );
  }

  Future<String?> getValidSpotifyAccessToken() async {
    if (!state.isSpotifyConnected) return null;
    if (state.hasSpotifyToken && !state.isSpotifyTokenExpired) {
      return state.spotifyAccessToken;
    }
    if (state.spotifyRefreshToken.isEmpty || state.spotifyClientId.isEmpty) {
      return state.hasSpotifyToken ? state.spotifyAccessToken : null;
    }

    final refreshed = await _spotifyAuth.refreshAccessToken(
      clientId: state.spotifyClientId,
      refreshToken: state.spotifyRefreshToken,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSpToken, refreshed.accessToken);
    await prefs.setString(_kSpRefresh, refreshed.refreshToken);
    await prefs.setInt(_kSpExpires, refreshed.expiresAt.millisecondsSinceEpoch);

    state = state.copyWith(
      spotifyAccessToken: refreshed.accessToken,
      spotifyRefreshToken: refreshed.refreshToken,
      spotifyTokenExpiresAt: refreshed.expiresAt,
    );
    return refreshed.accessToken;
  }
}

final sourceCredentialsProvider =
    NotifierProvider<SourceCredentialsNotifier, SourceCredentials>(
  SourceCredentialsNotifier.new,
);

class SpotifyPlaylistBundle {
  const SpotifyPlaylistBundle({
    required this.playlist,
    required this.tracks,
  });

  final PlaylistModel playlist;
  final List<Track> tracks;
}

class MusicSourceService {
  static const _audioExtensions = <String>{
    'mp3',
    'flac',
    'm4a',
    'wav',
    'ogg',
    'aac',
    'opus',
  };
  static const _uuid = Uuid();

  /// Lets the user pick one or more local audio files (MP3/FLAC/M4A/WAV/OGG).
  Future<List<Track>> pickLocalAudioFiles() async {
    final files = await FilePicker.pickFiles(
      type: Platform.isAndroid ? FileType.audio : FileType.custom,
      allowedExtensions:
          Platform.isAndroid ? null : _audioExtensions.toList(),
      dialogTitle: 'Importar músicas locais para o Zynk Music',
    );
    if (files.isEmpty) return [];

    final tracks = <Track>[];
    for (final file in files) {
      final filePath = file.path;
      if (filePath == null || filePath.isEmpty) continue;
      tracks.add(_trackFromFilePath(filePath));
    }
    return tracks;
  }

  /// Scans an entire local directory recursively for audio files.
  /// Works reliably on Windows (handles accents, spaces and permission-denied
  /// subfolders) and Android (maps SAF primary storage URIs or falls back to
  /// multi-file audio selection when Scoped Storage blocks direct listing).
  Future<List<Track>> pickLocalAudioFolder() async {
    if (Platform.isAndroid) {
      try {
        final dirUri = await FilePicker.pickDirectory(
          dialogTitle: 'Selecionar pasta de músicas',
        );
        if (dirUri != null) {
          final resolved = _resolveAndroidSafPath(dirUri);
          if (resolved != null) {
            final dir = Directory(resolved);
            if (dir.existsSync()) {
              final tracks = <Track>[];
              await _scanDirectorySafely(dir, tracks);
              if (tracks.isNotEmpty) return tracks;
            }
          }
        }
      } catch (_) {}
      // Android 11+ Scoped Storage blocks raw Directory.list() on SAF URIs:
      // seamlessly open multi-file audio picker so the user can select all songs!
      return pickLocalAudioFiles();
    }

    final dirUri = await FilePicker.pickDirectory(
      dialogTitle: 'Selecionar pasta de músicas',
    );
    if (dirUri == null) return [];

    String dirPath;
    try {
      dirPath = dirUri.scheme == 'file'
          ? dirUri.toFilePath(windows: Platform.isWindows)
          : Uri.decodeFull(dirUri.path);
    } catch (_) {
      dirPath = Uri.decodeFull(dirUri.path);
    }
    if (Platform.isWindows &&
        dirPath.startsWith('/') &&
        dirPath.length >= 3 &&
        dirPath[2] == ':') {
      dirPath = dirPath.substring(1);
    }
    if (dirPath.isEmpty) return [];

    final dir = Directory(dirPath);
    if (!dir.existsSync()) return [];

    final tracks = <Track>[];
    await _scanDirectorySafely(dir, tracks);
    return tracks;
  }

  String? _resolveAndroidSafPath(Uri uri) {
    final decoded = Uri.decodeFull(uri.toString());
    final primaryIdx = decoded.indexOf('primary:');
    if (primaryIdx != -1) {
      final rel = decoded.substring(primaryIdx + 'primary:'.length);
      return rel.isEmpty
          ? '/storage/emulated/0'
          : '/storage/emulated/0/$rel';
    }
    if (uri.scheme == 'file') return uri.toFilePath();
    return null;
  }

  Future<void> _scanDirectorySafely(Directory dir, List<Track> out) async {
    try {
      await for (final entity in dir.list(recursive: false, followLinks: false)) {
        if (entity is File) {
          final ext =
              p.extension(entity.path).replaceFirst('.', '').toLowerCase();
          if (_audioExtensions.contains(ext)) {
            out.add(_trackFromFilePath(entity.path));
          }
        } else if (entity is Directory) {
          await _scanDirectorySafely(entity, out);
        }
      }
    } catch (_) {
      // Skip restricted system subfolders without aborting the whole scan
    }
  }

  Track _trackFromFilePath(String filePath) {
    final baseName = p.basenameWithoutExtension(filePath).trim();
    final folderName = p.basename(p.dirname(filePath));
    String artist = 'Arquivo Local';
    String title = baseName;

    if (baseName.contains(' - ')) {
      final parts = baseName.split(' - ');
      artist = parts.first.trim();
      title = parts.sublist(1).join(' - ').trim();
    }

    return Track(
      id: 'local_${_uuid.v4()}',
      title: title.isEmpty ? baseName : title,
      artist: artist.isEmpty ? 'Arquivo Local' : artist,
      album: folderName.isEmpty ? 'Biblioteca Local' : folderName,
      durationMs: 210000,
      source: MusicSource.local,
      sourceUri: filePath,
      accentColorValue: deterministicAccentColor(baseName),
      addedAt: DateTime.now(),
    );
  }

  Track? _parseSpotifyTrackItem(Map<String, dynamic> item, {bool liked = false}) {
    final id = item['id'] as String?;
    if (id == null || id.isEmpty) return null;

    final artists = (item['artists'] as List<dynamic>? ?? [])
        .map((a) => (a as Map<String, dynamic>)['name'] as String? ?? '')
        .where((n) => n.isNotEmpty)
        .join(', ');
    final albumMap = item['album'] as Map<String, dynamic>?;
    final images = albumMap?['images'] as List<dynamic>? ?? [];
    final imageUrl = images.isNotEmpty
        ? (images.first as Map<String, dynamic>)['url'] as String?
        : null;
    final previewUrl = item['preview_url'] as String?;
    final spotifyUri = item['uri'] as String? ?? 'spotify:track:$id';

    return Track(
      id: 'sp_$id',
      title: (item['name'] as String?) ?? 'Sem título',
      artist: artists.isEmpty ? 'Artista Spotify' : artists,
      album: (albumMap?['name'] as String?) ?? 'Spotify',
      durationMs: (item['duration_ms'] as int?) ?? 180000,
      source: MusicSource.spotify,
      sourceUri: (previewUrl != null && previewUrl.isNotEmpty)
          ? previewUrl
          : spotifyUri,
      artworkUrl: imageUrl,
      accentColorValue: 0xFF1DB954,
      isLiked: liked,
      addedAt: DateTime.now(),
    );
  }

  /// Official Spotify Web API search (requires valid OAuth Bearer token).
  Future<List<Track>> searchSpotifyOfficial({
    required String query,
    required String accessToken,
  }) async {
    if (query.trim().isEmpty || accessToken.trim().isEmpty) return [];
    final uri = Uri.https('api.spotify.com', '/v1/search', {
      'q': query.trim(),
      'type': 'track',
      'limit': '12',
    });

    final resp = await http.get(
      uri,
      headers: {'Authorization': 'Bearer ${accessToken.trim()}'},
    );
    if (resp.statusCode != 200) {
      throw HttpException('Spotify API retornou HTTP ${resp.statusCode}');
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final items = ((decoded['tracks'] as Map<String, dynamic>?)?['items']
            as List<dynamic>?) ??
        [];

    return items
        .map((raw) => _parseSpotifyTrackItem(raw as Map<String, dynamic>))
        .whereType<Track>()
        .toList();
  }

  /// Fetches the user's real Liked Songs from Spotify Web API.
  Future<List<Track>> fetchSpotifyLikedTracks(String accessToken) async {
    final uri = Uri.https('api.spotify.com', '/v1/me/tracks', {'limit': '50'});
    final resp = await http.get(
      uri,
      headers: {'Authorization': 'Bearer ${accessToken.trim()}'},
    );
    if (resp.statusCode != 200) {
      throw HttpException(
        'Spotify /me/tracks retornou HTTP ${resp.statusCode}',
      );
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final items = (decoded['items'] as List<dynamic>?) ?? [];
    final tracks = <Track>[];
    for (final raw in items) {
      final trackMap = (raw as Map<String, dynamic>)['track'];
      if (trackMap is Map<String, dynamic>) {
        final parsed = _parseSpotifyTrackItem(trackMap, liked: true);
        if (parsed != null) tracks.add(parsed);
      }
    }
    return tracks;
  }

  /// Fetches the user's real Spotify playlists and their tracks.
  Future<List<SpotifyPlaylistBundle>> fetchSpotifyPlaylistsWithTracks(
    String accessToken,
  ) async {
    final uri =
        Uri.https('api.spotify.com', '/v1/me/playlists', {'limit': '15'});
    final resp = await http.get(
      uri,
      headers: {'Authorization': 'Bearer ${accessToken.trim()}'},
    );
    if (resp.statusCode != 200) {
      throw HttpException(
        'Spotify /me/playlists retornou HTTP ${resp.statusCode}',
      );
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final items = (decoded['items'] as List<dynamic>?) ?? [];
    final bundles = <SpotifyPlaylistBundle>[];

    for (final raw in items) {
      final plMap = raw as Map<String, dynamic>;
      final spId = plMap['id'] as String?;
      final name = (plMap['name'] as String?) ?? 'Playlist Spotify';
      if (spId == null || spId.isEmpty) continue;

      final tracksResp = await http.get(
        Uri.https(
          'api.spotify.com',
          '/v1/playlists/$spId/tracks',
          {'limit': '50'},
        ),
        headers: {'Authorization': 'Bearer ${accessToken.trim()}'},
      );

      final plTracks = <Track>[];
      if (tracksResp.statusCode == 200) {
        final trDecoded = jsonDecode(tracksResp.body) as Map<String, dynamic>;
        final trItems = (trDecoded['items'] as List<dynamic>?) ?? [];
        for (final trRaw in trItems) {
          final trackMap = (trRaw as Map<String, dynamic>)['track'];
          if (trackMap is Map<String, dynamic>) {
            final parsed = _parseSpotifyTrackItem(trackMap);
            if (parsed != null) plTracks.add(parsed);
          }
        }
      }

      bundles.add(
        SpotifyPlaylistBundle(
          playlist: PlaylistModel(
            id: 'sp_pl_$spId',
            name: name,
            description:
                (plMap['description'] as String?)?.trim().isNotEmpty == true
                    ? (plMap['description'] as String).trim()
                    : 'Importada do Spotify',
            coverColorValue: 0xFF1DB954,
            trackIds: plTracks.map((t) => t.id).toList(),
            createdAt: DateTime.now(),
          ),
          tracks: plTracks,
        ),
      );
    }

    return bundles;
  }

  /// Official YouTube Data API v3 search (requires Google Cloud API Key).
  Future<List<Track>> searchYouTubeOfficial({
    required String query,
    required String apiKey,
  }) async {
    if (query.trim().isEmpty || apiKey.trim().isEmpty) return [];
    final uri = Uri.https('www.googleapis.com', '/youtube/v3/search', {
      'part': 'snippet',
      'type': 'video',
      'videoCategoryId': '10',
      'maxResults': '12',
      'q': query.trim(),
      'key': apiKey.trim(),
    });

    final resp = await http.get(uri);
    if (resp.statusCode != 200) {
      throw HttpException('YouTube Data API retornou HTTP ${resp.statusCode}');
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final items = (decoded['items'] as List<dynamic>?) ?? [];

    return items.map((raw) {
      final item = raw as Map<String, dynamic>;
      final idMap = item['id'] as Map<String, dynamic>?;
      final videoId = (idMap?['videoId'] as String?) ?? _uuid.v4();
      final snippet = item['snippet'] as Map<String, dynamic>? ?? {};
      final thumbs = snippet['thumbnails'] as Map<String, dynamic>? ?? {};
      final highThumb = (thumbs['high'] as Map<String, dynamic>?) ??
          (thumbs['medium'] as Map<String, dynamic>?) ??
          (thumbs['default'] as Map<String, dynamic>?);

      return Track(
        id: 'yt_$videoId',
        title: (snippet['title'] as String?) ?? 'Vídeo YouTube',
        artist: (snippet['channelTitle'] as String?) ?? 'YouTube',
        album: 'YouTube Music',
        durationMs: 210000,
        source: MusicSource.youtube,
        sourceUri: 'youtube:video:$videoId',
        artworkUrl: highThumb?['url'] as String?,
        accentColorValue: 0xFFFF3B5C,
        addedAt: DateTime.now(),
      );
    }).toList();
  }
}

final musicSourceServiceProvider = Provider<MusicSourceService>(
  (ref) => MusicSourceService(),
);
