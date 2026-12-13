import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/music_source.dart';
import '../../core/models/track.dart';

/// Current compiled app version (matched against /api/app-version for updates).
const String kCurrentAppVersion = '1.1.1';
const int kCurrentAppBuild = 5;

/// Default backend URL. Can be baked into release builds via:
/// `flutter build windows --release --dart-define=ZYNK_BACKEND_URL=https://...`
const String kDefaultZynkBackendUrl = String.fromEnvironment(
  'ZYNK_BACKEND_URL',
  defaultValue: 'https://zynk-music.onrender.com',
);

class AppVersionInfo {
  const AppVersionInfo({
    required this.version,
    required this.buildNumber,
    this.releaseTitle = '',
    this.windowsDownloadUrl = '',
    this.androidDownloadUrl = '',
    this.releasePageUrl = '',
    this.releaseNotes = '',
    this.publishedAt,
  });

  final String version;
  final int buildNumber;
  final String releaseTitle;
  final String windowsDownloadUrl;
  final String androidDownloadUrl;
  final String releasePageUrl;
  final String releaseNotes;
  final DateTime? publishedAt;

  bool get hasUpdate {
    final cmp = _compareSemver(version, kCurrentAppVersion);
    if (cmp > 0) return true;
    if (cmp < 0) return false;
    return buildNumber > kCurrentAppBuild;
  }

  String get downloadUrlForCurrentPlatform {
    if (Platform.isAndroid) {
      return androidDownloadUrl.isNotEmpty
          ? androidDownloadUrl
          : releasePageUrl;
    }
    return windowsDownloadUrl.isNotEmpty ? windowsDownloadUrl : releasePageUrl;
  }

  static int _compareSemver(String a, String b) {
    final pa = a
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('.')
        .map((s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final pb = b
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('.')
        .map((s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }
}

class ArtistProfile {
  const ArtistProfile({
    required this.id,
    required this.name,
    this.pictureUrl,
    this.bannerUrl,
    this.fans = 0,
    this.albums = 0,
  });

  final String id;
  final String name;
  final String? pictureUrl;
  final String? bannerUrl;
  final int fans;
  final int albums;

  String get formattedFans {
    if (fans >= 1000000) {
      return '${(fans / 1000000).toStringAsFixed(1).replaceAll('.', ',')} mi fãs';
    }
    if (fans >= 1000) {
      return '${(fans / 1000).toStringAsFixed(0)} mil fãs';
    }
    return '$fans fãs';
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'pictureUrl': pictureUrl,
        'bannerUrl': bannerUrl,
        'fans': fans,
        'albums': albums,
      };

  factory ArtistProfile.fromMap(Map<String, dynamic> map) {
    return ArtistProfile(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] as String?) ?? 'Artista',
      pictureUrl: map['pictureUrl'] as String?,
      bannerUrl: (map['bannerUrl'] as String?) ?? (map['pictureUrl'] as String?),
      fans: (map['fans'] as num?)?.toInt() ?? 0,
      albums: (map['albums'] as num?)?.toInt() ?? 0,
    );
  }
}

class ArtistAlbum {
  const ArtistAlbum({
    required this.id,
    required this.title,
    this.coverUrl,
    this.releaseDate = '',
    this.recordType = 'album',
  });

  final String id;
  final String title;
  final String? coverUrl;
  final String releaseDate;
  final String recordType;

  String get year => releaseDate.length >= 4 ? releaseDate.substring(0, 4) : '';

  String get typeLabel => switch (recordType.toLowerCase()) {
        'single' => 'Single',
        'ep' => 'EP',
        _ => 'Álbum',
      };

  factory ArtistAlbum.fromMap(Map<String, dynamic> map) {
    return ArtistAlbum(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] as String?) ?? 'Álbum',
      coverUrl: map['coverUrl'] as String?,
      releaseDate: (map['releaseDate'] as String?) ?? '',
      recordType: (map['recordType'] as String?) ?? 'album',
    );
  }
}

class ArtistDetailResponse {
  const ArtistDetailResponse({
    this.artist,
    this.topTracks = const [],
    this.albums = const [],
    this.relatedArtists = const [],
  });

  final ArtistProfile? artist;
  final List<Track> topTracks;
  final List<ArtistAlbum> albums;
  final List<ArtistProfile> relatedArtists;
}

class BackendUrlNotifier extends Notifier<String> {
  static const _kBackendUrlKey = 'zynk_backend_url_v1';

