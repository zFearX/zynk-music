import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/zynk_database.dart';
import '../../core/models/play_event.dart';
import '../../core/models/playlist.dart';
import '../../core/models/track.dart';
import '../../core/models/user_profile.dart';
import '../sources/zynk_backend_service.dart';

class CloudSyncState {
  const CloudSyncState({this.lastSyncedAt});

  final DateTime? lastSyncedAt;

  CloudSyncState copyWith({DateTime? lastSyncedAt}) {
    return CloudSyncState(lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt);
  }
}

/// Zero-config cloud backup/restore tied automatically to the signed-in
/// Google or Phone account via Zynk Music's backend.
class CloudSyncNotifier extends Notifier<CloudSyncState> {
  static const _kLastSync = 'zynk_cloud_last_sync_v2';

  @override
  CloudSyncState build() {
    _restore();
    return const CloudSyncState();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final lastMs = prefs.getInt(_kLastSync);
    if (lastMs != null) {
      state = CloudSyncState(
        lastSyncedAt: DateTime.fromMillisecondsSinceEpoch(lastMs),
      );
    }
  }

  Future<({int tracks, int playlists, int events})> uploadBackup(
    UserProfile user,
  ) async {
    if (!user.canSyncCloud) {
      throw Exception(
        'Entre com sua conta Google ou Telefone para salvar sua biblioteca na nuvem.',
      );
    }

    final baseUrl = ref.read(backendUrlProvider);
    final db = ZynkDatabase.instance;
    final tracks = await db.getAllTracks();
    final playlists = await db.getAllPlaylists();
    final events = await db.getPlayEvents();

    final resp = await http
        .post(
          Uri.parse('$baseUrl/api/sync/backup'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'userKey': user.id,
            'displayName': user.displayName,
            'tracks': tracks.map((t) => t.toDbMap()).toList(),
            'playlists': playlists
                .map((p) => {...p.toDbMap(), 'track_ids': p.trackIds})
                .toList(),
            'playEvents': events.take(500).map((e) => e.toDbMap()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 20));

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      final body = _tryDecode(resp.body);
      throw HttpException(
        (body['error'] as String?) ??
            'Não foi possível salvar na nuvem agora (HTTP ${resp.statusCode}).',
      );
    }

    final now = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kLastSync, now.millisecondsSinceEpoch);
    state = state.copyWith(lastSyncedAt: now);

    return (
      tracks: tracks.length,
      playlists: playlists.length,
      events: events.length,
    );
  }

  Future<({int tracks, int playlists, int events})> restoreBackup(
    UserProfile user,
  ) async {
    if (!user.canSyncCloud) {
      throw Exception(
        'Entre com sua conta Google ou Telefone para restaurar sua biblioteca da nuvem.',
      );
    }

    final baseUrl = ref.read(backendUrlProvider);
    final uri = Uri.parse('$baseUrl/api/sync/restore').replace(
      queryParameters: {'userKey': user.id},
    );

    final resp = await http.get(uri).timeout(const Duration(seconds: 20));
    final body = _tryDecode(resp.body);
    if (resp.statusCode != 200) {
      throw Exception(
        (body['error'] as String?) ??
            'Nenhum backup encontrado na nuvem para sua conta.',
      );
    }

    final rawTracks = (body['tracks'] as List<dynamic>?) ?? [];
    final rawPlaylists = (body['playlists'] as List<dynamic>?) ?? [];
    final rawEvents = (body['playEvents'] as List<dynamic>?) ?? [];

    final db = ZynkDatabase.instance;

    final tracks = rawTracks
        .map((e) => Track.fromDbMap((e as Map<String, dynamic>).cast()))
        .toList();
    await db.upsertTracks(tracks);

    var restoredPlaylists = 0;
    for (final rawPl in rawPlaylists) {
      final m = rawPl as Map<String, dynamic>;
      final ids = ((m['track_ids'] as List<dynamic>?) ?? [])
          .map((x) => x.toString())
          .toList();
      final pl = PlaylistModel.fromDbMap(m.cast(), ids);
      await db.savePlaylist(pl);
      restoredPlaylists++;
    }

    var restoredEvents = 0;
    if (rawEvents.isNotEmpty) {
      await db.clearPlayEvents();
      for (final rawEv in rawEvents) {
        final m = Map<String, Object?>.from(rawEv as Map<String, dynamic>);
        m.remove('id');
        await db.insertPlayEvent(PlayEvent.fromDbMap(m));
        restoredEvents++;
      }
    }

    final now = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kLastSync, now.millisecondsSinceEpoch);
    state = state.copyWith(lastSyncedAt: now);

    return (
      tracks: tracks.length,
      playlists: restoredPlaylists,
      events: restoredEvents,
    );
  }

  Map<String, dynamic> _tryDecode(String raw) {
    try {
      final parsed = jsonDecode(raw);
      if (parsed is Map<String, dynamic>) return parsed;
    } catch (_) {}
    return const {};
  }
}

final cloudSyncProvider =
    NotifierProvider<CloudSyncNotifier, CloudSyncState>(CloudSyncNotifier.new);
