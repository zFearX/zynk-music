import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/zynk_database.dart';
import '../../../core/models/music_source.dart';
import '../../../core/models/play_event.dart';
import '../../../core/models/track.dart';
import '../../../services/audio/audio_engine.dart';
import '../../../services/discord/discord_rpc_service.dart';
import '../../../services/platform/android_playback_bridge.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../recap/controller/recap_controller.dart';

enum ZynkRepeatMode { off, all, one }

enum YouTubeCommandType { load, play, pause, seek, volume }

class YouTubeEmbedCommand {
  const YouTubeEmbedCommand({
    required this.type,
    this.videoId,
    this.candidates = const [],
    this.generation = 0,
    this.seekSeconds,
    this.volumePercent,
  });

  final YouTubeCommandType type;
  final String? videoId;
  final List<String> candidates;
  final int generation;
  final double? seekSeconds;
  final int? volumePercent;
}

class PlayerState {
  const PlayerState({
    this.currentTrack,
    this.isPlaying = false,
    this.isSimulatedPreview = false,
    this.activeYouTubeVideoId,
    this.activeYouTubeCandidates = const [],
    this.playbackGeneration = 0,
    this.youtubeErrorCode = 0,
    this.playbackNotice,
    this.isResolvingYouTube = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 0.85,
    this.isMuted = false,
    this.shuffle = false,
    this.repeatMode = ZynkRepeatMode.off,
    this.autoplayEnabled = true,
    this.playNextQueue = const [],
    this.upNextQueue = const [],
    this.history = const [],
    this.showQueuePanel = false,
    this.showLyricsPanel = false,
    this.youtubeDockExpanded = false,
  });

  final Track? currentTrack;
  final bool isPlaying;
  final bool isSimulatedPreview;
  final String? activeYouTubeVideoId;
  final List<String> activeYouTubeCandidates;
  final int playbackGeneration;
  final int youtubeErrorCode;
  final String? playbackNotice;
  final bool isResolvingYouTube;
  final Duration position;
  final Duration duration;
  final double volume;
  final bool isMuted;
  final bool shuffle;
  final ZynkRepeatMode repeatMode;
  final bool autoplayEnabled;

  /// Priority queue populated by "Tocar a seguir (Play Next)".
  final List<Track> playNextQueue;

  /// Standard queue populated by playlist/context or "Adicionar à fila".
  final List<Track> upNextQueue;

  final List<Track> history;
  final bool showQueuePanel;
  final bool showLyricsPanel;
  final bool youtubeDockExpanded;

  bool get isUsingYouTubeEmbed =>
      activeYouTubeVideoId != null && activeYouTubeVideoId!.isNotEmpty;

  List<Track> get combinedQueue => [...playNextQueue, ...upNextQueue];

