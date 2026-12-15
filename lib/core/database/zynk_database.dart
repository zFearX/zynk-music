import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

import '../models/play_event.dart';
import '../models/playlist.dart';
import '../models/track.dart';

class ZynkDatabase {
  ZynkDatabase._();

  static final ZynkDatabase instance = ZynkDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dir = await getApplicationSupportDirectory();
    final dbPath = p.join(dir.path, 'zynk_music_v1.db');

    final db = await openDatabase(
      dbPath,
      version: 6,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 3) {
          // Remove ALL fictional v1 demo tracks, demo playlists, and demo history
          const fakeTrackIds = [
            'sp_01', 'sp_02', 'sp_03', 'sp_04', 'sp_05', 'sp_06',
            'yt_01', 'yt_02', 'yt_03', 'yt_04', 'yt_05', 'yt_06',
          ];
          final trackPh = List.filled(fakeTrackIds.length, '?').join(',');
          await db.delete(
            'playlist_tracks',
            where: 'track_id IN ($trackPh)',
            whereArgs: fakeTrackIds,
          );
          await db.delete(
            'tracks',
            where:
                "id IN ($trackPh) OR source_uri LIKE 'spotify:track:demo_%' OR source_uri LIKE 'youtube:video:demo_%'",
            whereArgs: fakeTrackIds,
          );
          await db.delete(
            'play_events',
            where: 'track_id IN ($trackPh)',
            whereArgs: fakeTrackIds,
          );

          // Remove demo starter playlists (Foco & Código, Madrugada Synth, Energia & Treino)
          const fakePlaylistIds = ['pl_focus', 'pl_night', 'pl_energy'];
          final plPh = List.filled(fakePlaylistIds.length, '?').join(',');
          await db.delete(
            'playlist_tracks',
            where: 'playlist_id IN ($plPh)',
            whereArgs: fakePlaylistIds,
          );
          await db.delete(
            'playlists',
            where: 'id IN ($plPh)',
            whereArgs: fakePlaylistIds,
          );

          // Also remove empty auto-seeded 'pl_favorites' if user never added tracks to it
          final favCount = Sqflite.firstIntValue(
                await db.rawQuery(
                  "SELECT COUNT(*) FROM playlist_tracks WHERE playlist_id = 'pl_favorites'",
                ),
              ) ??
              0;
          if (favCount == 0) {
            await db.delete('playlists', where: "id = 'pl_favorites'");
          }
        }
        if (oldVersion < 4) {
          try {
            await db.execute(
              'ALTER TABLE playlists ADD COLUMN cover_image_path TEXT',
            );
          } catch (_) {
            // Column already exists
          }
        }
        if (oldVersion < 5) {
          // One-time global Recap reset so all users start fresh with
          // accurate real-listening-time stats (minimum 15s played).
          await db.delete('play_events');
        }
        if (oldVersion < 6) {
          try {
            await db.execute(
              'ALTER TABLE playlists ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0',
            );
          } catch (_) {
            // Column already exists
          }
          final existing = await db.query(
            'playlists',
            columns: ['id'],
            orderBy: 'created_at DESC',
          );
          final batch = db.batch();
          for (var i = 0; i < existing.length; i++) {
            batch.update(
              'playlists',
              {'sort_order': i},
              where: 'id = ?',
              whereArgs: [existing[i]['id']],
            );
          }
          await batch.commit(noResult: true);
        }
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE tracks (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            artist TEXT NOT NULL,
            album TEXT NOT NULL,
            duration_ms INTEGER NOT NULL,
            source TEXT NOT NULL,
            source_uri TEXT NOT NULL,
            artwork_url TEXT,
            accent_color INTEGER NOT NULL,
            is_liked INTEGER NOT NULL DEFAULT 0,
            added_at INTEGER NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE playlists (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            description TEXT NOT NULL,
            cover_color INTEGER NOT NULL,
            cover_image_path TEXT,
            created_at INTEGER NOT NULL,
            sort_order INTEGER NOT NULL DEFAULT 0
          )
        ''');

        await db.execute('''
          CREATE TABLE playlist_tracks (
            playlist_id TEXT NOT NULL,
            track_id TEXT NOT NULL,
            position INTEGER NOT NULL,
            PRIMARY KEY (playlist_id, track_id)
          )
        ''');

        await db.execute('''
          CREATE TABLE play_events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            track_id TEXT NOT NULL,
            title TEXT NOT NULL,
            artist TEXT NOT NULL,
            source TEXT NOT NULL,
            listened_ms INTEGER NOT NULL,
            played_at INTEGER NOT NULL,
            hour_of_day INTEGER NOT NULL,
            weekday INTEGER NOT NULL
          )
        ''');
      },
    );

    return db;
  }

  // --- TRACKS ---

  Future<List<Track>> getAllTracks() async {
    final db = await database;
    final rows = await db.query('tracks', orderBy: 'added_at DESC');
    return rows.map(Track.fromDbMap).toList();
  }

  Future<void> upsertTrack(Track track) async {
    final db = await database;
    await db.insert(
      'tracks',
      track.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertTracks(List<Track> tracks) async {
    if (tracks.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final track in tracks) {
      batch.insert(
        'tracks',
        track.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> setTrackLiked(String trackId, bool liked) async {
    final db = await database;
    await db.update(
      'tracks',
      {'is_liked': liked ? 1 : 0},
      where: 'id = ?',
      whereArgs: [trackId],
    );
  }

  Future<void> deleteTrack(String trackId) async {
    final db = await database;
    await db.delete('playlist_tracks', where: 'track_id = ?', whereArgs: [trackId]);
    await db.delete('tracks', where: 'id = ?', whereArgs: [trackId]);
  }

  // --- PLAYLISTS ---

  Future<List<PlaylistModel>> getAllPlaylists() async {
    final db = await database;
    final rows = await db.query(
      'playlists',
      orderBy: 'sort_order ASC, created_at DESC',
    );
    final result = <PlaylistModel>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final id = row['id'] as String;
      final trackRows = await db.query(
        'playlist_tracks',
        where: 'playlist_id = ?',
        whereArgs: [id],
        orderBy: 'position ASC',
      );
      final trackIds = trackRows.map((r) => r['track_id'] as String).toList();
      result.add(PlaylistModel.fromDbMap(row, trackIds, fallbackSortOrder: i));
    }
    return result;
  }

  Future<void> savePlaylistsOrder(List<PlaylistModel> playlists) async {
    if (playlists.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (var i = 0; i < playlists.length; i++) {
      batch.update(
        'playlists',
        {'sort_order': i},
        where: 'id = ?',
        whereArgs: [playlists[i].id],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> savePlaylist(PlaylistModel playlist) async {
    final db = await database;
    await db.insert(
      'playlists',
      playlist.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.delete(
      'playlist_tracks',
      where: 'playlist_id = ?',
      whereArgs: [playlist.id],
    );
    final batch = db.batch();
    for (var i = 0; i < playlist.trackIds.length; i++) {
      batch.insert(
        'playlist_tracks',
        {
          'playlist_id': playlist.id,
          'track_id': playlist.trackIds[i],
          'position': i,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> deletePlaylist(String playlistId) async {
    final db = await database;
    await db.delete(
      'playlist_tracks',
      where: 'playlist_id = ?',
      whereArgs: [playlistId],
    );
    await db.delete('playlists', where: 'id = ?', whereArgs: [playlistId]);
  }

  // --- PLAY EVENTS (RECAP) ---

  Future<void> insertPlayEvent(PlayEvent event) async {
    final db = await database;
    await db.insert('play_events', event.toDbMap());
  }

  Future<List<PlayEvent>> getPlayEvents({DateTime? since}) async {
    final db = await database;
    final rows = since == null
        ? await db.query('play_events', orderBy: 'played_at DESC')
        : await db.query(
            'play_events',
            where: 'played_at >= ?',
            whereArgs: [since.millisecondsSinceEpoch],
            orderBy: 'played_at DESC',
          );
    return rows.map(PlayEvent.fromDbMap).toList();
  }

  Future<void> clearPlayEvents() async {
    final db = await database;
    await db.delete('play_events');
  }
}
