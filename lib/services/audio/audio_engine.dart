import 'dart:async';
import 'dart:io';

import 'package:media_kit/media_kit.dart' hide Track;

import '../../core/models/music_source.dart';
import '../../core/models/track.dart';

/// Unified audio playback wrapper over [media_kit].
///
/// Plays local audio files (MP3, FLAC, M4A, WAV, OGG, AAC) and valid HTTP(S)
/// audio streams natively. For catalog-only Spotify/YouTube metadata items that
/// do not yet have a direct playable stream URL, falls back cleanly to a
/// simulated preview clock so UI controls, seek, queue, Play Next, and Recap
/// tracking can be tested end-to-end.
class ZynkAudioEngine {
  ZynkAudioEngine() {
    _initPlayer();
  }

  Player? _player;
  bool _nativeAvailable = false;
  bool _isSimulated = false;
  Timer? _simTimer;
  Duration _simPosition = Duration.zero;
  Duration _simDuration = const Duration(minutes: 3);
  bool _simPlaying = false;

  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _completedController = StreamController<void>.broadcast();

  Stream<Duration> get positionStream => _positionController.stream;
  Stream<Duration> get durationStream => _durationController.stream;
  Stream<bool> get playingStream => _playingController.stream;
  Stream<void> get completedStream => _completedController.stream;

  bool get isSimulatedMode => _isSimulated;

  void _initPlayer() {
    try {
      final player = Player();
      _player = player;
      _nativeAvailable = true;

      player.stream.position.listen((pos) {
        if (!_isSimulated) _positionController.add(pos);
      });
      player.stream.duration.listen((dur) {
        if (!_isSimulated && dur > Duration.zero) {
          _durationController.add(dur);
        }
      });
      player.stream.playing.listen((playing) {
        if (!_isSimulated) _playingController.add(playing);
      });
      player.stream.completed.listen((completed) {
        if (!_isSimulated && completed) {
          _completedController.add(null);
        }
      });
    } catch (_) {
      _nativeAvailable = false;
    }
  }

  Future<void> openTrack(Track track) async {
    _stopSimTimer();

    final canUseNative = _nativeAvailable &&
        _player != null &&
        ((track.source == MusicSource.local &&
                track.sourceUri.isNotEmpty &&
                File(track.sourceUri).existsSync()) ||
            track.sourceUri.startsWith('http://') ||
            track.sourceUri.startsWith('https://'));

    if (canUseNative) {
      _isSimulated = false;
      _durationController.add(track.duration);
      _positionController.add(Duration.zero);
      await _player!.open(Media(track.sourceUri), play: true);
    } else {
      if (_nativeAvailable && _player != null) {
        try {
          await _player!.pause();
        } catch (_) {}
      }
      _isSimulated = true;
      _simDuration =
          track.duration > Duration.zero ? track.duration : const Duration(minutes: 3);
      _simPosition = Duration.zero;
      _simPlaying = true;
      _durationController.add(_simDuration);
      _positionController.add(_simPosition);
      _playingController.add(true);
      _startSimTimer();
    }
  }

  // ZYNK-GUARD: NÃO REMOVER. Atalho pra tocar stream HTTP completo (Rota B).
  // ZYNK-LOCK: usa o mesmo Player() existente — não cria instância nova.
  Future<void> openStream(String url, {Duration? knownDuration}) async {
    _stopSimTimer();
    if (_nativeAvailable && _player != null) {
      _isSimulated = false;
      if (knownDuration != null) _durationController.add(knownDuration);
      _positionController.add(Duration.zero);
      
      // ZYNK-GUARD: Passa User-Agent pra enganar o bloqueio do Google Video no redirect 302
      await _player!.open(Media(url, httpHeaders: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      }), play: true);
      
    } else {
      _isSimulated = true;
      _simDuration = knownDuration ?? const Duration(minutes: 3);
      _simPosition = Duration.zero;
      _simPlaying = true;
      _durationController.add(_simDuration);
      _positionController.add(Duration.zero);
      _playingController.add(true);
      _startSimTimer();
    }
  }

  Future<void> play() async {
    if (_isSimulated) {
      _simPlaying = true;
      _playingController.add(true);
      _startSimTimer();
    } else {
      await _player?.play();
    }
  }

  Future<void> pause() async {
    if (_isSimulated) {
      _simPlaying = false;
      _stopSimTimer();
      _playingController.add(false);
    } else {
      await _player?.pause();
    }
  }

  Future<void> seek(Duration position) async {
    if (_isSimulated) {
      _simPosition = position;
      _positionController.add(_simPosition);
    } else {
      await _player?.seek(position);
    }
  }

  Future<void> setVolume(double volume0to1) async {
    final clamped = (volume0to1.clamp(0.0, 1.0) * 100.0);
    if (_nativeAvailable && _player != null) {
      try {
        await _player!.setVolume(clamped);
      } catch (_) {}
    }
  }

  void _startSimTimer() {
    _stopSimTimer();
    _simTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!_simPlaying) return;
      _simPosition += const Duration(milliseconds: 500);
      if (_simPosition >= _simDuration) {
        _simPosition = _simDuration;
        _positionController.add(_simPosition);
        _stopSimTimer();
        _simPlaying = false;
        _playingController.add(false);
        _completedController.add(null);
      } else {
        _positionController.add(_simPosition);
      }
    });
  }

  void _stopSimTimer() {
    _simTimer?.cancel();
    _simTimer = null;
  }

  Future<void> dispose() async {
    _stopSimTimer();
    await _player?.dispose();
    await _positionController.close();
    await _durationController.close();
    await _playingController.close();
    await _completedController.close();
  }
}
