import 'package:material_ui/material_ui.dart';

enum MusicSource {
  catalog,
  spotify,
  youtube,
  local;

  String get label => switch (this) {
        MusicSource.catalog => 'Estúdio',
        MusicSource.spotify => 'Spotify',
        MusicSource.youtube => 'YouTube',
        MusicSource.local => 'Local',
      };

  Color get badgeColor => switch (this) {
        MusicSource.catalog => const Color(0xFF9D6BFF),
        MusicSource.spotify => const Color(0xFF1DB954),
        MusicSource.youtube => const Color(0xFFFF3B5C),
        MusicSource.local => const Color(0xFF38BDF8),
      };

  IconData get icon => switch (this) {
        MusicSource.catalog => Icons.album_rounded,
        MusicSource.spotify => Icons.graphic_eq_rounded,
        MusicSource.youtube => Icons.play_circle_fill_rounded,
        MusicSource.local => Icons.folder_rounded,
      };

  static MusicSource fromString(String value) {
    return MusicSource.values.firstWhere(
      (s) => s.name == value.toLowerCase(),
      orElse: () => MusicSource.local,
    );
  }
}
