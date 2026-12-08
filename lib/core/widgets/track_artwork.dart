import 'package:material_ui/material_ui.dart';

import '../models/track.dart';

class TrackArtwork extends StatelessWidget {
  const TrackArtwork({
    super.key,
    required this.track,
    this.size = 52,
    this.borderRadius = 10,
    this.showSourceDot = false,
  });

  final Track track;
  final double size;
  final double borderRadius;
  final bool showSourceDot;

  @override
  Widget build(BuildContext context) {
    final accent = track.accentColor;
    final letter =
        track.title.trim().isNotEmpty ? track.title.trim()[0].toUpperCase() : 'Z';

    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: SizedBox(
            width: size,
            height: size,
            child: track.artworkUrl != null && track.artworkUrl!.isNotEmpty
                ? Image.network(
                    track.artworkUrl!,
                    fit: BoxFit.cover,
                    cacheWidth: (size * 2).round().clamp(64, 512),
                    cacheHeight: (size * 2).round().clamp(64, 512),
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => _GradientCover(
                      accent: accent,
                      letter: letter,
                      size: size,
                    ),
                  )
                : _GradientCover(
                    accent: accent,
                    letter: letter,
                    size: size,
                  ),
          ),
        ),
        if (showSourceDot)
          Positioned(
            right: -3,
            bottom: -3,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: track.source.badgeColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  width: 2,
                ),
              ),
              child: Icon(
                track.source.icon,
                size: 9,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }
}

class _GradientCover extends StatelessWidget {
  const _GradientCover({
    required this.accent,
    required this.letter,
    required this.size,
  });

  final Color accent;
  final String letter;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.92),
            Color.lerp(accent, const Color(0xFF0B0D12), 0.65)!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: -size * 0.2,
            bottom: -size * 0.2,
            child: Icon(
              Icons.graphic_eq_rounded,
              size: size * 0.72,
              color: Colors.white.withValues(alpha: 0.14),
            ),
          ),
          Text(
            letter,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.95),
              fontWeight: FontWeight.w800,
              fontSize: (size * 0.38).clamp(14.0, 56.0),
            ),
          ),
        ],
      ),
    );
  }
}
