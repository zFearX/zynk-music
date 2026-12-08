import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/playlist.dart';
import '../models/track.dart';

/// Displays the playlist cover with the following priority:
/// 1. User-selected custom local image ([PlaylistModel.coverImagePath])
/// 2. Artwork of the first track in [tracks]
/// 3. Styled gradient fallback
class PlaylistCover extends StatelessWidget {
  const PlaylistCover({
    super.key,
    required this.playlist,
    required this.tracks,
    this.width = 56,
    this.height = 56,
    this.borderRadius = 12,
    this.iconSize,
  });

  final PlaylistModel playlist;
  final List<Track> tracks;
  final double width;
  final double height;
  final double borderRadius;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final customPath = playlist.coverImagePath;
    final hasCustomFile =
        customPath != null && customPath.isNotEmpty && File(customPath).existsSync();
    final firstArtwork = tracks.isNotEmpty ? tracks.first.artworkUrl : null;
    final hasTrackImage = firstArtwork != null && firstArtwork.isNotEmpty;
    final cacheW = (width * 2).round().clamp(64, 512);
    final cacheH = (height * 2).round().clamp(64, 512);
    final fallbackIconSize = iconSize ?? (height * 0.45).clamp(14.0, 52.0);

    Widget child;
    if (hasCustomFile) {
      child = Image.file(
        File(customPath),
        fit: BoxFit.cover,
        cacheWidth: cacheW,
        cacheHeight: cacheH,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => _FallbackGradient(
          color: playlist.coverColor,
          iconSize: fallbackIconSize,
        ),
      );
    } else if (hasTrackImage) {
      child = Image.network(
        firstArtwork,
        fit: BoxFit.cover,
        cacheWidth: cacheW,
        cacheHeight: cacheH,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => _FallbackGradient(
          color: playlist.coverColor,
          iconSize: fallbackIconSize,
        ),
      );
    } else {
      child = _FallbackGradient(
        color: playlist.coverColor,
        iconSize: fallbackIconSize,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: child,
      ),
    );
  }
}

class _FallbackGradient extends StatelessWidget {
  const _FallbackGradient({
    required this.color,
    required this.iconSize,
  });

  final Color color;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color,
            Color.lerp(color, const Color(0xFF0B0D12), 0.65)!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(
          Icons.queue_music_rounded,
          color: Colors.white,
          size: iconSize,
        ),
      ),
    );
  }
}
