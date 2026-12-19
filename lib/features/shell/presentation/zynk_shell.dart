import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' show Random;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/theme/theme_presets.dart';
import '../../../app/theme/zynk_theme.dart';
import '../../../core/widgets/animated_theme_background.dart';
import '../../../core/widgets/playlist_cover.dart';
import '../../../core/widgets/pocket_mode_overlay.dart';
import '../../../core/widgets/track_action_menu.dart';
import '../../../core/widgets/update_dialog.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../core/widgets/zynk_logo.dart';
import '../../../services/platform/android_playback_bridge.dart';
import '../../../services/platform/discord_rpc_service.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../../services/sync/cloud_sync_service.dart';
import '../../auth/controller/auth_controller.dart';
import '../../auth/presentation/edit_profile_dialog.dart';
import '../../jam/controller/jam_controller.dart';
import '../../jam/presentation/jam_dialog.dart';
import '../../library/controller/library_controller.dart';
import '../../library/presentation/import_playlist_dialog.dart';
import '../../notifications/controller/notifications_controller.dart';
import '../../player/controller/player_controller.dart';
import '../../player/presentation/lyrics_view.dart';
import '../../player/presentation/player_bar.dart';
import '../../player/presentation/queue_panel.dart';
import '../../player/presentation/youtube_embed_dock.dart';
import '../../profile/controller/friend_activity_controller.dart';
import '../../profile/controller/social_profile_controller.dart';
import '../../recap/controller/recap_controller.dart';
import '../../search/presentation/top_search_bar.dart';

class ZynkShell extends ConsumerStatefulWidget {
  const ZynkShell({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  @override
  ConsumerState<ZynkShell> createState() => _ZynkShellState();
}

class _ZynkShellState extends ConsumerState<ZynkShell>
    with WidgetsBindingObserver {
  bool _isInPipMode = false;
  Timer? _cloudSyncTimer;
  Timer? _metricsPingTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cloudSyncTimer = Timer.periodic(
      const Duration(seconds: 45),
      (_) {
        _pullCloudUpdatesIfNewer();
        ref.read(notificationsProvider.notifier).refresh();
      },
    );
    _metricsPingTimer = Timer.periodic(
      const Duration(minutes: 3),
      (_) => _sendAppMetricPing(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(socialProfileProvider.notifier).syncMyPublicProfile();
      ref.read(notificationsProvider.notifier).refresh();
      _sendAppMetricPing();
      if (Platform.isWindows) {
        final p = ref.read(playerControllerProvider);
        ref
            .read(discordRpcProvider)
            .updatePresence(p.currentTrack, p.isPlaying, p.position);
      }
    });
    AndroidPlaybackBridge.bindCallbacks(
      onMediaAction: (action) {
        final controller = ref.read(playerControllerProvider.notifier);
        final isPlaying = ref.read(playerControllerProvider).isPlaying;
        if (action == 'play') {
          if (!isPlaying) controller.togglePlayPause();
        } else if (action == 'pause') {
          if (isPlaying) controller.togglePlayPause();
        } else if (action == 'next') {
          controller.next();
        } else if (action == 'prev') {
          controller.previous();
        }
      },
      onPipChanged: (inPip) {
        if (mounted) {
          setState(() => _isInPipMode = inPip);
        }
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cloudSyncTimer?.cancel();
    _metricsPingTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pullCloudUpdatesIfNewer();
      ref.read(notificationsProvider.notifier).refresh();
      _sendAppMetricPing();
    }
  }

  Future<void> _sendAppMetricPing() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var cid = prefs.getString('zynk_device_cid_v1');
      if (cid == null || cid.isEmpty) {
        final r = Random();
        cid =
            'app_${DateTime.now().millisecondsSinceEpoch}_${r.nextInt(999999)}';
        await prefs.setString('zynk_device_cid_v1', cid);
      }
      final baseUrl = ref.read(backendUrlProvider);
      final user = ref.read(authControllerProvider).user;
      final platform = Platform.isWindows
          ? 'windows'
          : Platform.isAndroid
              ? 'android'
              : Platform.isIOS
                  ? 'ios'
                  : 'other';
      await http
          .post(
            Uri.parse('$baseUrl/api/metrics/ping'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'clientId': cid,
              'platform': platform,
              'appVersion': kCurrentAppVersion,
              'userId': user?.id,
              'displayName': user?.displayName,
            }),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  Future<void> _pullCloudUpdatesIfNewer() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null || !user.canSyncCloud) return;
    final updated = await ref.read(cloudSyncProvider.notifier).pullIfNewer(user);
    if (updated && mounted) {
      await ref.read(libraryControllerProvider.notifier).refresh();
      ref.invalidate(recapControllerProvider);
    }
  }

