import 'dart:convert';
import 'dart:io' show Platform;

import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme_presets.dart';
import '../../../app/theme/zynk_theme.dart';
import '../../../core/widgets/update_dialog.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../core/widgets/zynk_logo.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../auth/controller/auth_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isCheckingUpdate = false;
  bool _isSendingFeedback = false;
  String _feedbackCategory = 'Sugestão';
  final _feedbackCtrl = TextEditingController();

  @override
  void dispose() {
    _feedbackCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitFeedback() async {
    final msg = _feedbackCtrl.text.trim();
    if (msg.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Escreva uma mensagem um pouco maior para enviar.'),
        ),
      );
      return;
    }
    setState(() => _isSendingFeedback = true);
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final user = ref.read(authControllerProvider).user;
      final platform = Platform.isAndroid
          ? 'Android'
          : (Platform.isWindows ? 'Windows' : Platform.operatingSystem);
      final resp = await http
          .post(
            Uri.parse('$baseUrl/api/feedback'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'userId': user?.id,
              'userName': user?.displayName ?? 'Anônimo',
              'category': _feedbackCategory,
              'message': msg,
              'platform': platform,
              'appVersion': kCurrentAppVersion,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        _feedbackCtrl.clear();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Feedback enviado para o criador do Zynk Music! Obrigado!'),
            ),
          );
        }
      } else {
        throw Exception('Erro ao enviar (HTTP ${resp.statusCode})');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível enviar agora. Tente novamente.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSendingFeedback = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(zynkThemeProvider);
    final themeNotifier = ref.read(zynkThemeProvider.notifier);
    final auth = ref.watch(authControllerProvider);
    final versionAsync = ref.watch(appVersionProvider);
    final user = auth.user;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 120),
      children: [
        Text(
          'Temas & Layout',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 6),
        Text(
          'Personalize o visual, os temas animados e o estilo de layout do Zynk Music.',
          style: TextStyle(color: themeState.preset.textSecondary),
        ),
        const SizedBox(height: 20),

        // Quick jump to dedicated Profile & Social screen
        Card(
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: ZynkUserAvatar(
              photoUrl: user?.photoUrl,
              initials: user?.initials ?? 'ZM',
              accent: themeState.accent,
              radius: 22,
            ),
            title: Text(
              user?.displayName ?? 'Seu Perfil',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              'Perfil, seguidores, amigos e sincronização na nuvem agora têm aba própria',
              style: TextStyle(
                fontSize: 12.5,
                color: themeState.preset.textSecondary,
              ),
            ),
            trailing: FilledButton.tonalIcon(
              onPressed: () => context.go('/profile'),
              icon: const Icon(Icons.person_rounded, size: 17),
              label: const Text('Abrir Perfil'),
            ),
          ),
        ),
        const SizedBox(height: 24),

        // 2. Layout Style Picker (4 interactive visual layouts!)
        Text(
          'Estilo de Layout',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          'Escolha a estrutura de navegação que você mais curte — muda na hora no PC e celular.',
          style: TextStyle(
            fontSize: 13,
            color: themeState.preset.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 960
                ? 4
                : (constraints.maxWidth >= 560 ? 2 : 1);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: ZynkLayoutStyle.values.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 138,
              ),
              itemBuilder: (context, index) {
                final style = ZynkLayoutStyle.values[index];
                final selected = themeState.layoutStyle == style;
                return _LayoutStyleCard(
                  style: style,
                  selected: selected,
                  accent: themeState.accent,
                  preset: themeState.preset,
                  onTap: () => themeNotifier.setLayoutStyle(style),
                );
              },
            );
          },
        ),
        const SizedBox(height: 26),

        // 3. Animated Themes Gallery (Ultra-light GPU ambient)
        Row(
          children: [
            Text(
              'Temas Animados',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: themeState.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: themeState.accent.withValues(alpha: 0.45),
                ),
              ),
              child: Text(
                'ULTRA-LEVE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: themeState.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Fundos vivos suaves na GPU sem pesar no PC nem gastar bateria no celular.',
          style: TextStyle(
            fontSize: 13,
            color: themeState.preset.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        _buildThemeGrid(
          presets: ZynkThemePresets.animated,
          themeState: themeState,
          themeNotifier: themeNotifier,
        ),
        const SizedBox(height: 24),

        // 4. Classic Theme Presets Gallery
        Text(
          'Temas Clássicos',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        _buildThemeGrid(
          presets: ZynkThemePresets.classic,
          themeState: themeState,
          themeNotifier: themeNotifier,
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
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Animações suaves nos temas animados'),
                  subtitle: const Text(
                    'Desative se quiser economia máxima de bateria mantendo as cores do tema.',
                  ),
                  value: themeState.enableThemeAnimations,
                  onChanged: themeNotifier.setThemeAnimations,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),

        // 4. Feedback to App Creator (subtle, right above About & Updates)
        Text(
          'Feedback ao Criador',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Achou um bug, uma música errada ou tem alguma ideia nova? Envie direto para o criador do Zynk Music:',
                  style: TextStyle(
                    fontSize: 13,
                    color: themeState.preset.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final cat in const [
                      'Sugestão',
                      'Bug / Erro',
                      'Música Errada',
                      'Elogio',
                    ])
                      ChoiceChip(
                        label: Text(cat),
                        selected: _feedbackCategory == cat,
                        onSelected: (_) =>
                            setState(() => _feedbackCategory = cat),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _feedbackCtrl,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    hintText: 'Conte o que podemos melhorar ou qual música deu problema...',
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _isSendingFeedback ? null : _submitFeedback,
                    icon: _isSendingFeedback
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded, size: 17),
                    label: const Text('Enviar feedback'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),

        // 5. About & App Updates (for continuous updates & maintenance)
        Text('Sobre & Atualizações',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 540;
                final statusWidget = versionAsync.when(
                  loading: () => Text(
                    'Versão $kCurrentAppVersion • Verificando atualizações...',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: themeState.preset.textSecondary,
                    ),
                  ),
                  error: (_, _) => Text(
                    'Versão $kCurrentAppVersion',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: themeState.preset.textSecondary,
                    ),
                  ),
                  data: (info) {
                    if (info != null && info.hasUpdate) {
                      return Text(
                        'Versão $kCurrentAppVersion • Nova versão ${info.version} disponível!',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: themeState.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    }
                    return Text(
                      'Versão $kCurrentAppVersion • Você está na versão mais recente',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: themeState.preset.textSecondary,
                      ),
                    );
                  },
                );

                final info = versionAsync.value;
                final Widget actionButton = (info != null && info.hasUpdate)
                    ? FilledButton.icon(
                        onPressed: () =>
                            showAppUpdateDialog(context, ref, info),
                        icon: const Icon(
                          Icons.system_update_alt_rounded,
                          size: 18,
                        ),
                        label: Text('Ver novidades (v${info.version})'),
                      )
                    : OutlinedButton.icon(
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
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Verificar atualizações'),
                      );

                final headerRow = Row(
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
                          statusWidget,
                        ],
                      ),
                    ),
                  ],
                );

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      headerRow,
                      const SizedBox(height: 14),
                      actionButton,
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: headerRow),
                    const SizedBox(width: 12),
                    actionButton,
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildThemeGrid({
    required List<ZynkThemePreset> presets,
    required ZynkThemeState themeState,
    required ZynkThemeNotifier themeNotifier,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 960
            ? 4
            : (constraints.maxWidth >= 600 ? 2 : 1);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: presets.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 146,
          ),
          itemBuilder: (context, index) {
            final preset = presets[index];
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
                            color: preset.defaultAccent.withValues(alpha: 0.26),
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
                              width: 26,
                              color: preset.surfaceElevated,
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 5,
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: preset.defaultAccent,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Container(
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: preset.textSecondary
                                          .withValues(alpha: 0.4),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: preset.textSecondary
                                          .withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(4),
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
                                          .withValues(alpha: 0.34),
                                      preset.secondaryAccent
                                          .withValues(alpha: 0.18),
                                      preset.background,
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                ),
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        if (preset.isAnimated)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 5,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: preset.defaultAccent
                                                  .withValues(alpha: 0.22),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.auto_awesome_rounded,
                                                  size: 10,
                                                  color: preset.defaultAccent,
                                                ),
                                                const SizedBox(width: 3),
                                                Text(
                                                  'VIVO',
                                                  style: TextStyle(
                                                    fontSize: 8.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: preset.defaultAccent,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          )
                                        else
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
    );
  }
}

