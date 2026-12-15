import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

final Map<String, Uint8List> _avatarBase64Cache = {};

/// Resolves any user avatar source (HTTPS URL, base64 data URI, or local file)
/// into a memory-efficient ImageProvider so avatars never cause scroll stutter
/// on Android or Desktop.
ImageProvider<Object>? imageProviderForAvatar(
  String? raw, {
  int? cacheWidth,
}) {
  if (raw == null || raw.trim().isEmpty) return null;
  final s = raw.trim();
  if (s.startsWith('http://') || s.startsWith('https://')) {
    final net = NetworkImage(s);
    if (cacheWidth != null && cacheWidth > 0) {
      return ResizeImage(net, width: cacheWidth);
    }
    return net;
  }
  if (s.startsWith('data:image/')) {
    final cached = _avatarBase64Cache[s];
    if (cached != null) return MemoryImage(cached);
    final comma = s.indexOf(',');
    if (comma != -1) {
      try {
        final bytes = base64Decode(s.substring(comma + 1));
        if (_avatarBase64Cache.length >= 24) {
          _avatarBase64Cache.remove(_avatarBase64Cache.keys.first);
        }
        _avatarBase64Cache[s] = bytes;
        return MemoryImage(bytes);
      } catch (_) {
        return null;
      }
    }
  }
  try {
    final file = File(s);
    if (file.existsSync()) {
      final img = FileImage(file);
      if (cacheWidth != null && cacheWidth > 0) {
        return ResizeImage(img, width: cacheWidth);
      }
      return img;
    }
  } catch (_) {}
  return null;
}

class ZynkUserAvatar extends StatelessWidget {
  const ZynkUserAvatar({
    super.key,
    required this.photoUrl,
    required this.initials,
    required this.accent,
    this.radius = 18,
    this.borderColor,
    this.borderWidth = 0,
  });

  final String? photoUrl;
  final String initials;
  final Color accent;
  final double radius;
  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final decodePx = (radius * 4).round().clamp(64, 256);
    final provider = imageProviderForAvatar(photoUrl, cacheWidth: decodePx);
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: accent.withValues(alpha: 0.22),
      backgroundImage: provider,
      child: provider != null
          ? null
          : Text(
              initials,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: (radius * 0.72).clamp(9.0, 24.0),
                color: accent,
              ),
            ),
    );

    if (borderWidth <= 0) return avatar;
    return Container(
      padding: EdgeInsets.all(borderWidth),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: borderColor ?? accent,
      ),
      child: avatar,
    );
  }
}
