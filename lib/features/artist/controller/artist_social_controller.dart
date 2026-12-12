import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/sources/zynk_backend_service.dart';

/// Persists artists/bands followed by the user.
class FollowedArtistsNotifier extends Notifier<List<ArtistProfile>> {
  static const _kKey = 'zynk_followed_artists_v1';

  @override
  List<ArtistProfile> build() {
    _restore();
    return const [];
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      state = list
          .map((e) => ArtistProfile.fromMap(e as Map<String, dynamic>))
          .where((a) => a.id.isNotEmpty)
          .toList();
    } catch (_) {}
  }

  Future<void> _persist(List<ArtistProfile> next) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kKey,
      jsonEncode(next.map((a) => a.toMap()).toList()),
    );
  }

  bool isFollowing(String artistId) => state.any((a) => a.id == artistId);

  Future<bool> toggleFollow(ArtistProfile artist) async {
    final already = isFollowing(artist.id);
    final next = already
        ? state.where((a) => a.id != artist.id).toList()
        : [artist, ...state.where((a) => a.id != artist.id)];
    state = next;
    await _persist(next);
    return !already;
  }
}

final followedArtistsProvider =
    NotifierProvider<FollowedArtistsNotifier, List<ArtistProfile>>(
  FollowedArtistsNotifier.new,
);

/// Persists recently searched/visited artists with their HD photos for the
/// Search screen's visual Quick History section.
class RecentArtistSearchesNotifier extends Notifier<List<ArtistProfile>> {
  static const _kKey = 'zynk_recent_artists_v1';

  @override
  List<ArtistProfile> build() {
    _restore();
    return const [];
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      state = list
          .map((e) => ArtistProfile.fromMap(e as Map<String, dynamic>))
          .where((a) => a.id.isNotEmpty)
          .toList();
    } catch (_) {}
  }

  Future<void> _persist(List<ArtistProfile> next) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kKey,
      jsonEncode(next.map((a) => a.toMap()).toList()),
    );
  }

  Future<void> recordArtist(ArtistProfile artist) async {
    if (artist.id.isEmpty) return;
    final next = [
      artist,
      ...state.where((a) => a.id != artist.id),
    ].take(16).toList();
    state = next;
    await _persist(next);
  }

  Future<void> removeArtist(String artistId) async {
    final next = state.where((a) => a.id != artistId).toList();
    state = next;
    await _persist(next);
  }

  Future<void> clearAll() async {
    state = const [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kKey);
  }
}

final recentArtistSearchesProvider =
    NotifierProvider<RecentArtistSearchesNotifier, List<ArtistProfile>>(
  RecentArtistSearchesNotifier.new,
);
