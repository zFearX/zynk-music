import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../services/sources/zynk_backend_service.dart';
import '../../artist/controller/artist_social_controller.dart';
import '../../auth/controller/auth_controller.dart';
import '../../library/controller/library_controller.dart';
import '../../recap/controller/recap_controller.dart';

class SocialUserSummary {
  const SocialUserSummary({
    required this.id,
    required this.displayName,
    this.photoUrl,
    this.playlistsCount = 0,
    this.followersCount = 0,
    this.followingCount = 0,
    this.isFollowing = false,
  });

  final String id;
  final String displayName;
  final String? photoUrl;
  final int playlistsCount;
  final int followersCount;
  final int followingCount;
  final bool isFollowing;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'ZM';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  SocialUserSummary copyWith({
    bool? isFollowing,
    int? followersCount,
    int? followingCount,
  }) {
    return SocialUserSummary(
      id: id,
      displayName: displayName,
      photoUrl: photoUrl,
      playlistsCount: playlistsCount,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
      isFollowing: isFollowing ?? this.isFollowing,
    );
  }

  factory SocialUserSummary.fromMap(Map<String, dynamic> m) {
    return SocialUserSummary(
      id: (m['id'] ?? '').toString(),
      displayName: (m['displayName'] as String?) ?? 'Ouvinte',
      photoUrl: m['photoUrl'] as String?,
      playlistsCount: (m['playlistsCount'] as num?)?.toInt() ?? 0,
      followersCount: (m['followersCount'] as num?)?.toInt() ?? 0,
      followingCount: (m['followingCount'] as num?)?.toInt() ?? 0,
      isFollowing: m['isFollowing'] == true,
    );
  }
}

class SocialPublicPlaylist {
  const SocialPublicPlaylist({
    required this.id,
    required this.name,
    this.trackCount = 0,
    this.coverUrl,
    this.coverColorValue = 0xFF22D3EE,
  });

  final String id;
  final String name;
  final int trackCount;
  final String? coverUrl;
  final int coverColorValue;

  factory SocialPublicPlaylist.fromMap(Map<String, dynamic> m) {
    return SocialPublicPlaylist(
      id: (m['id'] ?? '').toString(),
      name: (m['name'] as String?) ?? 'Playlist',
      trackCount: (m['trackCount'] as num?)?.toInt() ?? 0,
      coverUrl: m['coverUrl'] as String?,
      coverColorValue: (m['coverColorValue'] as num?)?.toInt() ?? 0xFF22D3EE,
    );
  }
}

class SocialTopArtist {
  const SocialTopArtist({
    required this.name,
    this.id = '',
    this.pictureUrl,
  });

  final String id;
  final String name;
  final String? pictureUrl;

  factory SocialTopArtist.fromMap(Map<String, dynamic> m) {
    return SocialTopArtist(
      id: (m['id'] ?? '').toString(),
      name: (m['name'] as String?) ?? 'Artista',
      pictureUrl: m['pictureUrl'] as String?,
    );
  }
}

class SocialProfileDetail {
  const SocialProfileDetail({
    required this.summary,
    this.publicPlaylists = const [],
    this.topArtists = const [],
    this.followers = const [],
    this.following = const [],
  });

  final SocialUserSummary summary;
  final List<SocialPublicPlaylist> publicPlaylists;
  final List<SocialTopArtist> topArtists;
  final List<SocialUserSummary> followers;
  final List<SocialUserSummary> following;