  @override
  String build() {
    _restore();
    return kDefaultZynkBackendUrl;
  }

  Future<void> _restore() async {
    // If this build was compiled against a production HTTPS server, always use
    // that production URL so end users never get stuck on a stale local address.
    if (kDefaultZynkBackendUrl.startsWith('https://')) {
      state = _normalize(kDefaultZynkBackendUrl);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kBackendUrlKey);
    if (saved != null && saved.trim().isNotEmpty) {
      state = _normalize(saved);
    }
  }

  Future<void> setUrl(String url) async {
    final clean = _normalize(url);
    state = clean.isEmpty ? kDefaultZynkBackendUrl : clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBackendUrlKey, state);
  }

  String _normalize(String url) {
    var trimmed = url.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }
}

final backendUrlProvider =
    NotifierProvider<BackendUrlNotifier, String>(BackendUrlNotifier.new);

class LyricsLine {
  const LyricsLine({required this.timeMs, required this.text});

  final int timeMs;
  final String text;
}

class LyricsResult {
  const LyricsResult({
    required this.found,
    this.synced = const [],
    this.plain = '',
    this.instrumental = false,
  });

  final bool found;
  final List<LyricsLine> synced;
  final String plain;
  final bool instrumental;
}

class BackendSearchResponse {
  const BackendSearchResponse({
    required this.tracks,
    this.artists = const [],
    this.topArtist,
    this.topArtistTracks = const [],
    this.errors = const [],
  });

  final List<Track> tracks;
  final List<ArtistProfile> artists;
  final ArtistProfile? topArtist;
  final List<Track> topArtistTracks;
  final List<String> errors;
}

