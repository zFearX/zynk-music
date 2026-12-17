import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/music_source.dart';
import '../../../core/models/track.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../auth/controller/auth_controller.dart';

class FriendActivity {
  const FriendActivity({
    required this.userId,
    required this.displayName,
    this.photoUrl,
    required this.track,
    required this.isPlaying,
    required this.updatedAt,
  });

  final String userId;
  final String displayName;
  final String? photoUrl;
  final Track track;
  final bool isPlaying;
  final DateTime updatedAt;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  factory FriendActivity.fromJson(Map<String, dynamic> map) {
    final t = (map['track'] as Map<String, dynamic>?) ?? const {};
    return FriendActivity(
      userId: (map['userId'] ?? '').toString(),
      displayName: (map['displayName'] as String?) ?? 'Ouvinte',
      photoUrl: map['photoUrl'] as String?,
      isPlaying: map['isPlaying'] == true,
      updatedAt:
          DateTime.tryParse((map['updatedAt'] as String?) ?? '') ??
              DateTime.now(),
      track: Track(
        id: (t['id'] ?? '').toString(),
        title: (t['title'] as String?) ?? 'Música',
        artist: (t['artist'] as String?) ?? 'Artista',
        album: (t['album'] as String?) ?? 'Single',
        durationMs: (t['durationMs'] as num?)?.toInt() ?? 180000,
        source: MusicSource.fromString((t['source'] as String?) ?? 'catalog'),
        sourceUri: (t['sourceUri'] as String?) ?? '',
        artworkUrl: t['artworkUrl'] as String?,
        accentColorValue:
            (t['accentColorValue'] as num?)?.toInt() ?? 0xFF00E5FF,
        addedAt: DateTime.now(),
      ),
    );
  }
}

class FriendActivityState {
  const FriendActivityState({
    this.activities = const [],
    this.shareListeningActivity = true,
    this.isLoading = false,
  });

  final List<FriendActivity> activities;
  final bool shareListeningActivity;
  final bool isLoading;

  FriendActivityState copyWith({
    List<FriendActivity>? activities,
    bool? shareListeningActivity,
    bool? isLoading,
  }) {
    return FriendActivityState(
      activities: activities ?? this.activities,
      shareListeningActivity:
          shareListeningActivity ?? this.shareListeningActivity,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class FriendActivityController extends Notifier<FriendActivityState> {
  static const _kSharePref = 'zynk_share_listening_activity_v1';
  String? _lastReportedKey;
  DateTime? _lastReportedAt;

  @override
  FriendActivityState build() {
    Future.microtask(_init);
    return const FriendActivityState();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(_kSharePref) ?? true;
    state = state.copyWith(shareListeningActivity: enabled);
    await refreshFriendsActivity();
  }

  Future<void> setShareListeningActivity(bool enabled) async {
    state = state.copyWith(shareListeningActivity: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSharePref, enabled);
    if (!enabled) {
      await reportNowPlaying(null, false, force: true);
    }
  }

  Future<void> reportNowPlaying(
    Track? track,
    bool isPlaying, {
    bool force = false,
  }) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final key = '${track?.id ?? 'none'}:$isPlaying:${state.shareListeningActivity}';
    final now = DateTime.now();
    if (!force &&
        key == _lastReportedKey &&
        _lastReportedAt != null &&
        now.difference(_lastReportedAt!).inSeconds < 20) {
      return;
    }
    _lastReportedKey = key;
    _lastReportedAt = now;

    try {
      final baseUrl = ref.read(backendUrlProvider);
      await http
          .post(
            Uri.parse('$baseUrl/api/social/now-playing'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'userId': user.id,
              'displayName': user.displayName,
              'photoUrl': user.photoUrl,
              'isVisible': state.shareListeningActivity,
              'isPlaying': isPlaying,
              'track': (state.shareListeningActivity && track != null)
                  ? {
                      'id': track.id,
                      'title': track.title,
                      'artist': track.artist,
                      'album': track.album,
                      'durationMs': track.durationMs,
                      'source': track.source.name,
                      'sourceUri': track.sourceUri,
                      'artworkUrl': track.artworkUrl,
                      'accentColorValue': track.accentColorValue,
                    }
                  : null,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  Future<void> refreshFriendsActivity() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) {
      state = state.copyWith(activities: const [], isLoading: false);
      return;
    }
    state = state.copyWith(isLoading: true);
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final uri = Uri.parse('$baseUrl/api/social/friends-activity').replace(
        queryParameters: {'viewerId': user.id},
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final items = ((data['activities'] as List<dynamic>?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(FriendActivity.fromJson)
            .toList();
        state = state.copyWith(activities: items, isLoading: false);
        return;
      }
    } catch (_) {}
    state = state.copyWith(isLoading: false);
  }
}

final friendActivityProvider =
    NotifierProvider<FriendActivityController, FriendActivityState>(
  FriendActivityController.new,
);