  factory SocialProfileDetail.fromMap(Map<String, dynamic> m) {
    return SocialProfileDetail(
      summary: SocialUserSummary.fromMap(m),
      publicPlaylists: ((m['publicPlaylists'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SocialPublicPlaylist.fromMap)
          .toList(),
      topArtists: ((m['topArtists'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SocialTopArtist.fromMap)
          .toList(),
      followers: ((m['followers'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SocialUserSummary.fromMap)
          .toList(),
      following: ((m['following'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SocialUserSummary.fromMap)
          .toList(),
    );
  }
}

class SocialState {
  const SocialState({
    this.myProfile,
    this.viewedProfile,
    this.searchResults = const [],
    this.isLoadingProfile = false,
    this.isSearching = false,
  });

  final SocialProfileDetail? myProfile;
  final SocialProfileDetail? viewedProfile;
  final List<SocialUserSummary> searchResults;
  final bool isLoadingProfile;
  final bool isSearching;

  SocialState copyWith({
    SocialProfileDetail? myProfile,
    SocialProfileDetail? viewedProfile,
    bool clearViewedProfile = false,
    List<SocialUserSummary>? searchResults,
    bool? isLoadingProfile,
    bool? isSearching,
  }) {
    return SocialState(
      myProfile: myProfile ?? this.myProfile,
      viewedProfile:
          clearViewedProfile ? null : (viewedProfile ?? this.viewedProfile),
      searchResults: searchResults ?? this.searchResults,
      isLoadingProfile: isLoadingProfile ?? this.isLoadingProfile,
      isSearching: isSearching ?? this.isSearching,
    );
  }
}

class SocialProfileController extends Notifier<SocialState> {
  @override
  SocialState build() => const SocialState();

  String get _baseUrl => ref.read(backendUrlProvider);

  /// Registers/updates the current signed-in user's public profile on the
  /// server so friends can search, view playlists, and follow them.
  Future<void> syncMyPublicProfile() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final library = ref.read(libraryControllerProvider);
    final followedArtists = ref.read(followedArtistsProvider);
    final recap = ref.read(recapControllerProvider).value;

    final publicPlaylists = library.playlists.take(24).map((pl) {
      final tracks = library.tracksForPlaylist(pl);
      final firstArt = tracks
          .map((t) => t.artworkUrl)
          .firstWhere((u) => u != null && u.isNotEmpty, orElse: () => null);
      return {
        'id': pl.id,
        'name': pl.name,
        'trackCount': tracks.length,
        'coverUrl': firstArt,
        'coverColorValue': pl.coverColorValue,
      };
    }).toList();

    // Combine recap top artists + followed artists with photos
    final artistByNorm = <String, Map<String, dynamic>>{};
    for (final a in followedArtists) {
      artistByNorm[a.name.toLowerCase()] = {
        'id': a.id,
        'name': a.name,
        'pictureUrl': a.pictureUrl,
      };
    }
    if (recap != null) {
      for (final item in recap.topArtists.take(8)) {
        final key = item.name.toLowerCase();
        artistByNorm.putIfAbsent(
          key,
          () => {'id': '', 'name': item.name, 'pictureUrl': null},
        );
      }
    }

    try {
      await http
          .post(
            Uri.parse('$_baseUrl/api/social/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'id': user.id,
              'displayName': user.displayName,
              'photoUrl': user.photoUrl,
              'publicPlaylists': publicPlaylists,
              'topArtists': artistByNorm.values.take(10).toList(),
            }),
          )
          .timeout(const Duration(seconds: 12));
    } catch (_) {}
  }

  Future<void> loadProfile({String? targetUserId}) async {
    final me = ref.read(authControllerProvider).user;
    if (me == null) return;
    final id = (targetUserId == null || targetUserId.isEmpty)
        ? me.id
        : targetUserId;
    final isMe = id == me.id;

    state = state.copyWith(isLoadingProfile: true);
    if (isMe) {
      await syncMyPublicProfile();
    }

    try {
      final uri = Uri.parse(
        '$_baseUrl/api/social/profile/${Uri.encodeComponent(id)}',
      ).replace(queryParameters: {'viewerId': me.id});
      final resp = await http.get(uri).timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final detail = SocialProfileDetail.fromMap(data);
        state = isMe
            ? state.copyWith(myProfile: detail, isLoadingProfile: false)
            : state.copyWith(viewedProfile: detail, isLoadingProfile: false);
        return;
      }
    } catch (_) {}

    state = state.copyWith(isLoadingProfile: false);
  }

  Future<void> searchUsers(String query) async {
    final me = ref.read(authControllerProvider).user;
    if (me == null) return;
    final clean = query.trim();
    if (clean.length < 3) {
      state = state.copyWith(searchResults: const [], isSearching: false);
      return;
    }
    state = state.copyWith(isSearching: true);
    try {
      final uri = Uri.parse('$_baseUrl/api/social/search').replace(
        queryParameters: {'q': clean, 'viewerId': me.id},
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final users = ((data['users'] as List<dynamic>?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SocialUserSummary.fromMap)
            .toList();
        state = state.copyWith(searchResults: users, isSearching: false);
        return;
      }
    } catch (_) {}
    state = state.copyWith(isSearching: false);
  }

  void clearSearch() {
    state = state.copyWith(searchResults: const [], isSearching: false);
  }

  Future<void> toggleFollow(String targetUserId) async {
    final me = ref.read(authControllerProvider).user;
    if (me == null || targetUserId.isEmpty || targetUserId == me.id) return;

    try {
      final resp = await http
          .post(
            Uri.parse('$_baseUrl/api/social/follow'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'followerId': me.id,
              'targetId': targetUserId,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final nowFollowing = data['isFollowing'] == true;
        final followersCount = (data['followersCount'] as num?)?.toInt();

        // Optimistically update search results
        final updatedSearch = state.searchResults
            .map((u) => u.id == targetUserId
                ? u.copyWith(
                    isFollowing: nowFollowing,
                    followersCount: followersCount ?? u.followersCount,
                  )
                : u)
            .toList();
        state = state.copyWith(searchResults: updatedSearch);

        // Refresh active profile(s) in background
        unawaited(loadProfile());
        if (state.viewedProfile?.summary.id == targetUserId) {
          unawaited(loadProfile(targetUserId: targetUserId));
        }
      }
    } catch (_) {}
  }
}

final socialProfileProvider =
    NotifierProvider<SocialProfileController, SocialState>(
  SocialProfileController.new,
);
