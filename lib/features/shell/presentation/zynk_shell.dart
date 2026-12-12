import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/widgets/playlist_cover.dart';
import '../../../core/widgets/track_action_menu.dart';
import '../../../core/widgets/update_dialog.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../core/widgets/zynk_logo.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../auth/controller/auth_controller.dart';
import '../../auth/presentation/edit_profile_dialog.dart';
import '../../jam/controller/jam_controller.dart';
import '../../jam/presentation/jam_dialog.dart';
import '../../library/controller/library_controller.dart';
import '../../library/presentation/import_playlist_dialog.dart';
import '../../player/controller/player_controller.dart';
import '../../player/presentation/lyrics_view.dart';
import '../../player/presentation/player_bar.dart';
import '../../player/presentation/queue_panel.dart';
import '../../player/presentation/youtube_embed_dock.dart';
import '../../search/presentation/top_search_bar.dart';

class ZynkShell extends ConsumerWidget {
  const ZynkShell({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  int get _selectedIndex {
    if (location.startsWith('/search')) return 1;
    if (location.startsWith('/library')) return 2;
    if (location.startsWith('/recap')) return 3;
    if (location.startsWith('/settings')) return 4;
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
        context.go('/settings');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 900;
    final themeState = ref.watch(zynkThemeProvider);
    final rightPanels = ref.watch(
      playerControllerProvider
          .select((s) => (s.showQueuePanel, s.showLyricsPanel)),
    );
    final showQueuePanel = rightPanels.$1;
    final showLyricsPanel = rightPanels.$2;
    final library = ref.watch(libraryControllerProvider);
    final auth = ref.watch(authControllerProvider);
    final jam = ref.watch(jamControllerProvider);
    final appUpdate = ref.watch(appVersionProvider).value;

    if (shouldAutoPromptUpdate(appUpdate)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          showAppUpdateDialog(context, ref, appUpdate!);
        }
      });
    }

    if (isDesktop) {
      return Scaffold(
        body: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  // Spotify-style Left Sidebar
                  Container(
                    width: 248,
                    decoration: BoxDecoration(
                      color: themeState.preset.surface,
                      border: Border(
                        right: BorderSide(color: themeState.preset.border),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Brand header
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
                          icon: Icons.palette_rounded,
                          label: 'Temas & Ajustes',
                          selected: _selectedIndex == 4,
                          onTap: () => _navigate(context, 4),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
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
                                          await showImportPlaylistDialog(
                                        context,
                                        ref,
                                      );
                                      if (context.mounted && imported != null) {
                                        context.go(
                                          '/library?playlist=${imported.id}',
                                        );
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
                            itemCount: library.playlists.length,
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
                                  onTap: () =>
                                      context.go('/library?playlist=${pl.id}'),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Center column: TopBar (YT Music feel) + Active Screen
                  Expanded(
                    child: Column(
                      children: [
                        Container(
                          height: 64,
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          decoration: BoxDecoration(
                            color: themeState.preset.background,
                            border: Border(
                              bottom: BorderSide(
                                color: themeState.preset.border
                                    .withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              const TopSearchBar(),
                              const Spacer(),
                              if (appUpdate != null && appUpdate.hasUpdate) ...[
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
                                onPressed: () => showZynkJamDialog(context, ref),
                                style: FilledButton.styleFrom(
                                  backgroundColor: jam.isInRoom
                                      ? themeState.accent.withValues(alpha: 0.22)
                                      : null,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                ),
                                icon: Icon(
                                  Icons.spatial_audio_off_rounded,
                                  size: 18,
                                  color: jam.isInRoom ? themeState.accent : null,
                                ),
                                label: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      jam.isInRoom
                                          ? '${jam.roomCode} • ${jam.members.length}'
                                          : 'Zynk Jam',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                        color: jam.isInRoom
                                            ? themeState.accent
                                            : null,
                                      ),
                                    ),
                                    if (jam.isInRoom &&
                                        jam.members.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        width: (jam.members.take(3).length * 14.0) + 10,
                                        height: 22,
                                        child: Stack(
                                          children: [
                                            for (var i = 0;
                                                i < jam.members.take(3).length;
                                                i++)
                                              Positioned(
                                                left: i * 14.0,
                                                child: ZynkUserAvatar(
                                                  photoUrl:
                                                      jam.members[i].photoUrl,
                                                  initials:
                                                      jam.members[i].initials,
                                                  accent: themeState.accent,
                                                  radius: 10,
                                                  borderColor: themeState
                                                      .preset.surface,
                                                  borderWidth: 1.5,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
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
                                onEditProfile: () =>
                                    showEditProfileDialog(context, ref),
                                onOpenSettings: () => context.go('/settings'),
                                onOpenRecap: () => context.go('/recap'),
                                onSignOut: () => ref
                                    .read(authControllerProvider.notifier)
                                    .signOut(),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  themeState.accent.withValues(alpha: 0.08),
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
                                child,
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

                  // Collapsible Right Panels (Queue or Karaoke Lyrics)
                  if (showQueuePanel) const QueuePanel(),
                  if (showLyricsPanel) const LyricsSidePanel(),
                ],
              ),
            ),
            const DesktopPlayerBar(),
          ],
        ),
      );
    }

    // Mobile layout (Android / narrow screens)
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const ZynkLogo(size: 32, borderRadius: 9),
            const SizedBox(width: 10),
            const Text(
              'Zynk Music',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Zynk Jam (Ouvir Juntos)',
            onPressed: () => showZynkJamDialog(context, ref),
            icon: Icon(
              Icons.spatial_audio_off_rounded,
              color: jam.isInRoom ? themeState.accent : null,
            ),
          ),
          IconButton(
            tooltip: 'Temas & Ajustes',
            onPressed: () => context.go('/settings'),
            icon: const Icon(Icons.palette_outlined),
          ),
        ],
      ),
      body: Stack(
        children: [
          child,
          const Positioned.fill(
            child: YouTubeEmbedDock(defaultBottomMargin: 84),
          ),
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MobileMiniPlayer(),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex > 3 ? 0 : _selectedIndex,
        onDestinationSelected: (idx) => _navigate(context, idx),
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
                  color: selected
                      ? accent
                      : Theme.of(context).textTheme.bodySmall?.color,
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
  final VoidCallback onEditProfile;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenRecap;
  final VoidCallback onSignOut;

  @override
  State<_ClickableProfileButton> createState() =>
      _ClickableProfileButtonState();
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
            case 'edit':
              widget.onEditProfile();
            case 'settings':
              widget.onOpenSettings();
            case 'recap':
              widget.onOpenRecap();
            case 'logout':
              widget.onSignOut();
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'edit',
            child: Row(
              children: [
                Icon(Icons.edit_rounded, size: 18),
                SizedBox(width: 10),
                Text(
                  'Editar perfil (foto & nome)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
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
                Icon(
                  Icons.logout_rounded,
                  size: 18,
                  color: Color(0xFFFF5C77),
                ),
                SizedBox(width: 10),
                Text(
                  'Sair / Trocar conta',
                  style: TextStyle(
                    color: Color(0xFFFF5C77),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(6, 5, 10, 5),
          decoration: BoxDecoration(
            color: _hovered
                ? widget.accent.withValues(alpha: 0.14)
                : widget.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: _hovered ? widget.accent : widget.border,
              width: _hovered ? 1.4 : 1.0,
            ),
            boxShadow: _hovered
                ? [
                    BoxShadow(
                      color: widget.accent.withValues(alpha: 0.2),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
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
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: _hovered ? widget.accent : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