class ZynkBackendService {
  Track _parseTrack(Map<String, dynamic> map) {
    return Track(
      id: (map['id'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Sem título',
      artist: (map['artist'] as String?) ?? 'Artista',
      album: (map['album'] as String?) ?? 'Single',
      durationMs: (map['durationMs'] as int?) ?? 180000,
      source: MusicSource.fromString((map['source'] as String?) ?? 'catalog'),
      sourceUri: (map['sourceUri'] as String?) ?? '',
      artworkUrl: map['artworkUrl'] as String?,
      accentColorValue: (map['accentColorValue'] as int?) ?? 0xFF9D6BFF,
      addedAt: DateTime.now(),
    );
  }

  Future<AppVersionInfo?> fetchAppVersion(String baseUrl) async {
    try {
      final resp = await http
          .get(Uri.parse('$baseUrl/api/app-version'))
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return null;
      final d = jsonDecode(resp.body) as Map<String, dynamic>;
      return AppVersionInfo(
        version: (d['version'] as String?) ?? kCurrentAppVersion,
        buildNumber: (d['buildNumber'] as num?)?.toInt() ?? kCurrentAppBuild,
        releaseTitle: (d['releaseTitle'] as String?) ?? '',
        windowsDownloadUrl: (d['windowsDownloadUrl'] as String?) ?? '',
        androidDownloadUrl: (d['androidDownloadUrl'] as String?) ?? '',
        releasePageUrl: (d['releasePageUrl'] as String?) ?? '',
        releaseNotes: (d['releaseNotes'] as String?) ?? '',
        publishedAt: DateTime.tryParse((d['publishedAt'] as String?) ?? ''),
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> checkHealth(String baseUrl) async {
    try {
      final resp = await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 3));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<BackendSearchResponse> search({
    required String baseUrl,
    required String query,
    MusicSource? filter,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return const BackendSearchResponse(tracks: []);

    final sourceParam = switch (filter) {
      MusicSource.spotify => 'spotify',
      MusicSource.youtube => 'youtube',
      MusicSource.catalog => 'catalog',
      _ => 'all',
    };

    // ZYNK-GUARD: NÃO REMOVER. Spotify entra como fonte de catálogo no /api/search.
final uri = Uri.parse('$baseUrl/api/search').replace(
  queryParameters: {
    'q': q,
    'source': sourceParam,
    if (filter == MusicSource.spotify) 'includeSpotify': '1',
  },
);

    final resp = await http.get(uri).timeout(const Duration(seconds: 28));
    if (resp.statusCode != 200) {
      throw HttpException('Zynk Backend retornou HTTP ${resp.statusCode}');
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawTracks = (decoded['tracks'] as List<dynamic>?) ?? [];
    final rawArtists = (decoded['artists'] as List<dynamic>?) ?? [];
    final rawTopArtist = decoded['topArtist'] as Map<String, dynamic>?;
    final rawTopArtistTracks =
        (decoded['topArtistTracks'] as List<dynamic>?) ?? [];
    final rawErrors = (decoded['errors'] as List<dynamic>?) ?? [];

    return BackendSearchResponse(
      tracks: rawTracks
          .map((e) => _parseTrack(e as Map<String, dynamic>))
          .where((t) => t.id.isNotEmpty)
          .toList(),
      artists: rawArtists
          .map((e) => ArtistProfile.fromMap(e as Map<String, dynamic>))
          .where((a) => a.id.isNotEmpty)
          .toList(),
      topArtist:
          rawTopArtist != null ? ArtistProfile.fromMap(rawTopArtist) : null,
      topArtistTracks: rawTopArtistTracks
          .map((e) => _parseTrack(e as Map<String, dynamic>))
          .where((t) => t.id.isNotEmpty)
          .toList(),
      errors: rawErrors.map((e) => e.toString()).toList(),
    );
  }

  Future<ArtistDetailResponse> fetchArtistDetail({
    required String baseUrl,
    required String artistId,
  }) async {
    final resp = await http
        .get(Uri.parse('$baseUrl/api/artist/$artistId'))
        .timeout(const Duration(seconds: 22));
    if (resp.statusCode != 200) return const ArtistDetailResponse();
    return _parseArtistDetail(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<ArtistDetailResponse> fetchArtistByName({
    required String baseUrl,
    required String artistName,
  }) async {
    final uri = Uri.parse('$baseUrl/api/artist-by-name').replace(
      queryParameters: {'name': artistName.trim()},
    );
    final resp = await http.get(uri).timeout(const Duration(seconds: 22));
    if (resp.statusCode != 200) return const ArtistDetailResponse();
    return _parseArtistDetail(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  ArtistDetailResponse _parseArtistDetail(Map<String, dynamic> decoded) {
    final rawArtist = decoded['artist'] as Map<String, dynamic>?;
    final rawTracks = (decoded['topTracks'] as List<dynamic>?) ?? [];
    final rawAlbums = (decoded['albums'] as List<dynamic>?) ?? [];
    final rawRelated = (decoded['relatedArtists'] as List<dynamic>?) ?? [];
    return ArtistDetailResponse(
      artist: rawArtist != null ? ArtistProfile.fromMap(rawArtist) : null,
      topTracks: rawTracks
          .map((e) => _parseTrack(e as Map<String, dynamic>))
          .where((t) => t.id.isNotEmpty)
          .toList(),
      albums: rawAlbums
          .map((e) => ArtistAlbum.fromMap(e as Map<String, dynamic>))
          .where((a) => a.id.isNotEmpty)
          .toList(),
      relatedArtists: rawRelated
          .map((e) => ArtistProfile.fromMap(e as Map<String, dynamic>))
          .where((a) => a.id.isNotEmpty)
          .toList(),
    );
  }

  Future<List<ArtistProfile>> fetchFeaturedArtists(String baseUrl) async {
    try {
      final resp = await http
          .get(Uri.parse('$baseUrl/api/featured-artists'))
          .timeout(const Duration(seconds: 25));
      if (resp.statusCode != 200) return const [];
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final raw = (decoded['artists'] as List<dynamic>?) ?? [];
      return raw
          .map((e) => ArtistProfile.fromMap(e as Map<String, dynamic>))
          .where((a) => a.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<({ArtistProfile? artist, List<Track> topTracks})> fetchArtistTopTracks({
    required String baseUrl,
    required String artistId,
  }) async {
    final detail =
        await fetchArtistDetail(baseUrl: baseUrl, artistId: artistId);
    return (artist: detail.artist, topTracks: detail.topTracks);
  }

  Future<List<Track>> fetchRadioTracks({
    required String baseUrl,
    required String artist,
    required String title,
    List<String> excludeIds = const [],
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/api/radio').replace(
        queryParameters: {
          'artist': artist,
          'title': title,
          if (excludeIds.isNotEmpty) 'exclude': excludeIds.join(','),
        },
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return const [];
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final rawTracks = (decoded['tracks'] as List<dynamic>?) ?? [];
      return rawTracks
          .map((e) => _parseTrack(e as Map<String, dynamic>))
          .where((t) => t.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<Track>> fetchTrending(String baseUrl) async {
    try {
      final resp = await http
          .get(Uri.parse('$baseUrl/api/trending'))
          .timeout(const Duration(seconds: 25));
      if (resp.statusCode != 200) return [];
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final rawTracks = (decoded['tracks'] as List<dynamic>?) ?? [];
      return rawTracks
          .map((e) => _parseTrack(e as Map<String, dynamic>))
          .where((t) => t.id.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<({List<ArtistProfile> artists, List<Track> tracks})> suggest({
    required String baseUrl,
    required String query,
  }) async {
    final q = query.trim();
    if (q.length < 2) {
      return (artists: const <ArtistProfile>[], tracks: const <Track>[]);
    }
    try {
      final uri = Uri.parse('$baseUrl/api/suggest').replace(
        queryParameters: {'q': q},
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 4));
      if (resp.statusCode != 200) {
        return (artists: const <ArtistProfile>[], tracks: const <Track>[]);
      }
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final rawArtists = (decoded['artists'] as List<dynamic>?) ?? [];
      final rawTracks = (decoded['tracks'] as List<dynamic>?) ?? [];
      return (
        artists: rawArtists
            .map((e) => ArtistProfile.fromMap(e as Map<String, dynamic>))
            .where((a) => a.id.isNotEmpty)
            .toList(),
        tracks: rawTracks
            .map((e) => _parseTrack(e as Map<String, dynamic>))
            .where((t) => t.id.isNotEmpty)
            .toList(),
      );
    } catch (_) {
      return (artists: const <ArtistProfile>[], tracks: const <Track>[]);
    }
  }

  Future<LyricsResult> fetchLyrics({
    required String baseUrl,
    required String title,
    required String artist,
    String album = '',
    int durationSec = 0,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/api/lyrics').replace(
        queryParameters: {
          'title': title,
          'artist': artist,
          if (album.isNotEmpty) 'album': album,
          if (durationSec > 0) 'durationSec': '$durationSec',
        },
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) return const LyricsResult(found: false);
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final rawSynced = (decoded['synced'] as List<dynamic>?) ?? [];
      return LyricsResult(
        found: decoded['found'] == true,
        synced: rawSynced
            .map((e) {
              final m = e as Map<String, dynamic>;
              return LyricsLine(
                timeMs: (m['timeMs'] as num?)?.toInt() ?? 0,
                text: (m['text'] as String?) ?? '',
              );
            })
            .where((l) => l.text.isNotEmpty)
            .toList(),
        plain: (decoded['plain'] as String?) ?? '',
        instrumental: decoded['instrumental'] == true,
      );
    } catch (_) {
      return const LyricsResult(found: false);
    }
  }

  Future<({String name, String description, MusicSource source, List<Track> tracks})>
      importPlaylistByUrl({
    required String baseUrl,
    required String playlistUrl,
    String? spotifyAccessToken,
  }) async {
    final uri = Uri.parse('$baseUrl/api/import-playlist').replace(
      queryParameters: {
        'url': playlistUrl.trim(),
        if (spotifyAccessToken != null && spotifyAccessToken.isNotEmpty)
          'spotifyToken': spotifyAccessToken,
      },
    );
    final resp = await http.get(uri).timeout(const Duration(seconds: 25));
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      throw Exception(
        (decoded['error'] as String?) ??
            'Erro ao importar playlist (HTTP ${resp.statusCode}).',
      );
    }
    final rawTracks = (decoded['tracks'] as List<dynamic>?) ?? [];
    return (
      name: (decoded['name'] as String?) ?? 'Playlist Importada',
      description: (decoded['description'] as String?) ?? '',
      source: MusicSource.fromString((decoded['source'] as String?) ?? 'youtube'),
      tracks: rawTracks
          .map((e) => _parseTrack(e as Map<String, dynamic>))
          .where((t) => t.id.isNotEmpty)
          .toList(),
    );
  }

  Future<({String name, String description, MusicSource source, List<Track> tracks})>
      importPlaylistFromTextList({
    required String baseUrl,
    required String name,
    required String text,
  }) async {
    final resp = await http
        .post(
          Uri.parse('$baseUrl/api/import-text-list'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'name': name.trim(), 'text': text}),
        )
        .timeout(const Duration(seconds: 30));
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      throw Exception(
        (decoded['error'] as String?) ??
            'Erro ao importar lista (HTTP ${resp.statusCode}).',
      );
    }
    final rawTracks = (decoded['tracks'] as List<dynamic>?) ?? [];
    return (
      name: (decoded['name'] as String?) ?? name.trim(),
      description: (decoded['description'] as String?) ?? '',
      source: MusicSource.fromString((decoded['source'] as String?) ?? 'catalog'),
      tracks: rawTracks
          .map((e) => _parseTrack(e as Map<String, dynamic>))
          .where((t) => t.id.isNotEmpty)
          .toList(),
    );
  }

  Future<String?> fetchOfficialPreviewUrl({
    required String baseUrl,
    required String title,
    required String artist,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/api/preview').replace(
        queryParameters: {'title': title, 'artist': artist},
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return null;
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final preview = decoded['previewUrl'] as String?;
      return (preview != null && preview.startsWith('http')) ? preview : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> resolveYouTubeCandidates({
    required String baseUrl,
    required String title,
    required String artist,
    String album = '',
    int durationMs = 0,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/api/resolve-youtube').replace(
        queryParameters: {
          'title': title,
          'artist': artist,
          if (album.trim().isNotEmpty) 'album': album.trim(),
          if (durationMs > 0) 'durationMs': '$durationMs',
        },
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 28));
      if (resp.statusCode != 200) return const [];
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final candidates = (decoded['candidates'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList();
      if (candidates != null && candidates.isNotEmpty) return candidates;
      final single = decoded['videoId'] as String?;
      return single != null && single.isNotEmpty ? [single] : const [];
    } catch (_) {
      return const [];
    }
  }

  // ZYNK-GUARD: NÃO REMOVER. Rota B — token single-use pro stream de áudio.
  // ZYNK-GUARD: NÃO REMOVER. Timeout alto porque o Render free hiberna.
  Future<String?> issueStreamToken({
    required String baseUrl,
    required String videoId,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/api/stream-token').replace(
        queryParameters: {'videoId': videoId},
      );
      // MUDANÇA AQUI: de 6 para 60
      final resp = await http.get(uri).timeout(const Duration(seconds: 60));
      if (resp.statusCode != 200) return null;
      final d = jsonDecode(resp.body) as Map<String, dynamic>;
      return d['token'] as String?;
    } catch (_) {
      return null;
    }
  }

// ZYNK-GUARD: NÃO REMOVER. Catálogo Spotify (metadata, sem Premium).
// ZYNK-LOCK: áudio continua vindo do YouTube via resolveYouTubeCandidates.
Future<List<Track>> searchSpotifyCatalog({
  required String baseUrl,
  required String query,
}) async {
  try {
    final uri = Uri.parse('$baseUrl/api/spotify/search').replace(
      queryParameters: {'q': query},
    );
    final resp = await http.get(uri).timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) return const [];
    final d = jsonDecode(resp.body) as Map<String, dynamic>;
    final raw = (d['tracks'] as List<dynamic>?) ?? [];
    return raw
        .map((e) => _parseTrack(e as Map<String, dynamic>))
        .where((t) => t.id.isNotEmpty)
        .toList();
  } catch (_) {
    return const [];
  }
}

  String embedUrlForVideo(
    String baseUrl,
    String videoId, {
    List<String> candidates = const [],
    int generation = 1,
  }) {
    final extras = candidates.where((id) => id != videoId).toList();
    final params = <String, String>{
      'gen': '$generation',
      if (extras.isNotEmpty) 'candidates': extras.join(','),
    };
    return Uri.parse('$baseUrl/embed/youtube/$videoId')
        .replace(queryParameters: params)
        .toString();
  }
}

final zynkBackendServiceProvider = Provider<ZynkBackendService>(
  (ref) => ZynkBackendService(),
);

final trendingTracksProvider = FutureProvider<List<Track>>((ref) async {
  final baseUrl = ref.watch(backendUrlProvider);
  return ref.read(zynkBackendServiceProvider).fetchTrending(baseUrl);
});

final featuredArtistsProvider = FutureProvider<List<ArtistProfile>>((ref) async {
  final baseUrl = ref.watch(backendUrlProvider);
  return ref.read(zynkBackendServiceProvider).fetchFeaturedArtists(baseUrl);
});

final backendHealthProvider = FutureProvider<bool>((ref) async {
  final baseUrl = ref.watch(backendUrlProvider);
  return ref.read(zynkBackendServiceProvider).checkHealth(baseUrl);
});

final appVersionProvider = FutureProvider<AppVersionInfo?>((ref) async {
  final baseUrl = ref.watch(backendUrlProvider);
  return ref.read(zynkBackendServiceProvider).fetchAppVersion(baseUrl);
});
