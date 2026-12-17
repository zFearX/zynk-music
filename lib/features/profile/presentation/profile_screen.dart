import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/models/music_source.dart';
import '../../../core/models/track.dart';
import '../../../core/widgets/playlist_cover.dart';
import '../../../core/widgets/track_artwork.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../artist/controller/artist_social_controller.dart';
import '../../auth/controller/auth_controller.dart';
import '../../auth/presentation/edit_profile_dialog.dart';
import '../../library/controller/library_controller.dart';
import '../../player/controller/player_controller.dart';
import '../controller/friend_activity_controller.dart';
import '../controller/social_profile_controller.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, this.userId});

  /// When null, displays the signed-in user's own profile.
  final String? userId;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  List<Track> _creatorTracks = const [];

  bool get _isOwnProfile {
    final me = ref.read(authControllerProvider).user;
    return widget.userId == null ||
        widget.userId!.isEmpty ||
        widget.userId == me?.id;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(socialProfileProvider.notifier).loadProfile(
            targetUserId: widget.userId,
          );
      ref.read(socialProfileProvider.notifier).clearSearch();
      _loadCreatorTracks();
    });
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      ref.read(socialProfileProvider.notifier).loadProfile(
            targetUserId: widget.userId,
          );
      _loadCreatorTracks();
    }
  }

  Future<void> _loadCreatorTracks() async {
    final me = ref.read(authControllerProvider).user;
    final targetId = (widget.userId != null && widget.userId!.isNotEmpty)
        ? widget.userId!
        : (me?.id ?? '');
    if (targetId.isEmpty) return;
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final uri = Uri.parse('$baseUrl/api/creators/tracks').replace(
        queryParameters: {'creatorId': targetId},
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final raw = (data['tracks'] as List<dynamic>?) ?? const [];
        final parsed = raw
            .whereType<Map<String, dynamic>>()
            .map(
              (m) => Track(
                id: (m['id'] ?? '').toString(),
                title: (m['title'] as String?) ?? 'Sem título',
                artist: (m['artist'] as String?) ?? 'Criador Zynk',
                album: (m['album'] as String?) ?? 'Criador Zynk',
                durationMs: (m['durationMs'] as num?)?.toInt() ?? 180000,
                source: MusicSource.fromString(
                  (m['source'] as String?) ?? 'catalog',
                ),
                sourceUri: (m['sourceUri'] as String?) ?? '',
                artworkUrl: m['artworkUrl'] as String?,
                accentColorValue:
                    (m['accentColorValue'] as num?)?.toInt() ?? 0xFF22D3EE,
                addedAt: DateTime.now(),
              ),
            )
            .toList();
        if (mounted) setState(() => _creatorTracks = parsed);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String q) {
    setState(() {});
    _searchDebounce?.cancel();
    if (q.trim().length < 3) {
      ref.read(socialProfileProvider.notifier).clearSearch();
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 320), () {
      ref.read(socialProfileProvider.notifier).searchUsers(q);
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(zynkThemeProvider);
    final auth = ref.watch(authControllerProvider);
    final library = ref.watch(libraryControllerProvider);
    final followedArtists = ref.watch(followedArtistsProvider);
    final social = ref.watch(socialProfileProvider);
    final isWide = MediaQuery.sizeOf(context).width >= 760;

    final isOwn = _isOwnProfile;
    final me = auth.user;
    final profileDetail = isOwn ? social.myProfile : social.viewedProfile;

    final displayName = isOwn
        ? (me?.displayName ?? 'Convidado')
        : (profileDetail?.summary.displayName ?? 'Ouvinte Zynk');
    final photoUrl = isOwn ? me?.photoUrl : profileDetail?.summary.photoUrl;
    final initials = isOwn
        ? (me?.initials ?? 'ZM')
        : (profileDetail?.summary.initials ?? 'ZM');

    final playlistsCount = isOwn
        ? library.playlists.length
        : (profileDetail?.publicPlaylists.length ??
            profileDetail?.summary.playlistsCount ??
            0);
    final followersCount = profileDetail?.summary.followersCount ?? 0;
    final followingUsersCount = profileDetail?.summary.followingCount ?? 0;
    final followingArtistsCount = isOwn ? followedArtists.length : 0;
    final totalFollowingCount = followingUsersCount + followingArtistsCount;
    final isFollowingThisUser = profileDetail?.summary.isFollowing ?? false;

    return NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) => [
        SliverToBoxAdapter(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  themeState.accent.withValues(alpha: 0.36),
                  themeState.secondaryAccent.withValues(alpha: 0.14),
                  themeState.preset.background,
                ],
                stops: const [0.0, 0.55, 1.0],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            padding: EdgeInsets.fromLTRB(
              isWide ? 32 : 20,
              isWide ? 28 : 20,
              isWide ? 32 : 20,
              20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isOwn) ...[
                  TextButton.icon(
                    onPressed: () => context.go('/profile'),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Voltar para meu perfil'),
                  ),
                  const SizedBox(height: 10),
                ],
                // Spotify-style Hero Header (responsive: Row on PC, Column on Mobile)
                if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _ProfileHeroAvatar(
                        photoUrl: photoUrl,
                        initials: initials,
                        accent: themeState.accent,
                        radius: 74,
                        editable: isOwn,
                        onTap: isOwn
                            ? () async {
                                await showEditProfileDialog(context, ref);
                                await ref
                                    .read(socialProfileProvider.notifier)
                                    .loadProfile();
                              }
                            : null,
                      ),
                      const SizedBox(width: 26),
                      Expanded(
                        child: _ProfileHeroMeta(
                          displayName: displayName,
                          playlistsCount: playlistsCount,
                          followersCount: followersCount,
                          followingCount: totalFollowingCount,
                          textSecondary: themeState.preset.textSecondary,
                          isWide: true,
                          onTapFollowers: () => _tabController.animateTo(1),
                          onTapFollowing: () => _tabController.animateTo(2),
                        ),
                      ),
                    ],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Center(
                        child: _ProfileHeroAvatar(
                          photoUrl: photoUrl,
                          initials: initials,
                          accent: themeState.accent,
                          radius: 56,
                          editable: isOwn,
                          onTap: isOwn
                              ? () async {
                                  await showEditProfileDialog(context, ref);
                                  await ref
                                      .read(socialProfileProvider.notifier)
                                      .loadProfile();
                                }
                              : null,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _ProfileHeroMeta(
                        displayName: displayName,
                        playlistsCount: playlistsCount,
                        followersCount: followersCount,
                        followingCount: totalFollowingCount,
                        textSecondary: themeState.preset.textSecondary,
                        isWide: false,
                        onTapFollowers: () => _tabController.animateTo(1),
                        onTapFollowing: () => _tabController.animateTo(2),
                      ),
                    ],
                  ),
                const SizedBox(height: 20),

                // Action Bar (like Spotify's gear / follow / edit / sync row)
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (isOwn) ...[
                      FilledButton.icon(
                        onPressed: () => context.go('/creator'),
                        icon: const Icon(Icons.mic_external_on_rounded, size: 17),
                        label: const Text('Estúdio Criador'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          await showEditProfileDialog(context, ref);
                          await ref
                              .read(socialProfileProvider.notifier)
                              .loadProfile();
                        },
                        icon: const Icon(Icons.edit_rounded, size: 17),
                        label: const Text('Editar perfil'),
                      ),
                      IconButton(
                        tooltip: 'Temas & Layout',
                        onPressed: () => context.go('/settings'),
                        icon: const Icon(Icons.settings_outlined),
                      ),
                      IconButton(
                        tooltip: 'Sair / Trocar conta',
                        onPressed: () =>
                            ref.read(authControllerProvider.notifier).signOut(),
                        icon: const Icon(
                          Icons.logout_rounded,
                          color: Color(0xFFFF5C77),
                        ),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        onPressed: () => ref
                            .read(socialProfileProvider.notifier)
                            .toggleFollow(widget.userId!),
                        style: FilledButton.styleFrom(
                          backgroundColor: isFollowingThisUser
                              ? themeState.preset.surfaceElevated
                              : themeState.accent,
                          foregroundColor: isFollowingThisUser
                              ? themeState.preset.textPrimary
                              : Colors.black,
                        ),
                        icon: Icon(
                          isFollowingThisUser
                              ? Icons.check_rounded
                              : Icons.person_add_alt_1_rounded,
                          size: 18,
                        ),
                        label: Text(
                          isFollowingThisUser ? 'Seguindo' : 'Seguir',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _StickyTabBarDelegate(
            backgroundColor: themeState.preset.background,
            borderColor: themeState.preset.border,
            tabBar: TabBar(
              controller: _tabController,
              isScrollable: !isWide,
              tabAlignment: isWide ? TabAlignment.fill : TabAlignment.start,
              indicatorColor: themeState.accent,
              labelColor: themeState.accent,
              unselectedLabelColor: themeState.preset.textSecondary,
              tabs: [
                const Tab(text: 'Visão Geral'),
                Tab(text: 'Seguidores ($followersCount)'),
                Tab(text: 'Seguindo ($totalFollowingCount)'),
                const Tab(text: 'Encontrar Amigos'),
              ],
            ),
          ),
        ),
      ],
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOverviewTab(
            context,
            themeState: themeState,
            isOwn: isOwn,
            isWide: isWide,
            profileDetail: profileDetail,
            library: library,
            followedArtists: followedArtists,
            displayName: displayName,
          ),
          _buildUsersListTab(
            context,
            themeState: themeState,
            users: profileDetail?.followers ?? const [],
            emptyTitle: 'Nenhum seguidor ainda',
            emptySubtitle:
                'Compartilhe seu perfil ou entre numa Zynk Jam para seus amigos te seguirem!',
          ),
          _buildFollowingTab(
            context,
            themeState: themeState,
            isOwn: isOwn,
            followingUsers: profileDetail?.following ?? const [],
            followedArtists: isOwn ? followedArtists : const [],
          ),
          _buildFindFriendsTab(
            context,
            themeState: themeState,
            social: social,
          ),
        ],
      ),
    );
  }

  Widget _buildFriendsListeningCard(
    BuildContext context,
    ZynkThemeState themeState,
  ) {
    final activityState = ref.watch(friendActivityProvider);
    final activities = activityState.activities;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.headphones_rounded,
                      size: 20,
                      color: themeState.accent,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Amigos ouvindo agora',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Atualizar atividade',
                      visualDensity: VisualDensity.compact,
                      onPressed: activityState.isLoading
                          ? null
                          : () => ref
                              .read(friendActivityProvider.notifier)
                              .refreshFriendsActivity(),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Mostrar o que ouço',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: themeState.preset.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Switch(
                      value: activityState.shareListeningActivity,
                      onChanged: (v) => ref
                          .read(friendActivityProvider.notifier)
                          .setShareListeningActivity(v),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (activities.isEmpty)
              Text(
                'Nenhum amigo que você segue está ouvindo música agora. Siga amigos na aba "Encontrar Pessoas" para ver ao vivo!',
                style: TextStyle(
                  fontSize: 13,
                  color: themeState.preset.textSecondary,
                ),
              )
            else
              for (final act in activities)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 2),
                  leading: Stack(
                    children: [
                      ZynkUserAvatar(
                        photoUrl: act.photoUrl,
                        initials: act.initials,
                        accent: themeState.accent,
                        radius: 21,
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: act.isPlaying
                                ? const Color(0xFF1DB954)
                                : themeState.preset.textSecondary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: themeState.preset.surface,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  title: Text(
                    act.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${act.track.title} • ${act.track.artist}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: FilledButton.tonalIcon(
                    onPressed: () => ref
                        .read(playerControllerProvider.notifier)
                        .playTrack(act.track),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Ouvir'),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab(
    BuildContext context, {
    required ZynkThemeState themeState,
    required bool isOwn,
    required bool isWide,
    required SocialProfileDetail? profileDetail,
    required LibraryState library,
    required List<ArtistProfile> followedArtists,
    required String displayName,
  }) {
    final topArtists = isOwn
        ? followedArtists
            .take(10)
            .map(
              (a) => SocialTopArtist(
                id: a.id,
                name: a.name,
                pictureUrl: a.pictureUrl,
              ),
            )
            .toList()
        : (profileDetail?.topArtists ?? const []);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isWide ? 32 : 18,
        22,
        isWide ? 32 : 18,
        130,
      ),
      children: [
        if (isOwn) ...[
          _buildFriendsListeningCard(context, themeState),
          const SizedBox(height: 22),
        ],
        if (_creatorTracks.isNotEmpty) ...[
          Row(
            children: [
              Icon(Icons.verified_rounded, size: 20, color: themeState.accent),
              const SizedBox(width: 8),
              Text(
                'Músicas Postadas (Criador Zynk)',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final t in _creatorTracks)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: TrackArtwork(track: t, size: 46, borderRadius: 10),
                title: Text(
                  t.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  t.album,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: themeState.preset.textSecondary,
                  ),
                ),
                trailing: IconButton(
                  tooltip: 'Tocar',
                  onPressed: () => ref
                      .read(playerControllerProvider.notifier)
                      .playTrack(t, contextQueue: _creatorTracks),
                  icon: Icon(
                    Icons.play_circle_fill_rounded,
                    color: themeState.accent,
                    size: 30,
                  ),
                ),
                onTap: () => ref
                    .read(playerControllerProvider.notifier)
                    .playTrack(t, contextQueue: _creatorTracks),
              ),
            ),
          const SizedBox(height: 24),
        ],
        // 1. Artistas mais tocados este mês (circular cards like Spotify!)
        Text(
          isOwn ? 'Artistas mais tocados este mês' : 'Artistas favoritos',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          isOwn
              ? 'Artistas que você segue e ouve com frequência'
              : 'Artistas que $displayName mais curte no Zynk Music',
          style: TextStyle(
            fontSize: 12.5,
            color: themeState.preset.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        if (topArtists.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                isOwn
                    ? 'Siga seus artistas favoritos na busca para vê-los em destaque aqui!'
                    : 'Nenhum artista em destaque ainda.',
                style: TextStyle(color: themeState.preset.textSecondary),
              ),
            ),
          )
        else
          SizedBox(
            height: 172,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: topArtists.length,
              separatorBuilder: (_, _) => const SizedBox(width: 18),
              itemBuilder: (context, index) {
                final artist = topArtists[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    if (artist.id.isNotEmpty) {
                      context.go('/artist/${artist.id}');
                    } else {
                      context.go(
                        '/artist?name=${Uri.encodeComponent(artist.name)}',
                      );
                    }
                  },
                  child: SizedBox(
                    width: 120,
                    child: Column(
                      children: [
                        ZynkUserAvatar(
                          photoUrl: artist.pictureUrl,
                          initials: artist.name.isNotEmpty
                              ? artist.name[0].toUpperCase()
                              : 'A',
                          accent: themeState.accent,
                          radius: 54,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          artist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          'Artista',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: themeState.preset.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

        const SizedBox(height: 28),

        // 2. Playlists públicas (grid estilo Spotify)
        Text(
          'Playlists públicas',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 14),
        if (isOwn)
          library.playlists.isEmpty
              ? Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'Você ainda não criou nenhuma playlist. Crie uma na sua Biblioteca!',
                      style: TextStyle(color: themeState.preset.textSecondary),
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 900
                        ? 5
                        : (constraints.maxWidth >= 560 ? 3 : 2);
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: library.playlists.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        childAspectRatio: 0.78,
                      ),
                      itemBuilder: (context, index) {
                        final pl = library.playlists[index];
                        final tracks = library.tracksForPlaylist(pl);
                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => context.go('/library?playlist=${pl.id}'),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: themeState.preset.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: themeState.preset.border
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: LayoutBuilder(
                                    builder: (ctx, box) => PlaylistCover(
                                      playlist: pl,
                                      tracks: tracks,
                                      width: box.maxWidth,
                                      height: box.maxHeight,
                                      borderRadius: 11,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  pl.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                Text(
                                  'De $displayName • ${tracks.length} faixas',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: themeState.preset.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                )
        else
          (profileDetail?.publicPlaylists.isEmpty ?? true)
              ? Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      '$displayName ainda não tem playlists públicas.',
                      style: TextStyle(color: themeState.preset.textSecondary),
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 900
                        ? 5
                        : (constraints.maxWidth >= 560 ? 3 : 2);
                    final list = profileDetail!.publicPlaylists;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: list.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        childAspectRatio: 0.78,
                      ),
                      itemBuilder: (context, index) {
                        final pl = list[index];
                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: themeState.preset.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: themeState.preset.border
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(11),
                                  child: pl.coverUrl != null &&
                                          pl.coverUrl!.startsWith('http')
                                      ? Image.network(
                                          pl.coverUrl!,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => Container(
                                            color: Color(pl.coverColorValue),
                                            child: const Center(
                                              child: Icon(
                                                Icons.music_note_rounded,
                                                size: 36,
                                              ),
                                            ),
                                          ),
                                        )
                                      : Container(
                                          color: Color(pl.coverColorValue)
                                              .withValues(alpha: 0.35),
                                          child: const Center(
                                            child: Icon(
                                              Icons.queue_music_rounded,
                                              size: 36,
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                pl.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${pl.trackCount} músicas',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: themeState.preset.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
      ],
    );
  }

  Widget _buildUsersListTab(
    BuildContext context, {
    required ZynkThemeState themeState,
    required List<SocialUserSummary> users,
    required String emptyTitle,
    required String emptySubtitle,
  }) {
    if (users.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.people_outline_rounded,
                size: 48,
                color: themeState.preset.textSecondary.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 12),
              Text(
                emptyTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                emptySubtitle,
                textAlign: TextAlign.center,
                style: TextStyle(color: themeState.preset.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    final myId = ref.read(authControllerProvider).user?.id;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 130),
      itemCount: users.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final u = users[index];
        return _SocialUserTile(
          user: u,
          isMe: u.id == myId,
          accent: themeState.accent,
          preset: themeState.preset,
          onOpenProfile: () => context.go('/user/${Uri.encodeComponent(u.id)}'),
          onToggleFollow: () =>
              ref.read(socialProfileProvider.notifier).toggleFollow(u.id),
        );
      },
    );
  }

  Widget _buildFollowingTab(
    BuildContext context, {
    required ZynkThemeState themeState,
    required bool isOwn,
    required List<SocialUserSummary> followingUsers,
    required List<dynamic> followedArtists,
  }) {
    final myId = ref.read(authControllerProvider).user?.id;
    if (followingUsers.isEmpty && followedArtists.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.person_search_rounded,
                size: 48,
                color: themeState.preset.textSecondary.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 12),
              Text(
                'Você ainda não segue ninguém',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Vá na aba "Encontrar Amigos" para seguir seus amigos no Zynk Music!',
                textAlign: TextAlign.center,
                style: TextStyle(color: themeState.preset.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 130),
      children: [
        if (followingUsers.isNotEmpty) ...[
          Text('Amigos', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          for (final u in followingUsers) ...[
            _SocialUserTile(
              user: u,
              isMe: u.id == myId,
              accent: themeState.accent,
              preset: themeState.preset,
              onOpenProfile: () =>
                  context.go('/user/${Uri.encodeComponent(u.id)}'),
              onToggleFollow: () =>
                  ref.read(socialProfileProvider.notifier).toggleFollow(u.id),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 14),
        ],
        if (isOwn && followedArtists.isNotEmpty) ...[
          Text(
            'Artistas que você segue',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          for (final a in followedArtists)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: ZynkUserAvatar(
                  photoUrl: a.pictureUrl as String?,
                  initials: (a.name as String).isNotEmpty
                      ? (a.name as String)[0].toUpperCase()
                      : 'A',
                  accent: themeState.accent,
                  radius: 22,
                ),
                title: Text(
                  a.name as String,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Artista'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.go('/artist/${a.id}'),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildFindFriendsTab(
    BuildContext context, {
    required ZynkThemeState themeState,
    required SocialState social,
  }) {
    final myId = ref.read(authControllerProvider).user?.id;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 130),
      children: [
        TextField(
          controller: _searchCtrl,
          onChanged: _onSearchChanged,
          decoration: InputDecoration(
            hintText: 'Buscar amigos pelo nome no Zynk Music...',
            prefixIcon: const Icon(Icons.person_search_rounded),
            suffixIcon: social.isSearching
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : (_searchCtrl.text.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _searchCtrl.clear();
                          ref
                              .read(socialProfileProvider.notifier)
                              .searchUsers('');
                        },
                        icon: const Icon(Icons.close_rounded),
                      )
                    : null),
          ),
        ),
        const SizedBox(height: 16),
        if (_searchCtrl.text.trim().length < 3)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(
                    Icons.person_search_rounded,
                    size: 40,
                    color: themeState.accent,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Pesquise pelo nome do seu amigo',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Digite o nome completo (ou quase completo) de quem usa o Zynk Music para encontrar o perfil e seguir.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: themeState.preset.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (social.searchResults.isEmpty && !social.isSearching)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(
                    Icons.search_off_rounded,
                    size: 40,
                    color: themeState.preset.textSecondary,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Ninguém encontrado com esse nome',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Verifique se digitou o nome completo (ou quase completo) e se a pessoa já abriu o Zynk Music.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: themeState.preset.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (final u in social.searchResults) ...[
            _SocialUserTile(
              user: u,
              isMe: u.id == myId,
              accent: themeState.accent,
              preset: themeState.preset,
              onOpenProfile: () =>
                  context.go('/user/${Uri.encodeComponent(u.id)}'),
              onToggleFollow: () =>
                  ref.read(socialProfileProvider.notifier).toggleFollow(u.id),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _ProfileHeroAvatar extends StatelessWidget {
  const _ProfileHeroAvatar({
    required this.photoUrl,
    required this.initials,
    required this.accent,
    required this.radius,
    required this.editable,
    this.onTap,
  });

  final String? photoUrl;
  final String initials;
  final Color accent;
  final double radius;
  final bool editable;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ZynkUserAvatar(
              photoUrl: photoUrl,
              initials: initials,
              accent: accent,
              radius: radius,
            ),
          ),
          if (editable)
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black, width: 2),
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  size: 16,
                  color: Colors.black,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProfileHeroMeta extends StatelessWidget {
  const _ProfileHeroMeta({
    required this.displayName,
    required this.playlistsCount,
    required this.followersCount,
    required this.followingCount,
    required this.textSecondary,
    required this.isWide,
    required this.onTapFollowers,
    required this.onTapFollowing,
  });

  final String displayName;
  final int playlistsCount;
  final int followersCount;
  final int followingCount;
  final Color textSecondary;
  final bool isWide;
  final VoidCallback onTapFollowers;
  final VoidCallback onTapFollowing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text(
          'Perfil',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          displayName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: isWide ? TextAlign.left : TextAlign.center,
          style: TextStyle(
            fontSize: isWide ? 54 : 34,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.4,
            height: 1.05,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            Text(
              '$playlistsCount ${playlistsCount == 1 ? "playlist pública" : "playlists públicas"}',
              style: TextStyle(fontSize: 13, color: textSecondary),
            ),
            Text('•', style: TextStyle(color: textSecondary)),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: onTapFollowers,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                child: Text(
                  '$followersCount ${followersCount == 1 ? "seguidor" : "seguidores"}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Text('•', style: TextStyle(color: textSecondary)),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: onTapFollowing,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                child: Text(
                  '$followingCount seguindo',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SocialUserTile extends StatelessWidget {
  const _SocialUserTile({
    required this.user,
    required this.isMe,
    required this.accent,
    required this.preset,
    required this.onOpenProfile,
    required this.onToggleFollow,
  });

  final SocialUserSummary user;
  final bool isMe;
  final Color accent;
  final dynamic preset;
  final VoidCallback onOpenProfile;
  final VoidCallback onToggleFollow;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: ZynkUserAvatar(
          photoUrl: user.photoUrl,
          initials: user.initials,
          accent: accent,
          radius: 24,
        ),
        title: Text(
          user.displayName,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${user.playlistsCount} playlists • ${user.followersCount} seguidores',
          style: TextStyle(fontSize: 12, color: preset.textSecondary as Color),
        ),
        trailing: isMe
            ? null
            : FilledButton.tonal(
                onPressed: onToggleFollow,
                style: FilledButton.styleFrom(
                  backgroundColor: user.isFollowing
                      ? (preset.surfaceElevated as Color)
                      : accent,
                  foregroundColor: user.isFollowing
                      ? (preset.textPrimary as Color)
                      : Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                child: Text(
                  user.isFollowing ? 'Seguindo' : 'Seguir',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
        onTap: onOpenProfile,
      ),
    );
  }
}

class _StickyTabBarDelegate extends SliverPersistentHeaderDelegate {
  const _StickyTabBarDelegate({
    required this.tabBar,
    required this.backgroundColor,
    required this.borderColor,
  });

  final TabBar tabBar;
  final Color backgroundColor;
  final Color borderColor;

  @override
  double get minExtent => tabBar.preferredSize.height + 1;

  @override
  double get maxExtent => tabBar.preferredSize.height + 1;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(
          bottom: BorderSide(color: borderColor.withValues(alpha: 0.7)),
        ),
      ),
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant _StickyTabBarDelegate oldDelegate) {
    return backgroundColor != oldDelegate.backgroundColor ||
        borderColor != oldDelegate.borderColor ||
        tabBar != oldDelegate.tabBar;
  }
}