  double get progress {
    if (duration.inMilliseconds <= 0) return 0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  PlayerState copyWith({
    Track? currentTrack,
    bool? isPlaying,
    bool? isSimulatedPreview,
    String? activeYouTubeVideoId,
    bool clearActiveYouTubeVideoId = false,
    List<String>? activeYouTubeCandidates,
    int? playbackGeneration,
    int? youtubeErrorCode,
    String? playbackNotice,
    bool clearPlaybackNotice = false,
    bool? isResolvingYouTube,
    Duration? position,
    Duration? duration,
    double? volume,
    bool? isMuted,
    bool? shuffle,
    ZynkRepeatMode? repeatMode,
    bool? autoplayEnabled,
    List<Track>? playNextQueue,
    List<Track>? upNextQueue,
    List<Track>? history,
    bool? showQueuePanel,
    bool? showLyricsPanel,
    bool? youtubeDockExpanded,
  }) {
    return PlayerState(
      currentTrack: currentTrack ?? this.currentTrack,
      isPlaying: isPlaying ?? this.isPlaying,
      isSimulatedPreview: isSimulatedPreview ?? this.isSimulatedPreview,
      activeYouTubeVideoId: clearActiveYouTubeVideoId
          ? null
          : (activeYouTubeVideoId ?? this.activeYouTubeVideoId),
      activeYouTubeCandidates: clearActiveYouTubeVideoId
          ? const []
          : (activeYouTubeCandidates ?? this.activeYouTubeCandidates),
      playbackGeneration: playbackGeneration ?? this.playbackGeneration,
      youtubeErrorCode: youtubeErrorCode ?? this.youtubeErrorCode,
      playbackNotice: clearPlaybackNotice
          ? null
          : (playbackNotice ?? this.playbackNotice),
      isResolvingYouTube: isResolvingYouTube ?? this.isResolvingYouTube,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      volume: volume ?? this.volume,
      isMuted: isMuted ?? this.isMuted,
      shuffle: shuffle ?? this.shuffle,
      repeatMode: repeatMode ?? this.repeatMode,
      autoplayEnabled: autoplayEnabled ?? this.autoplayEnabled,
      playNextQueue: playNextQueue ?? this.playNextQueue,
      upNextQueue: upNextQueue ?? this.upNextQueue,
      history: history ?? this.history,
      showQueuePanel: showQueuePanel ?? this.showQueuePanel,
      showLyricsPanel: showLyricsPanel ?? this.showLyricsPanel,
      youtubeDockExpanded: youtubeDockExpanded ?? this.youtubeDockExpanded,
    );
  }
}

final audioEngineProvider = Provider<ZynkAudioEngine>((ref) {
  final engine = ZynkAudioEngine();
  ref.onDispose(engine.dispose);
  return engine;
});

final youtubeCommandControllerProvider =
    Provider<StreamController<YouTubeEmbedCommand>>((ref) {
  final controller = StreamController<YouTubeEmbedCommand>.broadcast();
  ref.onDispose(controller.close);
  return controller;
});

class PlayerController extends Notifier<PlayerState> {
  final List<StreamSubscription<dynamic>> _subs = [];
  final _random = Random();
  bool _listenersBound = false;
  int _endedGenerationHandled = -1;
  bool _isFetchingRadio = false;
  final Map<String, List<String>> _resolvedCache = {};
  String? _rpcTrackId;
  bool _rpcPlaying = false;
  int _rpcDurationSec = 0;
  int _rpcSyncedPosMs = 0;
  DateTime _rpcSyncedAt = DateTime.now();

  // Accurate Recap listening-time tracker (counts ONLY real seconds played!)
  Track? _recapTrack;
  int _recapListenedMs = 0;
  DateTime? _recapTickAt;
  bool _recapWasPlaying = false;

  @override
  PlayerState build() {
    _bindListeners();
    listenSelf(_syncDiscordPresence);
    ref.onDispose(() {
      DiscordRpcService.instance.dispose();
      for (final sub in _subs) {
        sub.cancel();
      }
      _subs.clear();
    });
    return const PlayerState();
  }

  void _updateAccurateRecapTracker(PlayerState next) {
    final now = DateTime.now();
    // Accumulate elapsed ms since last tick if previously playing
    if (_recapTrack != null && _recapWasPlaying && _recapTickAt != null) {
      final delta = now.difference(_recapTickAt!).inMilliseconds;
      if (delta > 0 && delta < 30000) {
        _recapListenedMs += delta;
      }
    }
    _recapTickAt = now;

    // If track changed, flush previous track's REAL listened time (only if >= 15s!)
    if (_recapTrack != null && _recapTrack!.id != next.currentTrack?.id) {
      final finished = _recapTrack!;
      final listened = _recapListenedMs;
      _recapTrack = next.currentTrack;
      _recapListenedMs = 0;
      if (listened >= 15000) {
        final capped = finished.durationMs > 0
            ? listened.clamp(15000, finished.durationMs)
            : listened;
        unawaited(_flushAccuratePlayEvent(finished, capped));
      }
    } else if (_recapTrack == null && next.currentTrack != null) {
      _recapTrack = next.currentTrack;
      _recapListenedMs = 0;
    }

    _recapWasPlaying = next.isPlaying;
  }

  Future<void> _flushAccuratePlayEvent(Track track, int listenedMs) async {
    final now = DateTime.now();
    final event = PlayEvent(
      trackId: track.id,
      title: track.title,
      artist: track.artist,
      source: track.source,
      listenedMs: listenedMs,
      playedAt: now,
      hourOfDay: now.hour,
      weekday: now.weekday,
    );
    await ZynkDatabase.instance.insertPlayEvent(event);
    ref.invalidate(recapControllerProvider);
  }

