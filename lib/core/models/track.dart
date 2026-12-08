import 'package:material_ui/material_ui.dart';
import 'music_source.dart';

class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.source,
    required this.sourceUri,
    this.artworkUrl,
    required this.accentColorValue,
    this.isLiked = false,
    required this.addedAt,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final MusicSource source;
  final String sourceUri;
  final String? artworkUrl;
  final int accentColorValue;
  final bool isLiked;
  final DateTime addedAt;

  Duration get duration => Duration(milliseconds: durationMs);
  Color get accentColor => Color(accentColorValue);

  bool get isPlayableFileOrStream =>
      source == MusicSource.local ||
      sourceUri.startsWith('http://') ||
      sourceUri.startsWith('https://');

  Track copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    int? durationMs,
    MusicSource? source,
    String? sourceUri,
    String? artworkUrl,
    int? accentColorValue,
    bool? isLiked,
    DateTime? addedAt,
  }) {
    return Track(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      source: source ?? this.source,
      sourceUri: sourceUri ?? this.sourceUri,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      accentColorValue: accentColorValue ?? this.accentColorValue,
      isLiked: isLiked ?? this.isLiked,
      addedAt: addedAt ?? this.addedAt,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'duration_ms': durationMs,
      'source': source.name,
      'source_uri': sourceUri,
      'artwork_url': artworkUrl,
      'accent_color': accentColorValue,
      'is_liked': isLiked ? 1 : 0,
      'added_at': addedAt.millisecondsSinceEpoch,
    };
  }

  factory Track.fromDbMap(Map<String, Object?> map) {
    return Track(
      id: map['id'] as String,
      title: map['title'] as String,
      artist: map['artist'] as String,
      album: (map['album'] as String?) ?? 'Single',
      durationMs: (map['duration_ms'] as int?) ?? 180000,
      source: MusicSource.fromString((map['source'] as String?) ?? 'local'),
      sourceUri: (map['source_uri'] as String?) ?? '',
      artworkUrl: map['artwork_url'] as String?,
      accentColorValue: (map['accent_color'] as int?) ?? 0xFF00E5FF,
      isLiked: ((map['is_liked'] as int?) ?? 0) == 1,
      addedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['added_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}
