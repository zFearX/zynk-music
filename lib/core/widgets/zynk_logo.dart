import 'package:material_ui/material_ui.dart';

class ZynkLogo extends StatelessWidget {
  const ZynkLogo({
    super.key,
    this.size = 40,
    this.borderRadius = 11,
  });

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: accent.withValues(alpha: 0.35),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.22),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 1),
        child: Image.asset(
          'assets/icon/zynk_icon.png',
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => Container(
            color: const Color(0xFF0A0D14),
            child: Icon(Icons.waves_rounded, color: accent, size: size * 0.55),
          ),
        ),
      ),
    );
  }
}