  void _syncDiscordPresence(PlayerState? prev, PlayerState next) {
    _updateAccurateRecapTracker(next);
    final track = next.currentTrack;
    final trackChanged = track?.id != _rpcTrackId;
    final playingChanged = next.isPlaying != _rpcPlaying;
    final durSec = next.duration.inSeconds;
    final durChanged = (durSec - _rpcDurationSec).abs() >= 2 && durSec > 0;

    final elapsedSinceSync = DateTime.now().difference(_rpcSyncedAt).inMilliseconds;
    final expectedPosMs =
        _rpcPlaying ? (_rpcSyncedPosMs + elapsedSinceSync) : _rpcSyncedPosMs;
    final seeked = next.isPlaying &&
        (next.position.inMilliseconds - expectedPosMs).abs() > 3000;
    final periodicRefresh =
        next.isPlaying && elapsedSinceSync > 20000;

    if (trackChanged || playingChanged) {
      if (trackChanged) {
        unawaited(AndroidPlaybackBridge.updateMetadata(track, next.isPlaying));
      } else {
        unawaited(AndroidPlaybackBridge.updatePlaybackState(next.isPlaying));
      }
    }

    if (trackChanged || playingChanged || durChanged || seeked || periodicRefresh) {
      _rpcTrackId = track?.id;
      _rpcPlaying = next.isPlaying;
      _rpcDurationSec = durSec;
      _rpcSyncedPosMs = next.position.inMilliseconds;
      _rpcSyncedAt = DateTime.now();

      DiscordRpcService.instance.updatePresence(
        track: track,
        isPlaying: next.isPlaying,
        position: next.position,
        duration: next.duration,
      );
    }
  }

  ZynkAudioEngine get _engine => ref.read(audioEngineProvider);
  StreamController<YouTubeEmbedCommand> get _ytCommands =>
      ref.read(youtubeCommandControllerProvider);

  void _bindListeners() {
    if (_listenersBound) return;
    _listenersBound = true;

    _subs.add(
      _engine.positionStream.listen((pos) {
        if (!state.isUsingYouTubeEmbed) {
          state = state.copyWith(position: pos);
        }
      }),
    );
    _subs.add(
      _engine.durationStream.listen((dur) {
        if (!state.isUsingYouTubeEmbed) {
          state = state.copyWith(duration: dur);
        }
      }),
    );
    _subs.add(
      _engine.playingStream.listen((playing) {
        if (!state.isUsingYouTubeEmbed) {
          state = state.copyWith(isPlaying: playing);
        }
      }),
    );
    _subs.add(
      _engine.completedStream.listen((_) {
        if (!state.isUsingYouTubeEmbed) {
          _handleTrackCompleted();
        }
      }),
    );
  }

  /// Syncs state from [YouTubeEmbedDock]. Strictly guards by [reportedGen] and
  /// [isSwitching] so stale ENDED states from a previous video NEVER trigger
  /// accidental multi-track skipping.
  void updateFromYouTubeEmbed({
    required int positionMs,
    required int durationMs,
    required int ytState,
    required int reportedGen,
    bool isSwitching = false,
    bool exhausted = false,
    int errorCode = 0,
  }) {
    if (!state.isUsingYouTubeEmbed || state.isResolvingYouTube) return;
    if (reportedGen != state.playbackGeneration) return;

    if (exhausted) {
      unawaited(_fallbackToOfficialStudioPreview(state.playbackGeneration));
      return;
    }

    if (isSwitching) return;

    // YouTube IFrame states: -1 unstarted, 0 ended, 1 playing, 2 paused, 3 buffering
    final playing = ytState == 1 || ytState == 3;
    state = state.copyWith(
      position: Duration(milliseconds: positionMs.clamp(0, 86400000)),
      duration: durationMs > 0
          ? Duration(milliseconds: durationMs)
          : state.duration,
      isPlaying: playing,
      youtubeErrorCode: errorCode,
    );

    final reachedRealEnd =
        ytState == 0 && (positionMs > 2000 || durationMs > 0);
    if (reachedRealEnd && _endedGenerationHandled != state.playbackGeneration) {
      _endedGenerationHandled = state.playbackGeneration;
      _handleTrackCompleted();
    }
  }

