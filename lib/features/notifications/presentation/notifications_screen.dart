import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/controller/auth_controller.dart';
import '../controller/notifications_controller.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(notificationsProvider.notifier).refresh(silent: false);
    });
  }

  String _formatRelativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'agora';
    if (diff.inMinutes < 60) return 'há ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'há ${diff.inHours} h';
    if (diff.inDays < 7) return 'há ${diff.inDays} d';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'follow':
        return Icons.person_add_alt_1_rounded;
      case 'follow_back':
        return Icons.people_alt_rounded;
      case 'collab_join':
        return Icons.group_add_rounded;
      case 'collab_track':
        return Icons.playlist_add_rounded;
      case 'creator_track':
        return Icons.music_note_rounded;
      case 'jam_host':
        return Icons.spatial_audio_off_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  String _initialsFor(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'Z';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final notifState = ref.watch(notificationsProvider);
    final themeState = ref.watch(zynkThemeProvider);
    final accent = themeState.accent;
    final canSync = auth.user?.canSyncCloud == true;

    return RefreshIndicator(
      color: accent,
      onRefresh: () =>
          ref.read(notificationsProvider.notifier).refresh(silent: false),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 120),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_rounded, color: accent, size: 28),
                  const SizedBox(width: 10),
                  Text(
                    'Notificações',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  if (notifState.unreadCount > 0) ...[
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        '${notifState.unreadCount} novas',
                        style: TextStyle(
                          color: accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (canSync && notifState.items.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (notifState.unreadCount > 0)
                      FilledButton.tonalIcon(
                        onPressed: () => ref
                            .read(notificationsProvider.notifier)
                            .markAllAsRead(),
                        icon: const Icon(Icons.done_all_rounded, size: 18),
                        label: const Text('Marcar todas como lidas'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          ref.read(notificationsProvider.notifier).clearAll(),
                      icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                      label: const Text('Limpar'),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 18),
          if (!canSync)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 46,
                      color: accent.withValues(alpha: 0.8),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Entre com sua conta Google para receber notificações',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Você será avisado aqui dentro do app quando alguém seguir você, seguir de volta, entrar em playlists colaborativas ou lançar músicas novas.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            )
          else if (notifState.isLoading && notifState.items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (notifState.items.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 48,
                      color: accent.withValues(alpha: 0.75),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Tudo tranquilo por aqui',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Quando alguém seguir você, seguir de volta, adicionar faixas em playlists colaborativas ou passar o Host na Jam, vai aparecer aqui.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            )
          else
            ...notifState.items.map((n) {
              final unread = !n.isRead;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: unread
                      ? accent.withValues(alpha: 0.11)
                      : themeState.preset.surfaceElevated.withValues(
                          alpha: 0.65,
                        ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: unread
                        ? accent.withValues(alpha: 0.45)
                        : themeState.preset.border,
                  ),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  leading: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ZynkUserAvatar(
                        photoUrl: n.actorPhotoUrl,
                        initials: _initialsFor(n.actorName),
                        accent: accent,
                        radius: 22,
                      ),
                      Positioned(
                        right: -3,
                        bottom: -3,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: themeState.preset.surface,
                              width: 1.5,
                            ),
                          ),
                          child: Icon(
                            _iconForType(n.type),
                            size: 11,
                            color: accent.computeLuminance() > 0.55
                                ? Colors.black
                                : Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  title: Row(
                    children: [
                      if (unread)
                        Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(right: 7),
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          n.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight:
                                unread ? FontWeight.w800 : FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatRelativeTime(n.createdAt),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      n.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: 'Remover',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => ref
                        .read(notificationsProvider.notifier)
                        .deleteNotification(n.id),
                  ),
                  onTap: () {
                    if (unread) {
                      ref
                          .read(notificationsProvider.notifier)
                          .markAsRead(n.id);
                    }
                    final route = n.targetRoute;
                    if (route != null && route.startsWith('/')) {
                      context.go(route);
                    }
                  },
                ),
              );
            }),
        ],
      ),
    );
  }
}
