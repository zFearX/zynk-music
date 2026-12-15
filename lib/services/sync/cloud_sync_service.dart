import 'dart:async';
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
  const CloudSyncState({
    this.lastSyncedAt,
    this.isSyncing = false,
    this.lastError,
  });

  final DateTime? lastSyncedAt;
  final bool isSyncing;
  final String? lastError;

  CloudSyncState copyWith({
    DateTime? lastSyncedAt,
    bool? isSyncing,
    String? lastError,
    bool clearError = false,
  }) {
    return CloudSyncState(
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      isSyncing: isSyncing ?? this.isSyncing,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Automatic, zero-config multi-device cloud sync tied to the signed-in Google
/// account (PC <-> Phone <-> Other Phone).
class CloudSyncNotifier extends Notifier<CloudSyncState> {
  static const _kLastSync = 'zynk_cloud_last_sync_v2';
  static const _kLastCloudUpdatedPrefix = 'zynk_cloud_updated_at_';

  Timer? _uploadDebounce;
  bool _inFlight = false;

  @override
  CloudSyncState build() {
    ref.onDispose(() {
      _uploadDebounce?.cancel();
    });
    _restore();
    return const CloudSyncState();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final lastMs = prefs.getInt(_kLastSync);
    if (lastMs != null) {
      state = state.copyWith(
        lastSyncedAt: DateTime.fromMillisecondsSinceEpoch(lastMs),
      );
    }
  }

  /// Debounced automatic upload called after any library/playlist/like change.
  void scheduleAutoUpload(UserProfile? user) {
    if (user == null || !user.canSyncCloud) return;
    _uploadDebounce?.cancel();
    _uploadDebounce = Timer(const Duration(milliseconds: 2200), () {
      unawaited(_silentUpload(user));
    });
  }

  Future<void> _silentUpload(UserProfile user) async {
    if (_inFlight || !user.canSyncCloud) return;
    try {
      await uploadBackup(user);
    } catch (_) {
      // Silent retry on next mutation or resume
    }
  }

  /// Runs automatically on sign-in or app launch: merges cloud library into
  /// local SQLite and seeds the cloud if this is the user's first device.
  /// Returns `true` if local database was updated from cloud.
  Future<bool> syncOnStart(
    UserProfile user, {
    bool isFreshLogin = false,
  }) async {
    if (!user.canSyncCloud || _inFlight) return false;
    _inFlight = true;
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final uri = Uri.parse('$baseUrl/api/sync/restore').replace(
        queryParameters: {'userKey': user.id},
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 20));

      if (resp.statusCode == 404) {
        // First time this Google account syncs: upload existing local library!
        final db = ZynkDatabase.instance;
        final localTracks = await db.getAllTracks();
        final localPlaylists = await db.getAllPlaylists();
        _inFlight = false;
        if (localTracks.isNotEmpty || localPlaylists.isNotEmpty) {
          await uploadBackup(user);
        } else {
          state = state.copyWith(isSyncing: false);
        }
        return false;
      }

      if (resp.statusCode != 200) {
        state = state.copyWith(isSyncing: false);
        return false;
      }

      final body = _tryDecode(resp.body);
      final cloudUpdatedAt = (body['updatedAt'] as String?) ?? '';
      final prefs = await SharedPreferences.getInstance();
      final knownKey = '$_kLastCloudUpdatedPrefix${user.id}';
      final lastKnown = prefs.getString(knownKey) ?? '';

      if (!isFreshLogin &&
          cloudUpdatedAt.isNotEmpty &&
          cloudUpdatedAt == lastKnown) {
        state = state.copyWith(isSyncing: false);
        return false;
      }

      final db = ZynkDatabase.instance;
      final localPlaylistsBefore = await db.getAllPlaylists();
      final cloudPlaylistIds = await _applyCloudSnapshot(
        body,
        pruneDeletedPlaylists: !isFreshLogin && lastKnown.isNotEmpty,
      );

      final now = DateTime.now();
      await prefs.setInt(_kLastSync, now.millisecondsSinceEpoch);
      if (cloudUpdatedAt.isNotEmpty) {
        await prefs.setString(knownKey, cloudUpdatedAt);
      }

      state = state.copyWith(
        lastSyncedAt: now,
        isSyncing: false,
        clearError: true,
      );

      // If fresh login on a device that already had local playlists not in cloud,
      // push the merged library back so all other devices get them too!
      if (isFreshLogin &&
          localPlaylistsBefore.any((p) => !cloudPlaylistIds.contains(p.id))) {
        _inFlight = false;
        unawaited(_silentUpload(user));
      }
      return true;
    } catch (_) {
      state = state.copyWith(isSyncing: false);
      return false;
    } finally {
      _inFlight = false;
    }
  }

  /// Lightweight periodic / resume check: pulls only if another device saved
  /// a newer snapshot to the cloud.
  Future<bool> pullIfNewer(UserProfile? user) async {
    if (user == null || !user.canSyncCloud || _inFlight) return false;
    if (_uploadDebounce?.isActive == true) return false;
    return syncOnStart(user, isFreshLogin: false);
  }

  Future<({int tracks, int playlists, int events})> uploadBackup(
    UserProfile user,
  ) async {
    if (!user.canSyncCloud) {
      throw Exception(
        'Entre com sua conta Google para salvar sua biblioteca na nuvem.',
      );
    }

    _inFlight = true;
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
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

      final body = _tryDecode(resp.body);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException(
          (body['error'] as String?) ??
              'Não foi possível salvar na nuvem agora (HTTP ${resp.statusCode}).',
        );
      }

      final now = DateTime.now();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kLastSync, now.millisecondsSinceEpoch);
      final updatedAt = (body['updatedAt'] as String?) ?? '';
      if (updatedAt.isNotEmpty) {
        await prefs.setString('$_kLastCloudUpdatedPrefix${user.id}', updatedAt);
      }
      state = state.copyWith(
        lastSyncedAt: now,
        isSyncing: false,
        clearError: true,
      );

      return (
        tracks: tracks.length,
        playlists: playlists.length,
        events: events.length,
      );
    } catch (e) {
      state = state.copyWith(isSyncing: false, lastError: e.toString());
      rethrow;
    } finally {
      _inFlight = false;
    }
  }

  Future<({int tracks, int playlists, int events})> restoreBackup(
    UserProfile user,
  ) async {
    if (!user.canSyncCloud) {
      throw Exception(
        'Entre com sua conta Google para restaurar sua biblioteca da nuvem.',
      );
    }

    _inFlight = true;
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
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
      await _applyCloudSnapshot(body, pruneDeletedPlaylists: false);

      final now = DateTime.now();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kLastSync, now.millisecondsSinceEpoch);
      final updatedAt = (body['updatedAt'] as String?) ?? '';
      if (updatedAt.isNotEmpty) {
        await prefs.setString('$_kLastCloudUpdatedPrefix${user.id}', updatedAt);
      }
      state = state.copyWith(
        lastSyncedAt: now,
        isSyncing: false,
        clearError: true,
      );

      return (
        tracks: rawTracks.length,
        playlists: rawPlaylists.length,
        events: rawEvents.length,
      );
    } catch (e) {
      state = state.copyWith(isSyncing: false, lastError: e.toString());
      rethrow;
    } finally {
      _inFlight = false;
    }
  }

  Future<Set<String>> _applyCloudSnapshot(
    Map<String, dynamic> body, {
    required bool pruneDeletedPlaylists,
  }) async {
    final rawTracks = (body['tracks'] as List<dynamic>?) ?? [];
    final rawPlaylists = (body['playlists'] as List<dynamic>?) ?? [];
    final rawEvents = (body['playEvents'] as List<dynamic>?) ?? [];

    final db = ZynkDatabase.instance;

    final tracks = rawTracks
        .map((e) => Track.fromDbMap((e as Map<String, dynamic>).cast()))
        .toList();
    if (tracks.isNotEmpty) {
      await db.upsertTracks(tracks);
    }

    final cloudPlaylistIds = <String>{};
    for (var i = 0; i < rawPlaylists.length; i++) {
      final m = rawPlaylists[i] as Map<String, dynamic>;
      final ids = ((m['track_ids'] as List<dynamic>?) ?? [])
          .map((x) => x.toString())
          .toList();
      final pl = PlaylistModel.fromDbMap(
        m.cast(),
        ids,
        fallbackSortOrder: i,
      );
      cloudPlaylistIds.add(pl.id);
      await db.savePlaylist(pl);
    }

    if (pruneDeletedPlaylists) {
      final localPlaylists = await db.getAllPlaylists();
      for (final localPl in localPlaylists) {
        if (!cloudPlaylistIds.contains(localPl.id)) {
          await db.deletePlaylist(localPl.id);
        }
      }
    }

    if (rawEvents.isNotEmpty) {
      await db.clearPlayEvents();
      for (final rawEv in rawEvents) {
        final m = Map<String, Object?>.from(rawEv as Map<String, dynamic>);
        m.remove('id');
        await db.insertPlayEvent(PlayEvent.fromDbMap(m));
      }
    }

    return cloudPlaylistIds;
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
