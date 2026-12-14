import 'package:flutter_test/flutter_test.dart';
import 'package:zynk_music/app/theme/theme_presets.dart';
import 'package:zynk_music/core/models/music_source.dart';
import 'package:zynk_music/core/models/play_event.dart';
import 'package:zynk_music/core/utils/formatters.dart';
import 'package:zynk_music/features/recap/controller/recap_controller.dart';

void main() {
  test('ZynkThemePresets contains 16 distinct presets (10 classic + 6 animated) and 4 layouts', () {
    expect(ZynkThemePresets.classic.length, 10);
    expect(ZynkThemePresets.animated.length, 6);
    expect(ZynkThemePresets.all.length, 16);
    expect(ZynkThemePresets.byId('obsidian').name, 'Zynk Obsidian');
    expect(ZynkThemePresets.byId('aurora_borealis').isAnimated, true);
    expect(ZynkThemePresets.byId('unknown').id, 'obsidian');
    expect(ZynkLayoutStyle.values.length, 4);
    expect(ZynkLayoutStyle.byId('floating'), ZynkLayoutStyle.floating);
    expect(ZynkLayoutStyle.byId('unknown'), ZynkLayoutStyle.classic);
  });

  test('formatDuration formats mm:ss and hh:mm:ss cleanly', () {
    expect(formatDuration(const Duration(minutes: 3, seconds: 7)), '3:07');
    expect(
      formatDuration(const Duration(hours: 1, minutes: 4, seconds: 5)),
      '1:04:05',
    );
  });

  test('RecapSummary aggregates minutes, top tracks, sources and day parts', () {
    final now = DateTime.now();
    final events = [
      PlayEvent(
        trackId: 'sp_01',
        title: 'Midnight Telemetry',
        artist: 'Kairo Pulse',
        source: MusicSource.spotify,
        listenedMs: 180000,
        playedAt: now,
        hourOfDay: 22,
        weekday: 5,
      ),
      PlayEvent(
        trackId: 'sp_01',
        title: 'Midnight Telemetry',
        artist: 'Kairo Pulse',
        source: MusicSource.spotify,
        listenedMs: 180000,
        playedAt: now,
        hourOfDay: 23,
        weekday: 5,
      ),
      PlayEvent(
        trackId: 'yt_01',
        title: 'Tokyo Rain',
        artist: 'Sora',
        source: MusicSource.youtube,
        listenedMs: 240000,
        playedAt: now,
        hourOfDay: 14,
        weekday: 5,
      ),
    ];

    final summary = RecapSummary.fromEvents(RecapPeriod.week, events);
    expect(summary.totalPlays, 3);
    expect(summary.totalMinutes, 10);
    expect(summary.topTracks.first.name, 'Midnight Telemetry');
    expect(summary.topSource, MusicSource.spotify);
    expect(summary.favoriteDayPart, 'Noite');
  });
}
