import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/widgets/zynk_logo.dart';
import '../controller/auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

enum _LoginTab { main, phone }

class _LoginScreenState extends ConsumerState<LoginScreen> {
  _LoginTab _tab = _LoginTab.main;

  final _guestNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController(text: '+55 ');
  final _phoneNameCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _otpSent = false;
  String _sentToPhone = '';

  @override
  void dispose() {
    _guestNameCtrl.dispose();
    _phoneCtrl.dispose();
    _phoneNameCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(zynkThemeProvider);
    final authState = ref.watch(authControllerProvider);
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 900;

    return Scaffold(
      body: Stack(
        children: [
          Positioned(
            top: -120,
            left: -80,
            child: Container(
              width: 420,
              height: 420,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    themeState.accent.withValues(alpha: 0.22),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -140,
            right: -60,
            child: Container(
              width: 420,
              height: 420,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    themeState.secondaryAccent.withValues(alpha: 0.16),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: isDesktop
                ? Row(
                    children: [
                      Expanded(
                        flex: 6,
                        child: _HeroShowcase(themeState: themeState),
                      ),
                      Expanded(
                        flex: 5,
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(32),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: _buildAuthCard(
                                  context, themeState, authState),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 28,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 430),
                        child: Column(
                          children: [
                            _BrandLogo(
                              accent: themeState.accent,
                              centered: true,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Suas músicas, playlists, letras e Zynk Jam em um só lugar',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: themeState.preset.textSecondary,
                                  ),
                            ),
                            const SizedBox(height: 28),
                            _buildAuthCard(context, themeState, authState),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuthCard(
    BuildContext context,
    ZynkThemeState themeState,
    AuthState authState,
  ) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: themeState.preset.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: themeState.preset.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_tab != _LoginTab.main && !authState.isWaitingGoogleBrowser)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  ref.read(authControllerProvider.notifier).clearError();
                  setState(() {
                    _tab = _LoginTab.main;
                    _otpSent = false;
                    _otpCtrl.clear();
                  });
                },
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Voltar às opções'),
              ),
            ),
          if (authState.isWaitingGoogleBrowser)
            ..._buildWaitingGoogleBrowser(context, themeState)
          else if (_tab == _LoginTab.main)
            ..._buildMainOptions(context, themeState, authState)
          else
            ..._buildPhoneFlow(context, themeState, authState),
          if (authState.errorMessage != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                authState.errorMessage!,
                style: const TextStyle(
                  color: Color(0xFFFCA5A5),
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildWaitingGoogleBrowser(
    BuildContext context,
    ZynkThemeState themeState,
  ) {
    return [
      const SizedBox(height: 8),
      Center(
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: themeState.accent.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: themeState.accent,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      Text(
        'Continue no navegador',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 8),
      Text(
        'Escolha sua conta Google na aba que abrimos. Assim que você confirmar, o Zynk Music entrará automaticamente.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13.5,
          height: 1.45,
          color: themeState.preset.textSecondary,
        ),
      ),
      const SizedBox(height: 22),
      OutlinedButton.icon(
        onPressed: () =>
            ref.read(authControllerProvider.notifier).cancelGoogleSignIn(),
        icon: const Icon(Icons.close_rounded, size: 18),
        label: const Text('Cancelar'),
      ),
    ];
  }

  List<Widget> _buildMainOptions(
    BuildContext context,
    ZynkThemeState themeState,
    AuthState authState,
  ) {
    return [
      Text(
        'Entrar no Zynk Music',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 6),
      Text(
        'Entre com sua conta para sincronizar playlists, curtidas e ouvir com amigos no Zynk Jam.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: themeState.preset.textSecondary,
            ),
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: authState.isLoading
            ? null
            : () =>
                ref.read(authControllerProvider.notifier).signInWithGoogle(),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF111827),
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: const _GoogleGIcon(),
        label: const Text(
          'Continuar com Google',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: authState.isLoading
            ? null
            : () {
                ref.read(authControllerProvider.notifier).clearError();
                setState(() => _tab = _LoginTab.phone);
              },
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 15),
          side: BorderSide(color: themeState.preset.border, width: 1.3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: const Icon(Icons.phone_android_rounded, size: 20),
        label: const Text(
          'Entrar com Telefone (SMS)',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(child: Divider(color: themeState.preset.border)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'ou acesso rápido',
              style: TextStyle(
                fontSize: 12,
                color: themeState.preset.textSecondary,
              ),
            ),
          ),
          Expanded(child: Divider(color: themeState.preset.border)),
        ],
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _guestNameCtrl,
        decoration: const InputDecoration(
          labelText: 'Seu apelido (opcional)',
          hintText: 'Ex: Victor',
          prefixIcon: Icon(Icons.person_outline_rounded),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: authState.isLoading
            ? null
            : () => ref
                .read(authControllerProvider.notifier)
                .signInAsGuest(nickname: _guestNameCtrl.text),
        style: FilledButton.styleFrom(
          backgroundColor: themeState.accent,
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: authState.isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.bolt_rounded, size: 20),
        label: const Text(
          'Entrar como Convidado',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
    ];
  }

  List<Widget> _buildPhoneFlow(
    BuildContext context,
    ZynkThemeState themeState,
    AuthState authState,
  ) {
    return [
      Text(
        'Entrar com Telefone',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 6),
      Text(
        _otpSent
            ? 'Digite o código de verificação enviado por SMS para $_sentToPhone.'
            : 'Enviaremos um código SMS de confirmação para o seu celular.',
        style: TextStyle(
          fontSize: 13,
          color: themeState.preset.textSecondary,
        ),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _phoneCtrl,
        enabled: !_otpSent && !authState.isLoading,
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(
          labelText: 'Número de celular com DDD',
          hintText: '+55 11 99999-9999',
          prefixIcon: Icon(Icons.phone_rounded),
        ),
      ),
      if (!_otpSent) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _phoneNameCtrl,
          enabled: !authState.isLoading,
          decoration: const InputDecoration(
            labelText: 'Seu nome (opcional)',
            hintText: 'Como você aparece no Zynk Jam',
            prefixIcon: Icon(Icons.badge_outlined),
          ),
        ),
      ],
      if (_otpSent) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _otpCtrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(
            labelText: 'Código recebido por SMS',
            hintText: '000000',
            prefixIcon: Icon(Icons.pin_rounded),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: authState.isLoading
                ? null
                : () {
                    setState(() {
                      _otpSent = false;
                      _otpCtrl.clear();
                    });
                  },
            child: const Text('Alterar número / Reenviar'),
          ),
        ),
      ],
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: authState.isLoading
            ? null
            : () async {
                if (!_otpSent) {
                  if (_phoneCtrl.text.trim().length < 10) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content:
                            Text('Digite seu número completo com DDD.'),
                      ),
                    );
                    return;
                  }
                  try {
                    final normalized = await ref
                        .read(authControllerProvider.notifier)
                        .sendPhoneOtp(_phoneCtrl.text);
                    if (mounted) {
                      setState(() {
                        _otpSent = true;
                        _sentToPhone = normalized;
                      });
                    }
                  } catch (_) {
                    // Error already displayed in authState.errorMessage
                  }
                } else {
                  if (_otpCtrl.text.trim().length < 4) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Digite o código recebido por SMS.'),
                      ),
                    );
                    return;
                  }
                  await ref.read(authControllerProvider.notifier).verifyPhoneOtp(
                        phone: _sentToPhone.isNotEmpty
                            ? _sentToPhone
                            : _phoneCtrl.text,
                        otpCode: _otpCtrl.text,
                        displayName: _phoneNameCtrl.text,
                      );
                }
              },
        style: FilledButton.styleFrom(
          backgroundColor: themeState.accent,
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: authState.isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(_otpSent ? Icons.verified_user_rounded : Icons.sms_rounded),
        label: Text(
          _otpSent ? 'Confirmar código e entrar' : 'Enviar código SMS',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    ];
  }
}

class _GoogleGIcon extends StatelessWidget {
  const _GoogleGIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const SweepGradient(
          colors: [
            Color(0xFF4285F4),
            Color(0xFF34A853),
            Color(0xFFFBBC05),
            Color(0xFFEA4335),
            Color(0xFF4285F4),
          ],
        ),
      ),
      child: Center(
        child: Container(
          width: 15,
          height: 15,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: const Center(
            child: Text(
              'G',
              style: TextStyle(
                color: Color(0xFF1F2937),
                fontWeight: FontWeight.w900,
                fontSize: 10.5,
                height: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroShowcase extends StatelessWidget {
  const _HeroShowcase({required this.themeState});

  final ZynkThemeState themeState;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BrandLogo(accent: themeState.accent),
          const SizedBox(height: 28),
          Text(
            'Sua música.\nSeus amigos.\nUm só lugar.',
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  height: 1.12,
                  fontSize: 42,
                ),
          ),
          const SizedBox(height: 18),
          Text(
            'Biblioteca organizada, letras sincronizadas no ritmo da música, playlists personalizadas, Zynk Jam em tempo real e Recap completo do seu ano.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: themeState.preset.textSecondary,
                  height: 1.5,
                ),
          ),
          const SizedBox(height: 32),
          const Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _FeaturePill(
                icon: Icons.spatial_audio_off_rounded,
                label: 'Zynk Jam com Amigos',
                color: Color(0xFF00E5FF),
              ),
              _FeaturePill(
                icon: Icons.lyrics_rounded,
                label: 'Letras Sincronizadas',
                color: Color(0xFF1DB954),
              ),
              _FeaturePill(
                icon: Icons.palette_rounded,
                label: '10 Temas + Cor Custom',
                color: Color(0xFF9D6BFF),
              ),
              _FeaturePill(
                icon: Icons.auto_graph_rounded,
                label: 'Recap + Stories',
                color: Color(0xFFFF3B5C),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BrandLogo extends StatelessWidget {
  const _BrandLogo({required this.accent, this.centered = false});

  final Color accent;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: centered ? MainAxisSize.min : MainAxisSize.max,
      children: [
        const ZynkLogo(size: 48, borderRadius: 14),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Zynk Music',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
            ),
            Text(
              'PERSONAL AUDIO SUITE',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.8,
                color: accent,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FeaturePill extends StatelessWidget {
  const _FeaturePill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
