import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/models/music_source.dart';
import '../../../core/models/track.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../auth/controller/auth_controller.dart';

class CollabPlaylist {
  const CollabPlaylist({
    required this.code,
    required this.name,
    this.description = '',
    required this.ownerId,
    required this.ownerName,
    this.coverImageUrl,
    this.memberIds = const [],
    this.tracks = const [],
    this.updatedAt,
  });

  final String code;
  final String name;
  final String description;
  final String ownerId;
  final String ownerName;
  final String? coverImageUrl;
  final List<String> memberIds;
  final List<Track> tracks;
  final String? updatedAt;

  factory CollabPlaylist.fromJson(Map<String, dynamic> map) {
    final rawMembers = (map['memberIds'] as List<dynamic>?) ?? const [];
    final rawTracks = (map['tracks'] as List<dynamic>?) ?? const [];
    return CollabPlaylist(
      code: (map['code'] ?? '').toString(),
      name: (map['name'] as String?) ?? 'Playlist Colaborativa',
      description: (map['description'] as String?) ?? '',
      ownerId: (map['ownerId'] ?? '').toString(),
      ownerName: (map['ownerName'] as String?) ?? 'Criador',
      coverImageUrl: map['coverImageUrl'] as String?,
      memberIds: rawMembers.map((e) => e.toString()).toList(),
      tracks: rawTracks
          .whereType<Map<String, dynamic>>()
          .map(
            (m) => Track(
              id: (m['id'] ?? '').toString(),
              title: (m['title'] as String?) ?? 'Sem título',
              artist: (m['artist'] as String?) ?? 'Artista',
              album: (m['album'] as String?) ?? 'Single',
              durationMs: (m['durationMs'] as num?)?.toInt() ?? 180000,
              source: MusicSource.fromString(
                (m['source'] as String?) ?? 'catalog',
              ),
              sourceUri: (m['sourceUri'] as String?) ?? '',
              artworkUrl: m['artworkUrl'] as String?,
              accentColorValue:
                  (m['accentColorValue'] as num?)?.toInt() ?? 0xFF00E5FF,
              addedAt: DateTime.now(),
            ),
          )
          .toList(),
      updatedAt: map['updatedAt'] as String?,
    );
  }
}

class CollabPlaylistState {
  const CollabPlaylistState({
    this.playlists = const [],
    this.isLoading = false,
  });

  final List<CollabPlaylist> playlists;
  final bool isLoading;