  String? _extractDirectYouTubeId(Track track) {
    if (track.sourceUri.startsWith('youtube:video:')) {
      final id = track.sourceUri.replaceFirst('youtube:video:', '').trim();
      if (id.isNotEmpty && !id.startsWith('demo_')) return id;
    }
    return null;
  }

  Future<void> playTrack(
    Track track, {
    List<Track>? contextQueue,
    bool recordPreviousHistory = true,
  }) async {
    final nextGen = state.playbackGeneration + 1;

    final prev = state.currentTrack;
    final nextHistory = [...state.history];
    if (recordPreviousHistory && prev != null) {
      nextHistory.add(prev);
      if (nextHistory.length > 50) nextHistory.removeAt(0);
    }

    List<Track> nextUpQueue = state.upNextQueue;
    if (contextQueue != null) {
      final idx = contextQueue.indexWhere((t) => t.id == track.id);
      if (idx != -1 && idx + 1 < contextQueue.length) {
        nextUpQueue = contextQueue.sublist(idx + 1);
      } else {
        nextUpQueue = contextQueue.where((t) => t.id != track.id).toList();
      }
      if (state.shuffle) {
        nextUpQueue = [...nextUpQueue]..shuffle(_random);
      }
    }

    // 1. Local audio file OR direct Zynk Creator audio URL -> play natively via media_kit
    final isLocalPlayable = track.source == MusicSource.local &&
        track.sourceUri.isNotEmpty &&
        File(track.sourceUri).existsSync();
    final isDirectCreatorAudio = track.id.startsWith('creator_') &&
        (track.sourceUri.startsWith('https://') ||
            track.sourceUri.startsWith('http://'));

    if (isLocalPlayable || isDirectCreatorAudio) {
      _ytCommands.add(const YouTubeEmbedCommand(type: YouTubeCommandType.pause));
      state = state.copyWith(
        currentTrack: track,
        playbackGeneration: nextGen,
        position: Duration.zero,
        duration: track.duration,
        history: nextHistory,
        upNextQueue: nextUpQueue,
        clearActiveYouTubeVideoId: true,
        clearPlaybackNotice: true,
        isResolvingYouTube: false,
      );
      await _engine.openTrack(track);
      await _engine.setVolume(state.isMuted ? 0 : state.volume);
      state = state.copyWith(isSimulatedPreview: _engine.isSimulatedMode);
      await _recordPlayEvent(track);
      return;
    }

    // 2. Online track -> resolve verified embeddable YouTube candidates & play
    await _engine.pause();
    final directId = _extractDirectYouTubeId(track);
    final cachedCandidates = _resolvedCache[track.id];

    // Fast path (0ms wait!): direct YouTube track OR already prefetched/cached
    if (directId != null || (cachedCandidates != null && cachedCandidates.isNotEmpty)) {
      final allCandidates = <String>[
        ?directId,
        ...?cachedCandidates?.where((id) => id != directId),
      ];
      final primaryId = allCandidates.first;
      state = state.copyWith(
        currentTrack: track,
        playbackGeneration: nextGen,
        position: Duration.zero,
        duration: track.duration,
        history: nextHistory,
        upNextQueue: nextUpQueue,
        activeYouTubeVideoId: primaryId,
        activeYouTubeCandidates: allCandidates,
        isResolvingYouTube: false,
        youtubeErrorCode: 0,
        clearPlaybackNotice: true,
        isPlaying: true,
        isSimulatedPreview: false,
      );
      _ytCommands.add(
        YouTubeEmbedCommand(
          type: YouTubeCommandType.load,
          videoId: primaryId,
          candidates: allCandidates,
          generation: nextGen,
        ),
      );
      _ytCommands.add(
        YouTubeEmbedCommand(
          type: YouTubeCommandType.volume,
          volumePercent: state.isMuted ? 0 : (state.volume * 100).round(),
        ),
      );
      unawaited(_recordPlayEvent(track));
      unawaited(_prefetchNextTrack());
      return;
    }

    state = state.copyWith(
      currentTrack: track,
      playbackGeneration: nextGen,
      position: Duration.zero,
      duration: track.duration,
      history: nextHistory,
      upNextQueue: nextUpQueue,
      isResolvingYouTube: true,
      youtubeErrorCode: 0,
      clearPlaybackNotice: true,
      isSimulatedPreview: false,
    );

    final baseUrl = ref.read(backendUrlProvider);
    final resolvedCandidates = await ref
        .read(zynkBackendServiceProvider)
        .resolveYouTubeCandidates(
          baseUrl: baseUrl,
          title: track.title,
          artist: track.artist,
          album: track.album,
          durationMs: track.durationMs,
        );

    // Abort if user switched tracks while this request was in flight
    if (state.playbackGeneration != nextGen) return;

    if (resolvedCandidates.isNotEmpty) {
      _resolvedCache[track.id] = resolvedCandidates;
      final primaryId = resolvedCandidates.first;
      state = state.copyWith(
        activeYouTubeVideoId: primaryId,
        activeYouTubeCandidates: resolvedCandidates,
        isResolvingYouTube: false,
        youtubeErrorCode: 0,
        isPlaying: true,
        isSimulatedPreview: false,
      );
      _ytCommands.add(
        YouTubeEmbedCommand(
          type: YouTubeCommandType.load,
          videoId: primaryId,
          candidates: resolvedCandidates,
          generation: nextGen,
        ),
      );
      _ytCommands.add(
        YouTubeEmbedCommand(
          type: YouTubeCommandType.volume,
          volumePercent: state.isMuted ? 0 : (state.volume * 100).round(),
        ),
      );
      unawaited(_recordPlayEvent(track));
      unawaited(_prefetchNextTrack());
      return;
    }

    // 3. All YouTube embeds restricted by record label or backend offline ->
    // seamlessly play official studio MP3 preview via native media_kit!
    await _fallbackToOfficialStudioPreview(nextGen);
  }

