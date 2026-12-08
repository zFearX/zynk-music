import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/models/music_source.dart';
import '../../../core/models/track.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../player/controller/player_controller.dart';

class JamState {
  const JamState({
    this.roomCode,
    this.hostName = '',
    this.userName = '',
    this.isHost = false,
    this.members = const [],
    this.sharedQueue = const [],
    this.isLoading = false,
    this.error,
  });

  final String? roomCode;
  final String hostName;
  final String userName;
  final bool isHost;
  final List<String> members;
  final List<Track> sharedQueue;
  final bool isLoading;
  final String? error;

  bool get isInRoom => roomCode != null && roomCode!.isNotEmpty;

  JamState copyWith({
    String? roomCode,
    bool clearRoom = false,
    String? hostName,
    String? userName,
    bool? isHost,
    List<String>? members,
    List<Track>? sharedQueue,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return JamState(
      roomCode: clearRoom ? null : (roomCode ?? this.roomCode),
      hostName: clearRoom ? '' : (hostName ?? this.hostName),
      userName: clearRoom ? '' : (userName ?? this.userName),
      isHost: clearRoom ? false : (isHost ?? this.isHost),
      members: clearRoom ? const [] : (members ?? this.members),
      sharedQueue: clearRoom ? const [] : (sharedQueue ?? this.sharedQueue),
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class JamController extends Notifier<JamState> {
  Timer? _syncTimer;
  int _lastAppliedSharedQueueCount = 0;
  String? _lastSyncedTrackId;

  @override
  JamState build() {
    ref.onDispose(() {
      _syncTimer?.cancel();
    });
    return const JamState();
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

  Track _trackFromJson(Map<String, dynamic> m) => Track(
        id: (m['id'] as String?) ?? '',
        title: (m['title'] as String?) ?? 'Sem título',
        artist: (m['artist'] as String?) ?? 'Artista',
        album: (m['album'] as String?) ?? 'Single',
        durationMs: (m['durationMs'] as num?)?.toInt() ?? 180000,
        source: MusicSource.fromString((m['source'] as String?) ?? 'catalog'),
        sourceUri: (m['sourceUri'] as String?) ?? '',
        artworkUrl: m['artworkUrl'] as String?,
        accentColorValue: (m['accentColorValue'] as num?)?.toInt() ?? 0xFF9D6BFF,
        addedAt: DateTime.now(),
      );

  Future<bool> createRoom(String hostName) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final player = ref.read(playerControllerProvider);
      final resp = await http
          .post(
            Uri.parse('$baseUrl/api/jam/create'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'hostName': hostName.trim().isEmpty ? 'Você' : hostName.trim(),
              if (player.currentTrack != null)
                'currentTrack': _trackToJson(player.currentTrack!),
              'isPlaying': player.isPlaying,
              'positionMs': player.position.inMilliseconds,
            }),
          )
          .timeout(const Duration(seconds: 6));

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      if (resp.statusCode != 200) {
        throw Exception(data['error'] ?? 'Erro ao criar sala Jam.');
      }

      _lastAppliedSharedQueueCount = 0;
      state = JamState(
        roomCode: data['code'] as String,
        hostName: data['hostName'] as String,
        userName: data['hostName'] as String,
        isHost: true,
        members: (data['members'] as List<dynamic>).cast<String>(),
      );
      _startSyncLoop();
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString().replaceFirst('Exception: ', ''),
      );
      return false;
    }
  }

  Future<bool> joinRoom({
    required String code,
    required String userName,
  }) async {
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      state = state.copyWith(error: 'Digite o código da sala (ex: ZYNK-1234).');
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final cleanUser = userName.trim().isEmpty ? 'Convidado' : userName.trim();
      final resp = await http
          .post(
            Uri.parse('$baseUrl/api/jam/$cleanCode/join'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'userName': cleanUser}),
          )
          .timeout(const Duration(seconds: 6));

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      if (resp.statusCode != 200) {
        throw Exception(data['error'] ?? 'Sala não encontrada.');
      }

      final queue = ((data['sharedQueue'] as List<dynamic>?) ?? [])
          .map((e) => _trackFromJson(e as Map<String, dynamic>))
          .toList();

      state = JamState(
        roomCode: data['code'] as String,
        hostName: data['hostName'] as String,
        userName: cleanUser,
        isHost: false,
        members: (data['members'] as List<dynamic>).cast<String>(),
        sharedQueue: queue,
      );

      await _applyRemoteHostState(data);
      _startSyncLoop();
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString().replaceFirst('Exception: ', ''),
      );
      return false;
    }
  }

  Future<void> addTrackToRoomQueue(Track track) async {
    if (!state.isInRoom) return;
    final baseUrl = ref.read(backendUrlProvider);
    try {
      final resp = await http.post(
        Uri.parse('$baseUrl/api/jam/${state.roomCode}/queue'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'track': _trackToJson(track)}),
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final queue = ((data['sharedQueue'] as List<dynamic>?) ?? [])
            .map((e) => _trackFromJson(e as Map<String, dynamic>))
            .toList();
        state = state.copyWith(sharedQueue: queue);
      }
    } catch (_) {}
  }

  Future<void> leaveRoom() async {
    _syncTimer?.cancel();
    _syncTimer = null;
    final code = state.roomCode;
    final user = state.userName;
    state = const JamState();
    _lastSyncedTrackId = null;

    if (code != null && code.isNotEmpty) {
      final baseUrl = ref.read(backendUrlProvider);
      try {
        await http.post(
          Uri.parse('$baseUrl/api/jam/$code/leave'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'userName': user}),
        );
      } catch (_) {}
    }
  }

  void _startSyncLoop() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) {
      _tickSync();
    });
  }

  Future<void> _tickSync() async {
    if (!state.isInRoom) return;
    final baseUrl = ref.read(backendUrlProvider);
    final code = state.roomCode!;

    try {
      if (state.isHost) {
        final player = ref.read(playerControllerProvider);
        final resp = await http.post(
          Uri.parse('$baseUrl/api/jam/$code/state'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'currentTrack': player.currentTrack != null
                ? _trackToJson(player.currentTrack!)
                : null,
            'isPlaying': player.isPlaying,
            'positionMs': player.position.inMilliseconds,
          }),
        );
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final queue = ((data['sharedQueue'] as List<dynamic>?) ?? [])
              .map((e) => _trackFromJson(e as Map<String, dynamic>))
              .toList();
          // Pull any new songs added by friends directly into host's Play Next/Up Next queue!
          if (queue.length > _lastAppliedSharedQueueCount) {
            final newTracks = queue.sublist(_lastAppliedSharedQueueCount);
            final playerNotifier = ref.read(playerControllerProvider.notifier);
            for (final t in newTracks) {
              playerNotifier.addToQueue(t);
            }
            _lastAppliedSharedQueueCount = queue.length;
          }
          state = state.copyWith(
            members: (data['members'] as List<dynamic>).cast<String>(),
            sharedQueue: queue,
          );
        }
      } else {
        final resp = await http.get(Uri.parse('$baseUrl/api/jam/$code'));
        if (resp.statusCode == 404) {
          await leaveRoom();
          return;
        }
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final queue = ((data['sharedQueue'] as List<dynamic>?) ?? [])
              .map((e) => _trackFromJson(e as Map<String, dynamic>))
              .toList();
          state = state.copyWith(
            members: (data['members'] as List<dynamic>).cast<String>(),
            sharedQueue: queue,
          );
          await _applyRemoteHostState(data);
        }
      }
    } catch (_) {}
  }

  Future<void> _applyRemoteHostState(Map<String, dynamic> data) async {
    final rawTrack = data['currentTrack'] as Map<String, dynamic>?;
    if (rawTrack == null) return;

    final hostTrack = _trackFromJson(rawTrack);
    final hostPlaying = data['isPlaying'] == true;
    final hostPosMs = (data['positionMs'] as num?)?.toInt() ?? 0;
    final stateTs = (data['stateTimestampMs'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    final elapsedMs =
        hostPlaying ? (DateTime.now().millisecondsSinceEpoch - stateTs) : 0;
    final estimatedMs = (hostPosMs + elapsedMs).clamp(0, hostTrack.durationMs);

    final player = ref.read(playerControllerProvider);
    final notifier = ref.read(playerControllerProvider.notifier);

    if (_lastSyncedTrackId != hostTrack.id ||
        player.currentTrack?.id != hostTrack.id) {
      _lastSyncedTrackId = hostTrack.id;
      await notifier.playTrack(hostTrack);
      if (estimatedMs > 3000) {
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (state.isInRoom && !state.isHost) {
            notifier.seek(Duration(milliseconds: estimatedMs));
          }
        });
      }
      return;
    }

    // Sync play/pause & large position drift (> 4s) smoothly
    if (player.isPlaying != hostPlaying && !player.isResolvingYouTube) {
      await notifier.togglePlayPause();
    }
    final drift = (player.position.inMilliseconds - estimatedMs).abs();
    if (drift > 4500 && !player.isResolvingYouTube) {
      await notifier.seek(Duration(milliseconds: estimatedMs));
    }
  }
}

final jamControllerProvider =
    NotifierProvider<JamController, JamState>(JamController.new);