class _LayoutStyleCard extends StatelessWidget {
  const _LayoutStyleCard({
    required this.style,
    required this.selected,
    required this.accent,
    required this.preset,
    required this.onTap,
  });

  final ZynkLayoutStyle style;
  final bool selected;
  final Color accent;
  final ZynkThemePreset preset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: preset.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? accent : preset.border,
            width: selected ? 2.2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.22),
                    blurRadius: 16,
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
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: preset.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: preset.border.withValues(alpha: 0.65),
                  ),
                ),
                child: _buildWireframe(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    style.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: selected ? accent : preset.textPrimary,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle_rounded, color: accent, size: 16),
              ],
            ),
            Text(
              style.subtitle,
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
  }

  Widget _buildWireframe() {
    final dim = preset.textSecondary.withValues(alpha: 0.25);
    final panel = preset.surfaceElevated;

    switch (style) {
      case ZynkLayoutStyle.classic:
        return Row(
          children: [
            Container(
              width: 30,
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(5),
              ),
              padding: const EdgeInsets.all(4),
              child: Column(
                children: [
                  Container(height: 4, color: accent),
                  const SizedBox(height: 4),
                  Container(height: 3, color: dim),
                  const SizedBox(height: 3),
                  Container(height: 3, color: dim),
                ],
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: panel.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ],
        );
      case ZynkLayoutStyle.compact:
        return Row(
          children: [
            Container(
              width: 14,
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(5),
              ),
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 3),
              child: Column(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dim,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dim,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: panel.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ],
        );
      case ZynkLayoutStyle.floating:
        return Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 24,
                    margin: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: accent.withValues(alpha: 0.5)),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: panel.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              height: 7,
              margin: const EdgeInsets.fromLTRB(12, 3, 12, 0),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ],
        );
      case ZynkLayoutStyle.minimal:
        return Column(
          children: [
            Container(
              height: 11,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Row(
                children: [
                  Container(
                    width: 14,
                    height: 4,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(width: 12, height: 4, color: dim),
                  const SizedBox(width: 4),
                  Container(width: 12, height: 4, color: dim),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: panel.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ],
        );
    }
  }
}
