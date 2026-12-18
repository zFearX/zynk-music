import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/models/music_source.dart';
import '../../../core/models/track.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../auth/controller/auth_controller.dart';
import '../../player/controller/player_controller.dart';

class JamMember {
  const JamMember({
    required this.id,
    required this.name,
    this.photoUrl,
    this.isHost = false,
  });

  final String id;
  final String name;
  final String? photoUrl;
  final bool isHost;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  factory JamMember.fromMap(Map<String, dynamic> map) {
    return JamMember(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] as String?) ?? 'Ouvinte',
      photoUrl: map['photoUrl'] as String?,
      isHost: map['isHost'] == true,
    );
  }
}

class JamState {
  const JamState({
    this.roomCode,
    this.memberId = '',
    this.hostName = '',
    this.userName = '',
    this.isHost = false,
    this.members = const [],
    this.sharedQueue = const [],
    this.isLoading = false,
    this.error,
  });

  final String? roomCode;
  final String memberId;
  final String hostName;
  final String userName;
  final bool isHost;
  final List<JamMember> members;
  final List<Track> sharedQueue;
  final bool isLoading;
  final String? error;

  bool get isInRoom => roomCode != null && roomCode!.isNotEmpty;

  JamState copyWith({
    String? roomCode,
    bool clearRoom = false,
    String? memberId,
    String? hostName,
    String? userName,
    bool? isHost,
    List<JamMember>? members,
    List<Track>? sharedQueue,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return JamState(
      roomCode: clearRoom ? null : (roomCode ?? this.roomCode),
      memberId: clearRoom ? '' : (memberId ?? this.memberId),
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
  DateTime? _lastSeekAt;
  bool _isSyncInFlight = false;
  int _consecutive404Count = 0;

  @override
  JamState build() {
    ref.onDispose(() {
      _syncTimer?.cancel();
    });
    return const JamState();
  }

  List<JamMember> _parseMembers(Map<String, dynamic> data) {
    final rawProfiles = data['memberProfiles'] as List<dynamic>?;
    if (rawProfiles != null) {
      return rawProfiles
          .whereType<Map<String, dynamic>>()
          .map(JamMember.fromMap)
          .toList();
    }
    final hostName = (data['hostName'] as String?) ?? '';
    final rawNames = (data['members'] as List<dynamic>?) ?? const [];
    return rawNames
        .map((n) {
          final name = n.toString();
          return JamMember(
            id: name,
            name: name,
            isHost: name == hostName,
          );
        })
        .toList();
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
      final user = ref.read(authControllerProvider).user;
      final cleanName = hostName.trim().isEmpty
          ? (user?.displayName ?? 'Você')
          : hostName.trim();
      final myId = (user?.id.isNotEmpty == true)
          ? user!.id
          : 'u_${DateTime.now().millisecondsSinceEpoch}';

      final resp = await http
          .post(
            Uri.parse('$baseUrl/api/jam/create'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'hostId': myId,
              'hostName': cleanName,
              'hostPhotoUrl': user?.photoUrl,
              if (player.currentTrack != null)
                'currentTrack': _trackToJson(player.currentTrack!),
              'isPlaying': player.isPlaying,
              'positionMs': player.position.inMilliseconds,
            }),
          )
          .timeout(const Duration(seconds: 20));

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      if (resp.statusCode != 200) {
        throw Exception(data['error'] ?? 'Erro ao criar sala Jam.');
      }

      _lastAppliedSharedQueueCount = 0;
      _consecutive404Count = 0;
      state = JamState(
        roomCode: data['code'] as String,
        memberId: myId,
        hostName: data['hostName'] as String,
        userName: cleanName,
        isHost: true,
        members: _parseMembers(data),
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
      state =
          state.copyWith(error: 'Digite o código da sala (ex: ZYNK-1234).');
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final user = ref.read(authControllerProvider).user;
      final cleanUser = userName.trim().isEmpty
          ? (user?.displayName ?? 'Convidado')
          : userName.trim();
      final myId = (user?.id.isNotEmpty == true)
          ? user!.id
          : 'u_${DateTime.now().millisecondsSinceEpoch}';

      final resp = await http
          .post(
            Uri.parse('$baseUrl/api/jam/$cleanCode/join'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'memberId': myId,
              'userName': cleanUser,
              'photoUrl': user?.photoUrl,
            }),
          )
          .timeout(const Duration(seconds: 20));

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      if (resp.statusCode != 200) {
        throw Exception(data['error'] ?? 'Sala não encontrada.');
      }

      final queue = ((data['sharedQueue'] as List<dynamic>?) ?? [])
          .map((e) => _trackFromJson(e as Map<String, dynamic>))
          .toList();

      _consecutive404Count = 0;
      state = JamState(
        roomCode: data['code'] as String,
        memberId: myId,
        hostName: data['hostName'] as String,
        userName: cleanUser,
        isHost: data['hostId'] == myId,
        members: _parseMembers(data),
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

  Future<bool> transferHost(String targetMemberId) async {
    if (!state.isInRoom || !state.isHost) return false;
    if (targetMemberId.isEmpty || targetMemberId == state.memberId) {
      return false;
    }
    final baseUrl = ref.read(backendUrlProvider);
    try {
      final resp = await http
          .post(
            Uri.parse('$baseUrl/api/jam/${state.roomCode}/transfer-host'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'memberId': state.memberId,
              'newHostId': targetMemberId,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        state = state.copyWith(
          hostName: (data['hostName'] as String?) ?? state.hostName,
          isHost: data['hostId'] == state.memberId,
          members: _parseMembers(data),
        );
        return true;
      }
    } catch (_) {}
    return false;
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
    final memberId = state.memberId;
    state = const JamState();
    _lastSyncedTrackId = null;
    _consecutive404Count = 0;
    _isSyncInFlight = false;

    if (code != null && code.isNotEmpty) {
      final baseUrl = ref.read(backendUrlProvider);
      try {
        await http.post(
          Uri.parse('$baseUrl/api/jam/$code/leave'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'memberId': memberId, 'userName': user}),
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
    if (!state.isInRoom || _isSyncInFlight) return;
    _isSyncInFlight = true;
    final baseUrl = ref.read(backendUrlProvider);
    final code = state.roomCode!;
    final user = ref.read(authControllerProvider).user;
    final myName = user?.displayName ?? state.userName;
    final myPhoto = user?.photoUrl;

    try {
      if (state.isHost) {
        final player = ref.read(playerControllerProvider);
        final resp = await http
            .post(
              Uri.parse('$baseUrl/api/jam/$code/state'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'memberId': state.memberId,
                'userName': myName,
                'photoUrl': myPhoto,
                'currentTrack': player.currentTrack != null
                    ? _trackToJson(player.currentTrack!)
                    : null,
                'isPlaying': player.isPlaying,
                'positionMs': player.position.inMilliseconds,
              }),
            )
            .timeout(const Duration(seconds: 10));
        if (resp.statusCode == 200) {
          _consecutive404Count = 0;
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final queue = ((data['sharedQueue'] as List<dynamic>?) ?? [])
              .map((e) => _trackFromJson(e as Map<String, dynamic>))
              .toList();
          if (queue.length > _lastAppliedSharedQueueCount) {
            final newTracks = queue.sublist(_lastAppliedSharedQueueCount);
            final playerNotifier = ref.read(playerControllerProvider.notifier);
            for (final t in newTracks) {
              playerNotifier.addToQueue(t);
            }
            _lastAppliedSharedQueueCount = queue.length;
          }
          state = state.copyWith(
            hostName: (data['hostName'] as String?) ?? state.hostName,
            userName: myName,
            isHost: data['hostId'] == state.memberId,
            members: _parseMembers(data),
            sharedQueue: queue,
          );
        } else if (resp.statusCode == 404) {
          final closed = _isExplicitlyClosed(resp.body);
          _consecutive404Count += 1;
          if (closed || _consecutive404Count >= 4) {
            await leaveRoom();
            return;
          }
        }
      } else {
        final resp = await http
            .post(
              Uri.parse('$baseUrl/api/jam/$code/sync'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'memberId': state.memberId,
                'userName': myName,
                'photoUrl': myPhoto,
              }),
            )
            .timeout(const Duration(seconds: 10));
        if (resp.statusCode == 404) {
          final closed = _isExplicitlyClosed(resp.body);
          _consecutive404Count += 1;
          if (closed || _consecutive404Count >= 4) {
            await leaveRoom();
            return;
          }
          return;
        }
        if (resp.statusCode == 200) {
          _consecutive404Count = 0;
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final queue = ((data['sharedQueue'] as List<dynamic>?) ?? [])
              .map((e) => _trackFromJson(e as Map<String, dynamic>))
              .toList();
          final promotedToHost = data['hostId'] == state.memberId;
          state = state.copyWith(
            hostName: (data['hostName'] as String?) ?? state.hostName,
            userName: myName,
            isHost: promotedToHost,
            members: _parseMembers(data),
            sharedQueue: queue,
          );
          if (!promotedToHost) {
            await _applyRemoteHostState(data);
          }
        }
      }
    } catch (_) {
      // Transient network errors / sleep wakeups should never kick the user out.
    } finally {
      _isSyncInFlight = false;
    }
  }

  bool _isExplicitlyClosed(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> && decoded['closed'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _applyRemoteHostState(Map<String, dynamic> data) async {
    final rawTrack = data['currentTrack'] as Map<String, dynamic>?;
    if (rawTrack == null) return;

    final hostTrack = _trackFromJson(rawTrack);
    final hostPlaying = data['isPlaying'] == true;
    final livePosRaw = data['livePositionMs'] ?? data['positionMs'];
    final hostPosMs = (livePosRaw as num?)?.toInt() ?? 0;

    // Never subtract local DateTime.now() from a server timestamp (clock skew
    // between devices and Render UTC causes endless rewind/seek loops!).
    final serverNowMs = (data['serverNowMs'] as num?)?.toInt();
    final stateTs = (data['stateTimestampMs'] as num?)?.toInt();
    final elapsedMs = (hostPlaying &&
            data['livePositionMs'] == null &&
            serverNowMs != null &&
            stateTs != null)
        ? (serverNowMs - stateTs).clamp(0, 60000)
        : 0;
    final maxDur = hostTrack.durationMs > 0 ? hostTrack.durationMs : 3600000;
    final estimatedMs = (hostPosMs + elapsedMs).clamp(0, maxDur);

    final player = ref.read(playerControllerProvider);
    final notifier = ref.read(playerControllerProvider.notifier);

    if (_lastSyncedTrackId != hostTrack.id ||
        player.currentTrack?.id != hostTrack.id) {
      _lastSyncedTrackId = hostTrack.id;
      _lastSeekAt = DateTime.now();
      await notifier.playTrack(hostTrack);
      if (estimatedMs > 4000) {
        final targetAfterLoad = (estimatedMs + 1500).clamp(0, maxDur);
        Future.delayed(const Duration(milliseconds: 1500), () {
          final current = ref.read(playerControllerProvider);
          if (state.isInRoom &&
              !state.isHost &&
              current.currentTrack?.id == hostTrack.id &&
              !current.isResolvingYouTube) {
            final currentDrift =
                (current.position.inMilliseconds - targetAfterLoad).abs();
            if (currentDrift > 4500) {
              _lastSeekAt = DateTime.now();
              notifier.seek(Duration(milliseconds: targetAfterLoad));
            }
          }
        });
      }
      return;
    }

    if (player.isPlaying != hostPlaying && !player.isResolvingYouTube) {
      await notifier.togglePlayPause();
    }

    // Cooldown of 7s after any seek so YouTube IFrame buffering never triggers
    // a repeated rewind loop.
    final recentlySeeked = _lastSeekAt != null &&
        DateTime.now().difference(_lastSeekAt!) < const Duration(seconds: 7);
    final drift = (player.position.inMilliseconds - estimatedMs).abs();
    if (drift > 6500 && !player.isResolvingYouTube && !recentlySeeked) {
      _lastSeekAt = DateTime.now();
      await notifier.seek(Duration(milliseconds: estimatedMs));
    }
  }
}

final jamControllerProvider =
    NotifierProvider<JamController, JamState>(JamController.new);
