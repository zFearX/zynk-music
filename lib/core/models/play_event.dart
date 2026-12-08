import 'music_source.dart';

class PlayEvent {
  const PlayEvent({
    this.id,
    required this.trackId,
    required this.title,
    required this.artist,
    required this.source,
    required this.listenedMs,
    required this.playedAt,
    required this.hourOfDay,
    required this.weekday,
  });

  final int? id;
  final String trackId;
  final String title;
  final String artist;
  final MusicSource source;
  final int listenedMs;
  final DateTime playedAt;
  final int hourOfDay;
  final int weekday;

  Map<String, Object?> toDbMap() {
    return {
      if (id != null) 'id': id,
      'track_id': trackId,
      'title': title,
      'artist': artist,
      'source': source.name,
      'listened_ms': listenedMs,
      'played_at': playedAt.millisecondsSinceEpoch,
      'hour_of_day': hourOfDay,
      'weekday': weekday,
    };
  }

  factory PlayEvent.fromDbMap(Map<String, Object?> map) {
    return PlayEvent(
      id: map['id'] as int?,
      trackId: map['track_id'] as String,
      title: map['title'] as String,
      artist: map['artist'] as String,
      source: MusicSource.fromString((map['source'] as String?) ?? 'local'),
      listenedMs: (map['listened_ms'] as int?) ?? 0,
      playedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['played_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
      hourOfDay: (map['hour_of_day'] as int?) ?? 12,
      weekday: (map['weekday'] as int?) ?? 1,
    );
  }
}