  int get _selectedIndex {
    if (widget.location.startsWith('/search')) return 1;
    if (widget.location.startsWith('/library')) return 2;
    if (widget.location.startsWith('/recap')) return 3;
    if (widget.location.startsWith('/profile') ||
        widget.location.startsWith('/user/')) {
      return 4;
    }
    if (widget.location.startsWith('/creator')) return 5;
    if (widget.location.startsWith('/settings')) return 6;
    return 0;
  }

  void _navigate(BuildContext context, int index) {
    switch (index) {
      case 0:
        context.go('/home');
      case 1:
        context.go('/search');
      case 2:
        context.go('/library');
      case 3:
        context.go('/recap');
      case 4:
        context.go('/profile');
      case 5:
        context.go('/creator');
      case 6:
        context.go('/settings');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      playerControllerProvider.select((s) => (s.currentTrack, s.isPlaying)),
      (prev, next) {
        if (prev?.$1?.id != next.$1?.id || prev?.$2 != next.$2) {
          ref
              .read(friendActivityProvider.notifier)
              .reportNowPlaying(next.$1, next.$2);
          if (Platform.isWindows) {
            final pos = ref.read(playerControllerProvider).position;
            ref
                .read(discordRpcProvider)
                .updatePresence(next.$1, next.$2, pos);
          }
        }
      },
    );
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 900;
    final themeState = ref.watch(zynkThemeProvider);
    final rightPanels = isDesktop
        ? ref.watch(
            playerControllerProvider
                .select((s) => (s.showQueuePanel, s.showLyricsPanel)),
          )
        : (false, false);
    final showQueuePanel = rightPanels.$1;
    final showLyricsPanel = rightPanels.$2;
    final library = isDesktop ? ref.watch(libraryControllerProvider) : null;
    final auth = ref.watch(authControllerProvider);
    final jamInRoom =
        ref.watch(jamControllerProvider.select((j) => j.isInRoom));
    final jamBadgeText = isDesktop
        ? ref.watch(
            jamControllerProvider.select(
              (j) => j.isInRoom ? '${j.roomCode} • ${j.members.length}' : 'Zynk Jam',
            ),
          )
        : 'Zynk Jam';
    final pocketMode = ref.watch(pocketModeProvider);
    final appUpdate = ref.watch(appVersionProvider).value;

    if (shouldAutoPromptUpdate(appUpdate)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          showAppUpdateDialog(context, ref, appUpdate!);
        }
      });
    }

    final layoutStyle = themeState.layoutStyle;

    if (isDesktop) {
      final isCompact = layoutStyle == ZynkLayoutStyle.compact;
      final isFloating = layoutStyle == ZynkLayoutStyle.floating;
      final isMinimal = layoutStyle == ZynkLayoutStyle.minimal;

      Widget? desktopSidebar;
      if (isCompact) {
        desktopSidebar = Container(
          width: 74,
          decoration: BoxDecoration(
            color: themeState.preset.surface,
            border: Border(
              right: BorderSide(color: themeState.preset.border),
            ),
          ),
          child: Column(
            children: [
              const SizedBox(height: 16),
              const ZynkLogo(size: 36, borderRadius: 11),
              const SizedBox(height: 20),
              _CompactRailItem(
                icon: Icons.home_rounded,
                tooltip: 'Início',
                selected: _selectedIndex == 0,
                onTap: () => _navigate(context, 0),
              ),
              _CompactRailItem(
                icon: Icons.search_rounded,
                tooltip: 'Buscar',
                selected: _selectedIndex == 1,
                onTap: () => _navigate(context, 1),
              ),
              _CompactRailItem(
                icon: Icons.library_music_rounded,
                tooltip: 'Sua Biblioteca',
                selected: _selectedIndex == 2,
                onTap: () => _navigate(context, 2),
              ),
              _CompactRailItem(
                icon: Icons.auto_graph_rounded,
                tooltip: 'Recap',
                selected: _selectedIndex == 3,
                onTap: () => _navigate(context, 3),
              ),
              _CompactRailItem(
                icon: Icons.person_rounded,
                tooltip: 'Perfil & Amigos',
                selected: _selectedIndex == 4,
                onTap: () => _navigate(context, 4),
              ),
              _CompactRailItem(
                icon: Icons.mic_external_on_rounded,
                tooltip: 'Estúdio Criador',
                selected: _selectedIndex == 5,
                onTap: () => _navigate(context, 5),
              ),
              _CompactRailItem(
                icon: Icons.palette_rounded,
                tooltip: 'Temas & Layout',
                selected: _selectedIndex == 6,
                onTap: () => _navigate(context, 6),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Divider(height: 1),
              ),
              _CompactRailItem(
                icon: Icons.add_rounded,
                tooltip: 'Nova Playlist',
                selected: false,
                onTap: () => showCreatePlaylistDialog(context, ref),
              ),
              const Spacer(),
              _CompactRailItem(
                icon: Icons.cloud_download_outlined,
                tooltip: 'Importar Playlist',
                selected: false,
                onTap: () async {
                  final imported = await showImportPlaylistDialog(context, ref);
                  if (context.mounted && imported != null) {
                    context.go('/library?playlist=${imported.id}');
                  }
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      } else if (!isMinimal) {
        desktopSidebar = Container(
          width: isFloating ? 236 : 248,
          margin: isFloating
              ? const EdgeInsets.fromLTRB(12, 12, 6, 12)
              : EdgeInsets.zero,
          decoration: BoxDecoration(
            color: themeState.preset.surface.withValues(
              alpha: isFloating ? 0.92 : 1.0,
            ),
            borderRadius: isFloating ? BorderRadius.circular(20) : null,
            border: isFloating
                ? Border.all(color: themeState.preset.border)
                : Border(
                    right: BorderSide(color: themeState.preset.border),
                  ),
            boxShadow: isFloating
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                child: Row(
                  children: [
                    const ZynkLogo(size: 38, borderRadius: 11),
                    const SizedBox(width: 11),
                    const Expanded(
                      child: Text(
                        'Zynk Music',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _SidebarNavItem(
                icon: Icons.home_rounded,
                label: 'Início',
                selected: _selectedIndex == 0,
                onTap: () => _navigate(context, 0),
              ),
              _SidebarNavItem(
                icon: Icons.search_rounded,
                label: 'Buscar',
                selected: _selectedIndex == 1,
                onTap: () => _navigate(context, 1),
              ),
              _SidebarNavItem(
                icon: Icons.library_music_rounded,
                label: 'Sua Biblioteca',
                selected: _selectedIndex == 2,
                onTap: () => _navigate(context, 2),
              ),
              _SidebarNavItem(
                icon: Icons.auto_graph_rounded,
                label: 'Recap',
                selected: _selectedIndex == 3,
                onTap: () => _navigate(context, 3),
              ),
              _SidebarNavItem(
                icon: Icons.person_rounded,
                label: 'Perfil',
                selected: _selectedIndex == 4,
                onTap: () => _navigate(context, 4),
              ),
              _SidebarNavItem(
                icon: Icons.mic_external_on_rounded,
                label: 'Estúdio Criador',
                selected: _selectedIndex == 5,
                onTap: () => _navigate(context, 5),
              ),
              _SidebarNavItem(
                icon: Icons.palette_rounded,
                label: 'Temas & Layout',
                selected: _selectedIndex == 6,
                onTap: () => _navigate(context, 6),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Divider(height: 1),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'PLAYLISTS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: themeState.preset.textSecondary,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Importar Playlist (YouTube / Spotify)',
                          visualDensity: VisualDensity.compact,
                          onPressed: () async {
                            final imported =
                                await showImportPlaylistDialog(context, ref);
                            if (context.mounted && imported != null) {
                              context.go('/library?playlist=${imported.id}');
                            }
                          },
                          icon: const Icon(
                            Icons.cloud_download_outlined,
                            size: 18,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Nova Playlist',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              showCreatePlaylistDialog(context, ref),
                          icon: const Icon(Icons.add_rounded, size: 19),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  itemCount: library!.playlists.length,
                  itemBuilder: (_, index) {
                    final pl = library.playlists[index];
                    final plTracks = library.tracksForPlaylist(pl);
                    return PlaylistContextMenuRegion(
                      playlist: pl,
                      tracks: plTracks,
                      onDelete: () => ref
                          .read(libraryControllerProvider.notifier)
                          .deletePlaylist(pl.id),
                      child: ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        leading: PlaylistCover(
                          playlist: pl,
                          tracks: plTracks,
                          width: 28,
                          height: 28,
                          borderRadius: 7,
                          iconSize: 16,
                        ),
                        title: Text(
                          pl.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5),
                        ),
                        onTap: () => context.go('/library?playlist=${pl.id}'),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      }

      return Scaffold(
        body: Stack(
          children: [
            const AnimatedThemeBackground(),
            Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      ?desktopSidebar,
                      Expanded(
                        child: Column(
                          children: [
                            Container(
                              height: 64,
                              margin: isFloating
                                  ? const EdgeInsets.fromLTRB(6, 12, 12, 6)
                                  : EdgeInsets.zero,
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              decoration: BoxDecoration(
                                color: isFloating
                                    ? themeState.preset.surface
                                        .withValues(alpha: 0.9)
                                    : themeState.preset.background
                                        .withValues(alpha: 0.85),
                                borderRadius: isFloating
                                    ? BorderRadius.circular(18)
                                    : null,
                                border: isFloating
                                    ? Border.all(
                                        color: themeState.preset.border,
                                      )
                                    : Border(
                                        bottom: BorderSide(
                                          color: themeState.preset.border
                                              .withValues(alpha: 0.5),
                                        ),
                                      ),
                              ),
                              child: Row(
                                children: [
                                  if (isMinimal) ...[
                                    const ZynkLogo(size: 32, borderRadius: 9),
                                    const SizedBox(width: 12),
                                    _TopNavPill(
                                      icon: Icons.home_rounded,
                                      label: 'Início',
                                      selected: _selectedIndex == 0,
                                      accent: themeState.accent,
                                      onTap: () => _navigate(context, 0),
                                    ),
                                    _TopNavPill(
                                      icon: Icons.search_rounded,
                                      label: 'Buscar',
                                      selected: _selectedIndex == 1,
                                      accent: themeState.accent,
                                      onTap: () => _navigate(context, 1),
                                    ),
                                    _TopNavPill(
                                      icon: Icons.library_music_rounded,
                                      label: 'Biblioteca',
                                      selected: _selectedIndex == 2,
                                      accent: themeState.accent,
                                      onTap: () => _navigate(context, 2),
                                    ),
                                    _TopNavPill(
                                      icon: Icons.auto_graph_rounded,
                                      label: 'Recap',
                                      selected: _selectedIndex == 3,
                                      accent: themeState.accent,
                                      onTap: () => _navigate(context, 3),
                                    ),
                                    _TopNavPill(
                                      icon: Icons.person_rounded,
                                      label: 'Perfil',
                                      selected: _selectedIndex == 4,
                                      accent: themeState.accent,
                                      onTap: () => _navigate(context, 4),
                                    ),
                                    const SizedBox(width: 10),
                                  ] else
                                    const TopSearchBar(),
                                  const Spacer(),
                                  if (appUpdate != null &&
                                      appUpdate.hasUpdate) ...[
                                    FilledButton.icon(
                                      onPressed: () => showAppUpdateDialog(
                                        context,
                                        ref,
                                        appUpdate,
                                      ),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: themeState.accent,
                                        foregroundColor: Colors.black,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.system_update_alt_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        'Nova v${appUpdate.version}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  FilledButton.tonalIcon(
                                    onPressed: () =>
                                        showZynkJamDialog(context, ref),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: jamInRoom
                                          ? themeState.accent
                                              .withValues(alpha: 0.22)
                                          : null,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                    ),
                                    icon: Icon(
                                      Icons.spatial_audio_off_rounded,
                                      size: 18,
                                      color: jamInRoom
                                          ? themeState.accent
                                          : null,
                                    ),
                                    label: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          jamBadgeText,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5,
                                            color: jamInRoom
                                                ? themeState.accent
                                                : null,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _NotificationBellButton(
                                    isActive: widget.location
                                        .startsWith('/notifications'),
                                    accent: themeState.accent,
                                    surface: themeState.preset.surface,
                                    onPressed: () =>
                                        context.go('/notifications'),
                                  ),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    tooltip: 'Temas & Aparência',
                                    onPressed: () => context.go('/settings'),
                                    icon: Icon(
                                      Icons.palette_outlined,
                                      color: themeState.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _ClickableProfileButton(
                                    displayName:
                                        auth.user?.displayName ?? 'Convidado',
                                    initials: auth.user?.initials ?? 'ZM',
                                    photoUrl: auth.user?.photoUrl,
                                    accent: themeState.accent,
                                    surface: themeState.preset.surfaceElevated,
                                    border: themeState.preset.border,
                                    onOpenProfile: () => context.go('/profile'),
                                    onEditProfile: () =>
                                        showEditProfileDialog(context, ref),
                                    onOpenSettings: () =>
                                        context.go('/settings'),
                                    onOpenRecap: () => context.go('/recap'),
                                    onSignOut: () => ref
                                        .read(authControllerProvider.notifier)
                                        .signOut(),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Container(
                                margin: isFloating
                                    ? const EdgeInsets.fromLTRB(6, 0, 12, 12)
                                    : EdgeInsets.zero,
                                clipBehavior:
                                    isFloating ? Clip.antiAlias : Clip.none,
                                decoration: BoxDecoration(
                                  borderRadius: isFloating
                                      ? BorderRadius.circular(20)
                                      : null,
                                  border: isFloating
                                      ? Border.all(
                                          color: themeState.preset.border
                                              .withValues(alpha: 0.7),
                                        )
                                      : null,
                                  gradient: themeState.shouldAnimateBackground
                                      ? null
                                      : LinearGradient(
                                          colors: [
                                            themeState.accent
                                                .withValues(alpha: 0.08),
                                            themeState.secondaryAccent
                                                .withValues(alpha: 0.03),
                                            themeState.preset.background,
                                          ],
                                          stops: const [0.0, 0.22, 0.55],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomCenter,
                                        ),
                                ),
                                child: Stack(
                                  children: [
                                    widget.child,
                                    const Positioned.fill(
                                      child: YouTubeEmbedDock(
                                        defaultBottomMargin: 18,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (showQueuePanel) const QueuePanel(),
                      if (showLyricsPanel) const LyricsSidePanel(),
                    ],
                  ),
                ),
                const DesktopPlayerBar(),
              ],
            ),
          ],
        ),
      );
    }

    final mobileScaffold = Scaffold(
      appBar: _isInPipMode
          ? null
          : AppBar(
              titleSpacing: 12,
              title: Row(
                children: [
                  const ZynkLogo(size: 28, borderRadius: 8),
                  const SizedBox(width: 8),
                  const Flexible(
                    child: Text(
                      'Zynk Music',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16.5,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Zynk Jam (Ouvir Juntos)',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 38,
                    minHeight: 38,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: () => showZynkJamDialog(context, ref),
                  icon: Icon(
                    Icons.spatial_audio_off_rounded,
                    size: 20,
                    color: jamInRoom ? themeState.accent : null,
                  ),
                ),
                _NotificationBellButton(
                  isActive: widget.location.startsWith('/notifications'),
                  accent: themeState.accent,
                  surface: themeState.preset.surface,
                  compact: true,
                  onPressed: () => context.go('/notifications'),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Mais opções',
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.more_vert_rounded, size: 20),
                  onSelected: (value) {
                    if (value == 'themes') {
                      context.go('/settings');
                    } else if (value == 'pocket') {
                      ref.read(pocketModeProvider.notifier).enable();
                    } else if (value == 'pip') {
                      AndroidPlaybackBridge.enterPip();
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'themes',
                      child: Row(
                        children: [
                          Icon(Icons.palette_outlined, size: 19),
                          SizedBox(width: 10),
                          Text('Temas & Layout'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'pocket',
                      child: Row(
                        children: [
                          Icon(Icons.bedtime_outlined, size: 19),
                          SizedBox(width: 10),
                          Text('Modo Bolso (OLED)'),
                        ],
                      ),
                    ),
                    if (Platform.isAndroid)
                      const PopupMenuItem(
                        value: 'pip',
                        child: Row(
                          children: [
                            Icon(Icons.picture_in_picture_alt_rounded, size: 19),
                            SizedBox(width: 10),
                            Text('Janela flutuante (PiP)'),
                          ],
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 2, right: 10),
                  child: Tooltip(
                    message: 'Seu Perfil & Amigos',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => context.go('/profile'),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: ZynkUserAvatar(
                          photoUrl: auth.user?.photoUrl,
                          initials: auth.user?.initials ?? 'ZM',
                          accent: themeState.accent,
                          radius: 14,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
      body: Stack(
        children: [
          const AnimatedThemeBackground(),
          if (!_isInPipMode)
            Column(
              children: [
                if (layoutStyle == ZynkLayoutStyle.minimal)
                  _MobileTopNavStrip(
                    selectedIndex: _selectedIndex > 3 ? 0 : _selectedIndex,
                    accent: themeState.accent,
                    surface: themeState.preset.surface,
                    border: themeState.preset.border,
                    onSelect: (idx) => _navigate(context, idx),
                  ),
                Expanded(child: widget.child),
              ],
            ),
          Positioned.fill(
            child: YouTubeEmbedDock(
              defaultBottomMargin: _isInPipMode ? 4 : 84,
            ),
          ),
          if (!_isInPipMode)
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: MobileMiniPlayer(),
            ),
        ],
      ),
      bottomNavigationBar: (_isInPipMode || layoutStyle == ZynkLayoutStyle.minimal)
          ? null
          : _MobileStyledNavBar(
              layoutStyle: layoutStyle,
              selectedIndex: _selectedIndex > 3 ? 0 : _selectedIndex,
              accent: themeState.accent,
              surface: themeState.preset.surface,
              border: themeState.preset.border,
              textSecondary: themeState.preset.textSecondary,
              onSelect: (idx) => _navigate(context, idx),
            ),
    );

    if (!pocketMode) return mobileScaffold;
    return Stack(
      children: [
        mobileScaffold,
        const PocketModeOverlay(),
      ],
    );
  }
}

class _CompactRailItem extends StatelessWidget {
  const _CompactRailItem({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? accent.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: SizedBox(
              width: 46,
              height: 44,
              child: Icon(
                icon,
                size: 22,
                color: selected
                    ? accent
                    : Theme.of(context).textTheme.bodySmall?.color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopNavPill extends StatelessWidget {
  const _TopNavPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: selected ? accent.withValues(alpha: 0.16) : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: selected
                      ? accent
                      : Theme.of(context).textTheme.bodySmall?.color,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? accent : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileTopNavStrip extends StatelessWidget {
  const _MobileTopNavStrip({
    required this.selectedIndex,
    required this.accent,
    required this.surface,
    required this.border,
    required this.onSelect,
  });

  final int selectedIndex;
  final Color accent;
  final Color surface;
  final Color border;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.home_rounded, 'Início'),
      (Icons.search_rounded, 'Buscar'),
      (Icons.library_music_rounded, 'Biblioteca'),
      (Icons.auto_graph_rounded, 'Recap'),
    ];
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: surface.withValues(alpha: 0.85),
        border: Border(bottom: BorderSide(color: border.withValues(alpha: 0.6))),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onSelect(i),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: selectedIndex == i
                        ? accent.withValues(alpha: 0.18)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        items[i].$1,
                        size: 15,
                        color: selectedIndex == i ? accent : null,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          items[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: selectedIndex == i
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selectedIndex == i ? accent : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MobileStyledNavBar extends StatelessWidget {
  const _MobileStyledNavBar({
    required this.layoutStyle,
    required this.selectedIndex,
    required this.accent,
    required this.surface,
    required this.border,
    required this.textSecondary,
    required this.onSelect,
  });

  final ZynkLayoutStyle layoutStyle;
  final int selectedIndex;
  final Color accent;
  final Color surface;
  final Color border;
  final Color textSecondary;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    if (layoutStyle == ZynkLayoutStyle.classic) {
      return NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelect,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_outlined),
            selectedIcon: Icon(Icons.search_rounded),
            label: 'Buscar',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music_rounded),
            label: 'Biblioteca',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_graph_outlined),
            selectedIcon: Icon(Icons.auto_graph_rounded),
            label: 'Recap',
          ),
        ],
      );
    }

    const items = [
      (Icons.home_outlined, Icons.home_rounded, 'Início'),
      (Icons.search_outlined, Icons.search_rounded, 'Buscar'),
      (Icons.library_music_outlined, Icons.library_music_rounded, 'Biblioteca'),
      (Icons.auto_graph_outlined, Icons.auto_graph_rounded, 'Recap'),
    ];

    if (layoutStyle == ZynkLayoutStyle.compact) {
      return SafeArea(
        top: false,
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            color: surface,
            border: Border(top: BorderSide(color: border)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              for (var i = 0; i < items.length; i++)
                IconButton(
                  tooltip: items[i].$3,
                  onPressed: () => onSelect(i),
                  icon: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        selectedIndex == i ? items[i].$2 : items[i].$1,
                        size: 22,
                        color: selectedIndex == i ? accent : textSecondary,
                      ),
                      const SizedBox(height: 3),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: selectedIndex == i ? 14 : 0,
                        height: 3,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    // Floating (Glass Pill)
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: surface.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelect(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: selectedIndex == i
                            ? accent.withValues(alpha: 0.2)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            selectedIndex == i ? items[i].$2 : items[i].$1,
                            size: 20,
                            color: selectedIndex == i ? accent : textSecondary,
                          ),
                          if (selectedIndex == i) ...[
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                items[i].$3,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        color: selected ? accent.withValues(alpha: 0.16) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 21,
                  color: selected ? accent : Theme.of(context).textTheme.bodySmall?.color,
                ),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? accent : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClickableProfileButton extends StatefulWidget {
  const _ClickableProfileButton({
    required this.displayName,
    required this.initials,
    required this.photoUrl,
    required this.accent,
    required this.surface,
    required this.border,
    required this.onOpenProfile,
    required this.onEditProfile,
    required this.onOpenSettings,
    required this.onOpenRecap,
    required this.onSignOut,
  });

  final String displayName;
  final String initials;
  final String? photoUrl;
  final Color accent;
  final Color surface;
  final Color border;
  final VoidCallback onOpenProfile;
  final VoidCallback onEditProfile;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenRecap;
  final VoidCallback onSignOut;

  @override
  State<_ClickableProfileButton> createState() => _ClickableProfileButtonState();
}

class _ClickableProfileButtonState extends State<_ClickableProfileButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: PopupMenuButton<String>(
        tooltip: 'Menu do perfil',
        offset: const Offset(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        onSelected: (value) {
          switch (value) {
            case 'profile': widget.onOpenProfile();
            case 'edit': widget.onEditProfile();
            case 'settings': widget.onOpenSettings();
            case 'recap': widget.onOpenRecap();
            case 'logout': widget.onSignOut();
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'profile',
            child: Row(
              children: [
                Icon(Icons.person_rounded, size: 18),
                SizedBox(width: 10),
                Text('Ver meu perfil', style: TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'edit',
            child: Row(
              children: [
                Icon(Icons.edit_rounded, size: 18),
                SizedBox(width: 10),
                Text('Editar perfil (foto & nome)', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'recap',
            child: Row(
              children: [
                Icon(Icons.auto_graph_rounded, size: 18),
                SizedBox(width: 10),
                Text('Meu Recap'),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'settings',
            child: Row(
              children: [
                Icon(Icons.palette_rounded, size: 18),
                SizedBox(width: 10),
                Text('Temas & Ajustes'),
              ],
            ),
          ),
          PopupMenuDivider(height: 8),
          PopupMenuItem(
            value: 'logout',
            child: Row(
              children: [
                Icon(Icons.logout_rounded, size: 18, color: Color(0xFFFF5C77)),
                SizedBox(width: 10),
                Text('Sair / Trocar conta', style: TextStyle(color: Color(0xFFFF5C77), fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(6, 5, 10, 5),
          decoration: BoxDecoration(
            color: _hovered ? widget.accent.withValues(alpha: 0.14) : widget.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: _hovered ? widget.accent : widget.border,
              width: _hovered ? 1.4 : 1.0,
            ),
            boxShadow: _hovered ? [BoxShadow(color: widget.accent.withValues(alpha: 0.2), blurRadius: 12, offset: const Offset(0, 3))] : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ZynkUserAvatar(
                photoUrl: widget.photoUrl,
                initials: widget.initials,
                accent: widget.accent,
                radius: 14,
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: Text(
                  widget.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: _hovered ? widget.accent : null),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationBellButton extends ConsumerWidget {
  const _NotificationBellButton({
    required this.isActive,
    required this.accent,
    required this.surface,
    required this.onPressed,
    this.compact = false,
  });

  final bool isActive;
  final Color accent;
  final Color surface;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(
      notificationsProvider.select((s) => s.unreadCount),
    );
    final badgeLabel = unread > 99 ? '99+' : '$unread';
    final onAccent =
        accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;

    return IconButton(
      tooltip: unread > 0 ? 'Notificações ($unread)' : 'Notificações',
      visualDensity: compact ? VisualDensity.compact : null,
      constraints: compact
          ? const BoxConstraints(minWidth: 36, minHeight: 36)
          : null,
      padding: compact ? EdgeInsets.zero : null,
      onPressed: onPressed,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(
            isActive || unread > 0
                ? Icons.notifications_rounded
                : Icons.notifications_outlined,
            size: compact ? 20 : 22,
            color: (isActive || unread > 0) ? accent : null,
          ),
          if (unread > 0)
            Positioned(
              right: compact ? -5 : -6,
              top: compact ? -5 : -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: surface, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    color: onAccent,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
