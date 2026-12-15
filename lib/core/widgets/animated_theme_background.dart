import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/theme_presets.dart';
import '../../app/theme/zynk_theme.dart';

/// Ultra-lightweight GPU ambient animated background for animated Zynk themes.
///
/// Uses a single slow [AnimationController] isolated inside a [RepaintBoundary]
/// drawing only 2–3 soft radial gradients directly on Canvas (zero BackdropFilter,
/// zero particles, zero child repaints) so PC and mobile stay smooth and cool.
class AnimatedThemeBackground extends ConsumerStatefulWidget {
  const AnimatedThemeBackground({super.key});

  @override
  ConsumerState<AnimatedThemeBackground> createState() =>
      _AnimatedThemeBackgroundState();
}

class _AnimatedThemeBackgroundState
    extends ConsumerState<AnimatedThemeBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(zynkThemeProvider);
    final shouldAnimate = themeState.shouldAnimateBackground;

    if (shouldAnimate) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      return const SizedBox.shrink();
    }

    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);

    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              // Quantize animation step on mobile (~12fps) so a slow 16s ambient
              // drift looks identical while cutting mobile GPU redraws by ~80%!
              final quantizedT = isMobile
                  ? (_controller.value * 180).floor() / 180.0
                  : _controller.value;
              return CustomPaint(
                painter: _AmbientThemePainter(
                  t: quantizedT,
                  effect: themeState.preset.animatedEffect,
                  c1: themeState.accent,
                  c2: themeState.secondaryAccent,
                  c3: themeState.preset.tertiaryAccent ??
                      themeState.secondaryAccent,
                  isMobile: isMobile,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AmbientThemePainter extends CustomPainter {
  const _AmbientThemePainter({
    required this.t,
    required this.effect,
    required this.c1,
    required this.c2,
    required this.c3,
    required this.isMobile,
  });

  final double t;
  final ZynkAnimatedEffect effect;
  final Color c1;
  final Color c2;
  final Color c3;
  final bool isMobile;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final angle = t * 2 * math.pi;
    final w = size.width;
    final h = size.height;
    final baseRadius = math.max(w, h) * 0.52;

    switch (effect) {
      case ZynkAnimatedEffect.aurora:
        _drawOrb(
          canvas,
          Offset(w * (0.25 + 0.18 * math.sin(angle)), h * (0.14 + 0.08 * math.cos(angle))),
          baseRadius * 0.9,
          c1.withValues(alpha: 0.14),
        );
        _drawOrb(
          canvas,
          Offset(w * (0.72 + 0.16 * math.cos(angle)), h * (0.24 + 0.1 * math.sin(angle))),
          baseRadius * 0.85,
          c2.withValues(alpha: 0.12),
        );
        if (!isMobile) {
          _drawOrb(
            canvas,
            Offset(w * (0.5 + 0.2 * math.sin(angle + 1.8)), h * (0.78 + 0.08 * math.cos(angle))),
            baseRadius * 0.78,
            c3.withValues(alpha: 0.11),
          );
        }
      case ZynkAnimatedEffect.cyberpulse:
        final pulse = 0.09 + 0.06 * (0.5 + 0.5 * math.sin(angle * 2));
        _drawOrb(
          canvas,
          Offset(w * (0.18 + 0.12 * math.cos(angle)), h * 0.18),
          baseRadius * 0.88,
          c1.withValues(alpha: pulse + 0.03),
        );
        _drawOrb(
          canvas,
          Offset(w * (0.82 - 0.12 * math.cos(angle)), h * 0.82),
          baseRadius * 0.9,
          c2.withValues(alpha: pulse),
        );
      case ZynkAnimatedEffect.nebula:
        _drawOrb(
          canvas,
          Offset(w * (0.3 + 0.22 * math.cos(angle)), h * (0.28 + 0.15 * math.sin(angle))),
          baseRadius * 0.95,
          c1.withValues(alpha: 0.14),
        );
        _drawOrb(
          canvas,
          Offset(w * (0.74 + 0.15 * math.sin(angle)), h * (0.66 + 0.14 * math.cos(angle))),
          baseRadius * 0.85,
          c2.withValues(alpha: 0.13),
        );
        if (!isMobile) {
          _drawOrb(
            canvas,
            Offset(w * (0.55 - 0.14 * math.cos(angle)), h * (0.18 + 0.1 * math.sin(angle))),
            baseRadius * 0.55,
            c3.withValues(alpha: 0.07),
          );
        }
      case ZynkAnimatedEffect.solarFlare:
        _drawOrb(
          canvas,
          Offset(w * (0.82 + 0.08 * math.sin(angle)), h * (0.14 + 0.08 * math.cos(angle))),
          baseRadius * 0.95,
          c1.withValues(alpha: 0.15),
        );
        _drawOrb(
          canvas,
          Offset(w * (0.22 + 0.14 * math.cos(angle)), h * (0.76 + 0.08 * math.sin(angle))),
          baseRadius * 0.82,
          c2.withValues(alpha: 0.11),
        );
      case ZynkAnimatedEffect.deepOcean:
        _drawOrb(
          canvas,
          Offset(w * (0.35 + 0.25 * math.sin(angle)), h * (0.22 + 0.07 * math.cos(angle * 2))),
          baseRadius * 0.9,
          c1.withValues(alpha: 0.13),
        );
        _drawOrb(
          canvas,
          Offset(w * (0.68 - 0.22 * math.sin(angle)), h * (0.74 + 0.08 * math.sin(angle))),
          baseRadius * 0.88,
          c2.withValues(alpha: 0.11),
        );
      case ZynkAnimatedEffect.matrixPulse:
        final sweepY = h * (0.15 + 0.7 * (0.5 + 0.5 * math.sin(angle)));
        _drawOrb(
          canvas,
          Offset(w * (0.5 + 0.22 * math.cos(angle)), sweepY),
          baseRadius * 0.82,
          c1.withValues(alpha: 0.12),
        );
        _drawOrb(
          canvas,
          Offset(w * 0.18, h * (0.85 - 0.2 * math.sin(angle))),
          baseRadius * 0.65,
          c2.withValues(alpha: 0.09),
        );
      case ZynkAnimatedEffect.none:
        break;
    }
  }

  void _drawOrb(Canvas canvas, Offset center, double radius, Color color) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [color, color.withValues(alpha: 0)],
      ).createShader(rect);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _AmbientThemePainter oldDelegate) {
    return oldDelegate.t != t ||
        oldDelegate.effect != effect ||
        oldDelegate.c1 != c1 ||
        oldDelegate.c2 != c2;
  }
}