  Future<void> _fallbackToOfficialStudioPreview(int expectedGen) async {
    final track = state.currentTrack;
    if (track == null || state.playbackGeneration != expectedGen) return;

    _resolvedCache.remove(track.id);
    _ytCommands.add(const YouTubeEmbedCommand(type: YouTubeCommandType.pause));

    final baseUrl = ref.read(backendUrlProvider);
    final freshPreview = await ref
        .read(zynkBackendServiceProvider)
        .fetchOfficialPreviewUrl(
          baseUrl: baseUrl,
          title: track.title,
          artist: track.artist,
        );

    if (state.playbackGeneration != expectedGen) return;

    final playableTrack = freshPreview != null
        ? track.copyWith(sourceUri: freshPreview, durationMs: 30000)
        : track;

    state = state.copyWith(
      clearActiveYouTubeVideoId: true,
      isResolvingYouTube: false,
      youtubeErrorCode: 0,
      position: Duration.zero,
      duration: playableTrack.duration,
      playbackNotice: freshPreview != null
          ? 'Embed bloqueado pela gravadora • Tocando prévia oficial (30s)'
          : 'Embed bloqueado pela gravadora • Clique para abrir no YouTube',
    );

    await _engine.openTrack(playableTrack);
    await _engine.setVolume(state.isMuted ? 0 : state.volume);
    state = state.copyWith(isSimulatedPreview: _engine.isSimulatedMode);
    unawaited(_recordPlayEvent(track));
    unawaited(_prefetchNextTrack());
  }

  Future<void> _prefetchNextTrack() async {
    final nextTrack = state.playNextQueue.isNotEmpty
        ? state.playNextQueue.first
        : (state.upNextQueue.isNotEmpty ? state.upNextQueue.first : null);
    if (nextTrack == null) return;
    if (nextTrack.source == MusicSource.local) return;
    if (_extractDirectYouTubeId(nextTrack) != null) return;
    if (_resolvedCache.containsKey(nextTrack.id)) return;

    final baseUrl = ref.read(backendUrlProvider);
    final candidates = await ref
        .read(zynkBackendServiceProvider)
        .resolveYouTubeCandidates(
          baseUrl: baseUrl,
          title: nextTrack.title,
          artist: nextTrack.artist,
          album: nextTrack.album,
          durationMs: nextTrack.durationMs,
        );
    if (candidates.isNotEmpty) {
      _resolvedCache[nextTrack.id] = candidates;
    }
  }

