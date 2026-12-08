import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/theme_presets.dart';
import '../../../app/theme/zynk_theme.dart';
import '../../../core/widgets/zynk_logo.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../../services/sync/cloud_sync_service.dart';
import '../../auth/controller/auth_controller.dart';
import '../../library/controller/library_controller.dart';
import '../../recap/controller/recap_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isCloudSyncing = false;
  bool _isCheckingUpdate = false;

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(zynkThemeProvider);
    final themeNotifier = ref.read(zynkThemeProvider.notifier);
    final auth = ref.watch(authControllerProvider);
    final cloudSync = ref.watch(cloudSyncProvider);
    final versionAsync = ref.watch(appVersionProvider);
    final user = auth.user;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 120),
      children: [
        Text(
          'Temas & Ajustes',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 6),
        Text(
          'Personalize o visual do Zynk Music e gerencie sua conta.',
          style: TextStyle(color: themeState.preset.textSecondary),
        ),
        const SizedBox(height: 24),

        // 1. Account & Cloud Sync (Clean, zero URLs or keys!)
        Text('Sua Conta', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _UserAvatar(
                      photoUrl: user?.photoUrl,
                      initials: user?.initials ?? 'ZM',
                      accent: themeState.accent,
                      radius: 26,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user?.displayName ?? 'Convidado',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            user?.subtitle ?? '',
                            style: TextStyle(
                              fontSize: 13,
                              color: themeState.preset.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          ref.read(authControllerProvider.notifier).signOut(),
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('Sair / Trocar conta'),
                    ),
                  ],
                ),
                const Divider(height: 28),
                Row(
                  children: [
                    Icon(
                      Icons.cloud_sync_rounded,
                      size: 20,
                      color: themeState.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Sincronização na Nuvem',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            user?.canSyncCloud == true
                                ? (cloudSync.lastSyncedAt != null
                                    ? 'Último backup em ${DateFormat('dd/MM/yyyy HH:mm').format(cloudSync.lastSyncedAt!)}'
                                    : 'Salve suas playlists, curtidas e Recap para usar no PC e celular.')
                                : 'Entre com Google ou Telefone para sincronizar sua biblioteca entre dispositivos.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: themeState.preset.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed:
                          (_isCloudSyncing || user == null || !user.canSyncCloud)
                              ? null
                              : () async {
                                  setState(() => _isCloudSyncing = true);
                                  try {
                                    final res = await ref
                                        .read(cloudSyncProvider.notifier)
                                        .uploadBackup(user);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Biblioteca salva na nuvem: ${res.playlists} playlists e ${res.tracks} músicas!',
                                          ),
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            e
                                                .toString()
                                                .replaceFirst('Exception: ', ''),
                                          ),
                                        ),
                                      );
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _isCloudSyncing = false);
                                    }
                                  }
                                },
                      icon: _isCloudSyncing
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_upload_rounded, size: 18),
                      label: const Text('Salvar na Nuvem'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed:
                          (_isCloudSyncing || user == null || !user.canSyncCloud)
                              ? null
                              : () async {
                                  setState(() => _isCloudSyncing = true);
                                  try {
                                    final res = await ref
                                        .read(cloudSyncProvider.notifier)
                                        .restoreBackup(user);
                                    await ref
                                        .read(libraryControllerProvider.notifier)
                                        .refresh();
                                    ref.invalidate(recapControllerProvider);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Restaurado: ${res.playlists} playlists e ${res.tracks} músicas!',
                                          ),
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            e
                                                .toString()
                                                .replaceFirst('Exception: ', ''),
                                          ),
                                        ),
                                      );
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _isCloudSyncing = false);
                                    }
                                  }
                                },
                      icon: const Icon(Icons.cloud_download_rounded, size: 18),
                      label: const Text('Restaurar da Nuvem'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),

        // 2. Theme Presets Gallery
        Text('Galeria de Temas', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 960
                ? 4
                : (constraints.maxWidth >= 600 ? 2 : 1);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: ZynkThemePresets.all.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 142,
              ),
              itemBuilder: (context, index) {
                final preset = ZynkThemePresets.all[index];
                final selected = themeState.preset.id == preset.id;
                return InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => themeNotifier.setPreset(preset),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: preset.background,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: selected ? preset.defaultAccent : preset.border,
                        width: selected ? 2.2 : 1,
                      ),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color:
                                    preset.defaultAccent.withValues(alpha: 0.26),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ]
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: preset.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: preset.border.withValues(alpha: 0.7),
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Row(
                              children: [
                                Container(
                                  width: 28,
                                  color: preset.surfaceElevated,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                    horizontal: 6,
                                  ),
                                  child: Column(
                                    children: [
                                      Container(
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color: preset.defaultAccent,
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Container(
                                        height: 4,
                                        decoration: BoxDecoration(
                                          color: preset.textSecondary
                                              .withValues(alpha: 0.4),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Container(
                                        height: 4,
                                        decoration: BoxDecoration(
                                          color: preset.textSecondary
                                              .withValues(alpha: 0.25),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          preset.defaultAccent
                                              .withValues(alpha: 0.28),
                                          preset.secondaryAccent
                                              .withValues(alpha: 0.14),
                                          preset.background,
                                        ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                    ),
                                    padding: const EdgeInsets.all(8),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 34,
                                              height: 6,
                                              decoration: BoxDecoration(
                                                color: preset.textPrimary
                                                    .withValues(alpha: 0.85),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                            ),
                                            const Spacer(),
                                            if (selected)
                                              Icon(
                                                Icons.check_circle_rounded,
                                                color: preset.defaultAccent,
                                                size: 16,
                                              ),
                                          ],
                                        ),
                                        Row(
                                          children: [
                                            Container(
                                              width: 18,
                                              height: 18,
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [
                                                    preset.defaultAccent,
                                                    preset.secondaryAccent,
                                                  ],
                                                ),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Container(
                                                height: 4,
                                                decoration: BoxDecoration(
                                                  color: preset.defaultAccent
                                                      .withValues(alpha: 0.55),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          preset.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: preset.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          preset.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: preset.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
        const SizedBox(height: 22),

        // 3. Custom Accent + Dynamic Player Toggle
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cor de destaque personalizada',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ...ZynkThemePresets.customAccentSwatches.map((color) {
                      final isSelected =
                          themeState.accent.toARGB32() == color.toARGB32();
                      return InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () => themeNotifier.setCustomAccent(color),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                          child: isSelected
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: Colors.black,
                                )
                              : null,
                        ),
                      );
                    }),
                    TextButton(
                      onPressed: () => themeNotifier.setCustomAccent(null),
                      child: const Text('Padrão do tema'),
                    ),
                  ],
                ),
                const Divider(height: 28),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cor dinâmica da capa no Player'),
                  subtitle: const Text(
                    'Adapta o gradiente da tela Agora Tocando à cor da música atual.',
                  ),
                  value: themeState.dynamicPlayerColor,
                  onChanged: themeNotifier.setDynamicPlayerColor,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),

        // 4. About & App Updates (for continuous updates & maintenance)
        Text('Sobre & Atualizações',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                const ZynkLogo(size: 46, borderRadius: 13),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Zynk Music',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      versionAsync.when(
                        loading: () => Text(
                          'Versão $kCurrentAppVersion • Verificando atualizações...',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: themeState.preset.textSecondary,
                          ),
                        ),
                        error: (_, _) => Text(
                          'Versão $kCurrentAppVersion',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: themeState.preset.textSecondary,
                          ),
                        ),
                        data: (info) {
                          if (info != null && info.hasUpdate) {
                            return Text(
                              'Nova versão ${info.version} disponível! ${info.releaseNotes}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: themeState.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            );
                          }
                          return Text(
                            'Versão $kCurrentAppVersion • Você está na versão mais recente',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: themeState.preset.textSecondary,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Builder(
                  builder: (context) {
                    final info = versionAsync.value;
                    if (info != null &&
                        info.hasUpdate &&
                        info.downloadUrlForCurrentPlatform.isNotEmpty) {
                      return FilledButton.icon(
                        onPressed: () => launchUrl(
                          Uri.parse(info.downloadUrlForCurrentPlatform),
                          mode: LaunchMode.externalApplication,
                        ),
                        icon: const Icon(Icons.system_update_alt_rounded,
                            size: 18),
                        label: Text('Atualizar (${info.version})'),
                      );
                    }
                    return OutlinedButton.icon(
                      onPressed: _isCheckingUpdate
                          ? null
                          : () async {
                              setState(() => _isCheckingUpdate = true);
                              ref.invalidate(appVersionProvider);
                              await Future<void>.delayed(
                                const Duration(milliseconds: 600),
                              );
                              if (mounted) {
                                setState(() => _isCheckingUpdate = false);
                              }
                            },
                      icon: _isCheckingUpdate
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Verificar atualizações'),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar({
    required this.photoUrl,
    required this.initials,
    required this.accent,
    required this.radius,
  });

  final String? photoUrl;
  final String initials;
  final Color accent;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = photoUrl != null && photoUrl!.startsWith('http');
    return CircleAvatar(
      radius: radius,
      backgroundColor: accent.withValues(alpha: 0.2),
      backgroundImage: hasPhoto ? NetworkImage(photoUrl!) : null,
      child: hasPhoto
          ? null
          : Text(
              initials,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: radius * 0.65,
                color: accent,
              ),
            ),
    );
  }
}