  CollabPlaylistState copyWith({
    List<CollabPlaylist>? playlists,
    bool? isLoading,
  }) {
    return CollabPlaylistState(
      playlists: playlists ?? this.playlists,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class CollabPlaylistController extends Notifier<CollabPlaylistState> {
  @override
  CollabPlaylistState build() {
    Future.microtask(refresh);
    return const CollabPlaylistState();
  }

  Map<String, dynamic> _trackToJson(Track t) => {
        'id': t.id,
        'title': t.title,
        'artist': t.artist,
        'album': t.album,
        'durationMs': t.durationMs,
        'source': t.source.name,
        'sourceUri': t.sourceUri,
        'artworkUrl': t.artworkUrl,
        'accentColorValue': t.accentColorValue,
      };

  Future<void> refresh() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) {
      state = const CollabPlaylistState();
      return;
    }
    state = state.copyWith(isLoading: true);
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final uri = Uri.parse('$baseUrl/api/collab-playlists').replace(
        queryParameters: {'userId': user.id},
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final list = ((data['playlists'] as List<dynamic>?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CollabPlaylist.fromJson)
            .toList();
        state = state.copyWith(playlists: list, isLoading: false);
        return;
      }
    } catch (_) {}
    state = state.copyWith(isLoading: false);
  }

  Future<Map<String, dynamic>> _encodeCoverPayload(String? coverSource) async {
    final raw = (coverSource ?? '').trim();
    if (raw.isEmpty) return {};
    if (raw.startsWith('http://') ||
        raw.startsWith('https://') ||
        raw.startsWith('data:image/')) {
      return {'coverImageUrl': raw};
    }
    try {
      final f = File(raw);
      if (await f.exists()) {
        final bytes = await f.readAsBytes();
        if (bytes.isNotEmpty && bytes.length <= 4 * 1024 * 1024) {
          final ext = raw.split('.').last.toLowerCase();
          return {
            'coverImageBase64': base64Encode(bytes),
            'coverExt': ext.isNotEmpty ? ext : 'jpg',
          };
        }
      }
    } catch (_) {}
    return {};
  }

  Future<CollabPlaylist?> create({
    required String name,
    String description = '',
    String? coverImageUrl,
    List<Track> initialTracks = const [],
  }) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return null;
    final baseUrl = ref.read(backendUrlProvider);
    final coverPayload = await _encodeCoverPayload(coverImageUrl);
    final resp = await http
        .post(
          Uri.parse('$baseUrl/api/collab-playlists/create'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'ownerId': user.id,
            'ownerName': user.displayName,
            'name': name.trim(),
            'description': description.trim(),
            ...coverPayload,
            'tracks': initialTracks.map(_trackToJson).toList(),
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final pl = CollabPlaylist.fromJson(
        data['playlist'] as Map<String, dynamic>,
      );
      state = state.copyWith(playlists: [pl, ...state.playlists]);
      return pl;
    }
    return null;
  }

  Future<CollabPlaylist?> updateMeta(
    String code, {
    String? name,
    String? description,
    String? coverImageUrl,
    bool clearCover = false,
  }) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return null;
    final baseUrl = ref.read(backendUrlProvider);
    final coverPayload =
        clearCover ? {'clearCover': true} : await _encodeCoverPayload(coverImageUrl);
    final resp = await http
        .post(
          Uri.parse('$baseUrl/api/collab-playlists/${Uri.encodeComponent(code)}/meta'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'userId': user.id,
            if (name != null) 'name': name.trim(),
            if (description != null) 'description': description.trim(),
            ...coverPayload,
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final updated = CollabPlaylist.fromJson(
        data['playlist'] as Map<String, dynamic>,
      );
      state = state.copyWith(
        playlists: state.playlists
            .map((p) => p.code == updated.code ? updated : p)
            .toList(),
      );
      return updated;
    }
    return null;
  }

  Future<CollabPlaylist?> join(String rawCode) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return null;
    final trimmed = rawCode.trim().toUpperCase();
    final code = trimmed.startsWith('COLLAB-') ? trimmed : 'COLLAB-$trimmed';
    final baseUrl = ref.read(backendUrlProvider);
    final resp = await http
        .post(
          Uri.parse('$baseUrl/api/collab-playlists/${Uri.encodeComponent(code)}/join'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'userId': user.id,
            'userName': user.displayName,
          }),
        )
        .timeout(const Duration(seconds: 15));
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      throw Exception(data['error'] ?? 'Playlist colaborativa não encontrada.');
    }
    final pl = CollabPlaylist.fromJson(
      data['playlist'] as Map<String, dynamic>,
    );
    final others = state.playlists.where((p) => p.code != pl.code).toList();
    state = state.copyWith(playlists: [pl, ...others]);
    return pl;
  }

  Future<bool> addTrack(String code, Track track) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return false;
    final baseUrl = ref.read(backendUrlProvider);
    final resp = await http
        .post(
          Uri.parse('$baseUrl/api/collab-playlists/${Uri.encodeComponent(code)}/tracks'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'userId': user.id,
            'action': 'add',
            'track': _trackToJson(track),
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final updated = CollabPlaylist.fromJson(
        data['playlist'] as Map<String, dynamic>,
      );
      state = state.copyWith(
        playlists: state.playlists
            .map((p) => p.code == updated.code ? updated : p)
            .toList(),
      );
      return true;
    }
    return false;
  }

  Future<void> removeTrack(String code, String trackId) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final baseUrl = ref.read(backendUrlProvider);
    final resp = await http
        .post(
          Uri.parse('$baseUrl/api/collab-playlists/${Uri.encodeComponent(code)}/tracks'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'userId': user.id,
            'action': 'remove',
            'trackId': trackId,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final updated = CollabPlaylist.fromJson(
        data['playlist'] as Map<String, dynamic>,
      );
      state = state.copyWith(
        playlists: state.playlists
            .map((p) => p.code == updated.code ? updated : p)
            .toList(),
      );
    }
  }

  Future<void> leaveOrDelete(String code) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final baseUrl = ref.read(backendUrlProvider);
    try {
      final uri = Uri.parse(
        '$baseUrl/api/collab-playlists/${Uri.encodeComponent(code)}',
      ).replace(queryParameters: {'userId': user.id});
      await http.delete(uri).timeout(const Duration(seconds: 12));
    } catch (_) {}
    state = state.copyWith(
      playlists: state.playlists.where((p) => p.code != code).toList(),
    );
  }
}

final collabPlaylistProvider =
    NotifierProvider<CollabPlaylistController, CollabPlaylistState>(
  CollabPlaylistController.new,
);
