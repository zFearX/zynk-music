import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// Resolves any user avatar source (HTTPS URL, base64 data URI, or local file)
/// into an ImageProvider so custom profile photos work both locally and inside
/// Zynk Jam rooms with friends.
ImageProvider<Object>? imageProviderForAvatar(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final s = raw.trim();
  if (s.startsWith('http://') || s.startsWith('https://')) {
    return NetworkImage(s);
  }
  if (s.startsWith('data:image/')) {
    final comma = s.indexOf(',');
    if (comma != -1) {
      try {
        final bytes = base64Decode(s.substring(comma + 1));
        return MemoryImage(bytes);
      } catch (_) {
        return null;
      }
    }
  }
  try {
    final file = File(s);
    if (file.existsSync()) {
      return FileImage(file);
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
    final provider = imageProviderForAvatar(photoUrl);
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
