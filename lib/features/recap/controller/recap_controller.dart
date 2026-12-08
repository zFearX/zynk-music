import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/zynk_database.dart';
import '../../../core/models/music_source.dart';
import '../../../core/models/play_event.dart';

enum RecapPeriod {
  week,
  month,
  year,
  allTime;

  String get label => switch (this) {
        RecapPeriod.week => 'Semana',
        RecapPeriod.month => 'Mês',
        RecapPeriod.year => 'Ano',
        RecapPeriod.allTime => 'Tudo',
      };

  DateTime? get since {
    final now = DateTime.now();
    return switch (this) {
      RecapPeriod.week => now.subtract(const Duration(days: 7)),
      RecapPeriod.month => now.subtract(const Duration(days: 30)),
      RecapPeriod.year => now.subtract(const Duration(days: 365)),
      RecapPeriod.allTime => null,
    };
  }
}

class RankedStat {
  const RankedStat({
    required this.name,
    required this.subtitle,
    required this.playCount,
    required this.totalMinutes,
    required this.source,
  });

  final String name;
  final String subtitle;
  final int playCount;
  final int totalMinutes;
  final MusicSource source;
}

class RecapSummary {
  const RecapSummary({
    required this.period,
    required this.totalPlays,
    required this.totalMinutes,
    required this.uniqueTracks,
    required this.uniqueArtists,
    required this.topTracks,
    required this.topArtists,
    required this.sourcePlays,
    required this.timeBucketPlays,
    required this.favoriteDayPart,
  });

  final RecapPeriod period;
  final int totalPlays;
  final int totalMinutes;
  final int uniqueTracks;
  final int uniqueArtists;
  final List<RankedStat> topTracks;
  final List<RankedStat> topArtists;
  final Map<MusicSource, int> sourcePlays;

  /// Keys: 'Manhã', 'Tarde', 'Noite', 'Madrugada'
  final Map<String, int> timeBucketPlays;
  final String favoriteDayPart;

  MusicSource? get topSource {
    if (sourcePlays.isEmpty) return null;
    final sorted = sourcePlays.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (sorted.first.value == 0) return null;
    return sorted.first.key;
  }

  static RecapSummary fromEvents(RecapPeriod period, List<PlayEvent> events) {
    final totalMs = events.fold<int>(0, (sum, e) => sum + e.listenedMs);
    final totalMinutes = (totalMs / 60000).round();

    final trackCounts = <String, List<PlayEvent>>{};
    final artistCounts = <String, List<PlayEvent>>{};
    final sourceMap = <MusicSource, int>{
      MusicSource.catalog: 0,
      MusicSource.spotify: 0,
      MusicSource.youtube: 0,
      MusicSource.local: 0,
    };
    final dayBuckets = <String, int>{
      'Manhã': 0,
      'Tarde': 0,
      'Noite': 0,
      'Madrugada': 0,
    };

    for (final ev in events) {
      trackCounts.putIfAbsent(ev.trackId, () => []).add(ev);
      artistCounts.putIfAbsent(ev.artist, () => []).add(ev);
      sourceMap[ev.source] = (sourceMap[ev.source] ?? 0) + 1;

      if (ev.hourOfDay >= 6 && ev.hourOfDay < 12) {
        dayBuckets['Manhã'] = dayBuckets['Manhã']! + 1;
      } else if (ev.hourOfDay >= 12 && ev.hourOfDay < 18) {
        dayBuckets['Tarde'] = dayBuckets['Tarde']! + 1;
      } else if (ev.hourOfDay >= 18 && ev.hourOfDay < 24) {
        dayBuckets['Noite'] = dayBuckets['Noite']! + 1;
      } else {
        dayBuckets['Madrugada'] = dayBuckets['Madrugada']! + 1;
      }
    }

    final topTracks = trackCounts.entries.map((entry) {
      final list = entry.value;
      final first = list.first;
      final mins =
          (list.fold<int>(0, (s, e) => s + e.listenedMs) / 60000).round();
      return RankedStat(
        name: first.title,
        subtitle: first.artist,
        playCount: list.length,
        totalMinutes: mins,
        source: first.source,
      );
    }).toList()
      ..sort((a, b) => b.playCount.compareTo(a.playCount));

    final topArtists = artistCounts.entries.map((entry) {
      final list = entry.value;
      final first = list.first;
      final mins =
          (list.fold<int>(0, (s, e) => s + e.listenedMs) / 60000).round();
      return RankedStat(
        name: entry.key,
        subtitle: '${list.length} reproduções',
        playCount: list.length,
        totalMinutes: mins,
        source: first.source,
      );
    }).toList()
      ..sort((a, b) => b.playCount.compareTo(a.playCount));

    final favoriteBucket = (dayBuckets.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;

    return RecapSummary(
      period: period,
      totalPlays: events.length,
      totalMinutes: totalMinutes,
      uniqueTracks: trackCounts.length,
      uniqueArtists: artistCounts.length,
      topTracks: topTracks.take(5).toList(),
      topArtists: topArtists.take(5).toList(),
      sourcePlays: sourceMap,
      timeBucketPlays: dayBuckets,
      favoriteDayPart: events.isEmpty ? '—' : favoriteBucket,
    );
  }
}

class RecapPeriodNotifier extends Notifier<RecapPeriod> {
  @override
  RecapPeriod build() => RecapPeriod.month;

  void select(RecapPeriod period) => state = period;
}

final recapPeriodProvider =
    NotifierProvider<RecapPeriodNotifier, RecapPeriod>(RecapPeriodNotifier.new);

final recapControllerProvider = FutureProvider<RecapSummary>((ref) async {
  final period = ref.watch(recapPeriodProvider);
  final events = await ZynkDatabase.instance.getPlayEvents(since: period.since);
  return RecapSummary.fromEvents(period, events);
});