  Future<void> _recordPlayEvent(Track track) async {
    // Handled accurately by _updateAccurateRecapTracker (counts real seconds played >= 15s)
  }

  void playNext(Track track) {
    state = state.copyWith(
      playNextQueue: [track, ...state.playNextQueue],
    );
  }

  void addToQueue(Track track) {
    state = state.copyWith(
      upNextQueue: [...state.upNextQueue, track],
    );
  }

  void removeFromPlayNext(int index) {
    if (index < 0 || index >= state.playNextQueue.length) return;
    final updated = [...state.playNextQueue]..removeAt(index);
    state = state.copyWith(playNextQueue: updated);
  }

  void removeFromUpNext(int index) {
    if (index < 0 || index >= state.upNextQueue.length) return;
    final updated = [...state.upNextQueue]..removeAt(index);
    state = state.copyWith(upNextQueue: updated);
  }

  void reorderUpNext(int oldIndex, int newIndex) {
    final list = [...state.upNextQueue];
    if (oldIndex < 0 || oldIndex >= list.length) return;
    final item = list.removeAt(oldIndex);
    list.insert(newIndex.clamp(0, list.length), item);
    state = state.copyWith(upNextQueue: list);
  }

  void clearQueue() {
    state = state.copyWith(
      playNextQueue: const [],
      upNextQueue: const [],
    );
  }

  void toggleAutoplay() {
    state = state.copyWith(autoplayEnabled: !state.autoplayEnabled);
  }

  Future<void> togglePlayPause() async {
    if (state.currentTrack == null) return;
    if (state.isUsingYouTubeEmbed) {
      if (state.isPlaying) {
        _ytCommands.add(
          const YouTubeEmbedCommand(type: YouTubeCommandType.pause),
        );
        state = state.copyWith(isPlaying: false);
      } else {
        _ytCommands.add(
          const YouTubeEmbedCommand(type: YouTubeCommandType.play),
        );
        state = state.copyWith(isPlaying: true);
      }
      return;
    }

    if (state.isPlaying) {
      await _engine.pause();
    } else {
      await _engine.play();
    }
  }

  /// Stops YouTube embed playback and dismisses the floating WebView dock
  /// so the user can freely browse and search other tracks.
  Future<void> closeYouTubeDock() async {
    _ytCommands.add(const YouTubeEmbedCommand(type: YouTubeCommandType.pause));
    state = state.copyWith(
      clearActiveYouTubeVideoId: true,
      isPlaying: false,
      isResolvingYouTube: false,
      playbackGeneration: state.playbackGeneration + 1,
    );
  }

  Future<void> seek(Duration position) async {
    state = state.copyWith(position: position);
    if (state.isUsingYouTubeEmbed) {
      _ytCommands.add(
        YouTubeEmbedCommand(
          type: YouTubeCommandType.seek,
          seekSeconds: position.inMilliseconds / 1000.0,
        ),
      );
      return;
    }
    await _engine.seek(position);
  }

  Future<void> next() async {
    if (state.playNextQueue.isNotEmpty) {
      final nextTrack = state.playNextQueue.first;
      final remaining = state.playNextQueue.sublist(1);
      state = state.copyWith(playNextQueue: remaining);
      await playTrack(nextTrack);
      return;
    }

    if (state.upNextQueue.isNotEmpty) {
      final nextTrack = state.upNextQueue.first;
      final remaining = state.upNextQueue.sublist(1);
      state = state.copyWith(upNextQueue: remaining);
      await playTrack(nextTrack);
      return;
    }

    if (state.repeatMode == ZynkRepeatMode.all && state.history.isNotEmpty) {
      final restartList = [
        ...state.history,
        if (state.currentTrack != null) state.currentTrack!,
      ];
      state = state.copyWith(history: const []);
      await playTrack(
        restartList.first,
        contextQueue: restartList,
        recordPreviousHistory: false,
      );
      return;
    }

    // Continuous Auto-Play Radio when queue finishes!
    if (state.autoplayEnabled && state.currentTrack != null && !_isFetchingRadio) {
      _isFetchingRadio = true;
      try {
        final current = state.currentTrack!;
        final exclude = <String>[
          current.id,
          ...state.history.map((t) => t.id),
        ];
        final baseUrl = ref.read(backendUrlProvider);
        final radioTracks = await ref
            .read(zynkBackendServiceProvider)
            .fetchRadioTracks(
              baseUrl: baseUrl,
              artist: current.artist,
              title: current.title,
              excludeIds: exclude,
            );
        if (radioTracks.isNotEmpty) {
          await playTrack(radioTracks.first, contextQueue: radioTracks);
        }
      } finally {
        _isFetchingRadio = false;
      }
    }
  }

  Future<void> previous() async {
    if (state.position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }
    if (state.history.isEmpty) {
      await seek(Duration.zero);
      return;
    }
    final prevTrack = state.history.last;
    final newHistory = state.history.sublist(0, state.history.length - 1);
    final current = state.currentTrack;
    state = state.copyWith(
      history: newHistory,
      upNextQueue: current != null
          ? [current, ...state.upNextQueue]
          : state.upNextQueue,
    );
    await playTrack(prevTrack, recordPreviousHistory: false);
  }

  Future<void> _handleTrackCompleted() async {
    if (state.repeatMode == ZynkRepeatMode.one && state.currentTrack != null) {
      await playTrack(state.currentTrack!, recordPreviousHistory: false);
      return;
    }
    await next();
  }

  Future<void> playShuffled(List<Track> tracks) async {
    if (tracks.isEmpty) return;
    final shuffled = [...tracks]..shuffle(_random);
    state = state.copyWith(shuffle: true);
    await playTrack(shuffled.first, contextQueue: shuffled);
  }

  void toggleShuffle() {
    final nextShuffle = !state.shuffle;
    final reordered = [...state.upNextQueue];
    if (nextShuffle) {
      reordered.shuffle(_random);
    }
    state = state.copyWith(shuffle: nextShuffle, upNextQueue: reordered);
  }

  void cycleRepeat() {
    final nextMode = switch (state.repeatMode) {
      ZynkRepeatMode.off => ZynkRepeatMode.all,
      ZynkRepeatMode.all => ZynkRepeatMode.one,
      ZynkRepeatMode.one => ZynkRepeatMode.off,
    };
    state = state.copyWith(repeatMode: nextMode);
  }

  Future<void> setVolume(double value) async {
    final clamped = value.clamp(0.0, 1.0);
    state = state.copyWith(volume: clamped, isMuted: clamped == 0);
    if (state.isUsingYouTubeEmbed) {
      _ytCommands.add(
        YouTubeEmbedCommand(
          type: YouTubeCommandType.volume,
          volumePercent: (clamped * 100).round(),
        ),
      );
    }
    await _engine.setVolume(clamped);
  }

  Future<void> toggleMute() async {
    final muted = !state.isMuted;
    state = state.copyWith(isMuted: muted);
    if (state.isUsingYouTubeEmbed) {
      _ytCommands.add(
        YouTubeEmbedCommand(
          type: YouTubeCommandType.volume,
          volumePercent: muted ? 0 : (state.volume * 100).round(),
        ),
      );
    }
    await _engine.setVolume(muted ? 0 : state.volume);
  }

  void toggleQueuePanel() {
    final nextOpen = !state.showQueuePanel;
    state = state.copyWith(
      showQueuePanel: nextOpen,
      showLyricsPanel: nextOpen ? false : state.showLyricsPanel,
    );
  }

  void toggleLyricsPanel() {
    final nextOpen = !state.showLyricsPanel;
    state = state.copyWith(
      showLyricsPanel: nextOpen,
      showQueuePanel: nextOpen ? false : state.showQueuePanel,
    );
  }

  void toggleYouTubeDockSize() {
    state = state.copyWith(youtubeDockExpanded: !state.youtubeDockExpanded);
  }

  void syncTrackLikedStatus(String trackId, bool isLiked) {
    if (state.currentTrack?.id == trackId) {
      state = state.copyWith(
        currentTrack: state.currentTrack!.copyWith(isLiked: isLiked),
      );
    }
  }
}

final playerControllerProvider =
    NotifierProvider<PlayerController, PlayerState>(PlayerController.new);
