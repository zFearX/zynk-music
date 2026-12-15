import 'dart:async';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../main.dart' show zynkWebViewEnvironment;
import '../../../services/sources/zynk_backend_service.dart';
import '../controller/player_controller.dart';

/// Persistent, official YouTube IFrame Player dock powered by [InAppWebView].
///
/// Supports free drag-and-drop positioning anywhere inside the viewport,
/// step zoom (`-` / `+` buttons), and smooth corner drag resizing from 200px
/// up to 640px without ever interrupting audio playback.
class YouTubeEmbedDock extends ConsumerStatefulWidget {
  const YouTubeEmbedDock({
    super.key,
    this.defaultBottomMargin = 18,
  });

  final double defaultBottomMargin;

  @override
  ConsumerState<YouTubeEmbedDock> createState() => _YouTubeEmbedDockState();
}

class _YouTubeEmbedDockState extends ConsumerState<YouTubeEmbedDock> {
  static const double _headerHeight = 32;
  static const double _minWidth = 200;
  static const double _maxDesktopWidth = 640;

  InAppWebViewController? _webCtrl;
  StreamSubscription<YouTubeEmbedCommand>? _cmdSub;
  Timer? _pollTimer;
  int _loadedGen = -1;
  bool _pageLoaded = false;

  double _dockWidth = 264;
  Offset? _position; // null = anchored cleanly at bottom-right until dragged

  @override
  void initState() {
    super.initState();
    _cmdSub = ref
        .read(youtubeCommandControllerProvider)
        .stream
        .listen(_handleCommand);
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 600),
      (_) => _pollState(),
    );
  }

  @override
  void dispose() {
    _cmdSub?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadVideoInWebView(
    String videoId,
    List<String> candidates,
    int generation,
  ) async {
    final ctrl = _webCtrl;
    if (ctrl == null || videoId.isEmpty) return;

    final list = <String>[
      videoId,
      ...candidates.where((id) => id != videoId),
    ];

    if (_pageLoaded) {
      try {
        final switched = await ctrl.evaluateJavascript(
          source: 'window.zynkLoadCandidates(${jsonEncode(list)}, $generation);',
        );
        if (switched == true || switched == 'true') {
          _loadedGen = generation;
          return;
        }
      } catch (_) {}
    }

    final baseUrl = ref.read(backendUrlProvider);
    final url = ref.read(zynkBackendServiceProvider).embedUrlForVideo(
          baseUrl,
          videoId,
          candidates: list,
          generation: generation,
        );
    _loadedGen = generation;
    await ctrl.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
  }

  Future<void> _handleCommand(YouTubeEmbedCommand cmd) async {
    final ctrl = _webCtrl;
    if (ctrl == null) return;

    switch (cmd.type) {
      case YouTubeCommandType.load:
        final id = cmd.videoId;
        if (id == null || id.isEmpty) return;
        await _loadVideoInWebView(id, cmd.candidates, cmd.generation);
      case YouTubeCommandType.play:
        await ctrl.evaluateJavascript(source: 'window.zynkPlay();');
      case YouTubeCommandType.pause:
        await ctrl.evaluateJavascript(source: 'window.zynkPause();');
      case YouTubeCommandType.seek:
        final sec = cmd.seekSeconds ?? 0;
        await ctrl.evaluateJavascript(source: 'window.zynkSeek($sec);');
      case YouTubeCommandType.volume:
        final vol = cmd.volumePercent ?? 85;
        await ctrl.evaluateJavascript(source: 'window.zynkSetVolume($vol);');
    }
  }

  Future<void> _pollState() async {
    final ctrl = _webCtrl;
    final player = ref.read(playerControllerProvider);
    if (ctrl == null || !player.isUsingYouTubeEmbed || player.isResolvingYouTube) {
      return;
    }

    final targetId = player.activeYouTubeVideoId;
    if (targetId != null && _loadedGen != player.playbackGeneration) {
      await _loadVideoInWebView(
        targetId,
        player.activeYouTubeCandidates,
        player.playbackGeneration,
      );
      return;
    }

    try {
      final raw = await ctrl.evaluateJavascript(source: 'window.zynkGetState();');
      if (raw == null) return;

      Map<String, dynamic>? decoded;
      if (raw is Map) {
        decoded = raw.map((k, v) => MapEntry(k.toString(), v));
      } else if (raw is String) {
        final trimmed = raw.trim();
        if (trimmed.isEmpty || trimmed == 'null') return;
        final parsed = jsonDecode(trimmed);
        if (parsed is Map<String, dynamic>) {
          decoded = parsed;
        } else if (parsed is String && parsed.trim().startsWith('{')) {
          decoded = jsonDecode(parsed) as Map<String, dynamic>;
        }
      }

      if (decoded == null) return;
      ref.read(playerControllerProvider.notifier).updateFromYouTubeEmbed(
            positionMs: (decoded['positionMs'] as num?)?.toInt() ?? 0,
            durationMs: (decoded['durationMs'] as num?)?.toInt() ?? 0,
            ytState: (decoded['state'] as num?)?.toInt() ?? -1,
            reportedGen: (decoded['gen'] as num?)?.toInt() ?? -1,
            isSwitching: decoded['switching'] == true,
            exhausted: decoded['exhausted'] == true,
            errorCode: (decoded['errorCode'] as num?)?.toInt() ?? 0,
          );
    } catch (_) {}
  }

  double _maxAllowedWidth(double areaWidth) {
    final limit = (areaWidth - 24).clamp(_minWidth, _maxDesktopWidth);
    return limit;
  }

  Offset _clampPosition(
    Offset pos,
    double dockWidth,
    double totalHeight,
    double areaWidth,
    double areaHeight,
  ) {
    final maxX = (areaWidth - dockWidth - 8).clamp(8.0, double.infinity);
    final maxY = (areaHeight - totalHeight - 8).clamp(8.0, double.infinity);
    return Offset(
      pos.dx.clamp(8.0, maxX),
      pos.dy.clamp(8.0, maxY),
    );
  }

  void _stepSize(double delta, double areaWidth, double areaHeight) {
    final maxW = _maxAllowedWidth(areaWidth);
    final nextWidth = (_dockWidth + delta).clamp(_minWidth, maxW);
    final nextHeight = _headerHeight + (nextWidth * 9 / 16);
    setState(() {
      _dockWidth = nextWidth;
      if (_position != null) {
        _position = _clampPosition(
          _position!,
          nextWidth,
          nextHeight,
          areaWidth,
          areaHeight,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final dockState = ref.watch(
      playerControllerProvider.select(
        (s) => (
          s.activeYouTubeVideoId,
          s.currentTrack?.title,
        ),
      ),
    );
    final videoId = dockState.$1;
    final currentTitle = dockState.$2;

    if (videoId == null || videoId.isEmpty) {
      return const SizedBox.shrink();
    }

    final themeState = ref.watch(zynkThemeProvider);
    final baseUrl = ref.watch(backendUrlProvider);
    final playerSnapshot = ref.read(playerControllerProvider);

    final embedUrl = ref.read(zynkBackendServiceProvider).embedUrlForVideo(
          baseUrl,
          videoId,
          candidates: playerSnapshot.activeYouTubeCandidates,
          generation: playerSnapshot.playbackGeneration,
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final areaW = constraints.maxWidth;
        final areaH = constraints.maxHeight;
        final maxW = _maxAllowedWidth(areaW);
        final width = _dockWidth.clamp(_minWidth, maxW);
        final videoHeight = width * 9 / 16;
        final totalHeight = _headerHeight + videoHeight;

        final defaultPos = Offset(
          (areaW - width - 18).clamp(8.0, double.infinity),
          (areaH - totalHeight - widget.defaultBottomMargin)
              .clamp(8.0, double.infinity),
        );
        final effectivePos = _clampPosition(
          _position ?? defaultPos,
          width,
          totalHeight,
          areaW,
          areaH,
        );

        final canShrink = width > _minWidth + 1;
        final canGrow = width < maxW - 1;

        return Stack(
          children: [
            Positioned(
              left: effectivePos.dx,
              top: effectivePos.dy,
              child: Material(
                color: themeState.preset.surface,
                elevation: 12,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  width: width,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: themeState.preset.border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Draggable top bar for moving the mini-player anywhere
                      MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanUpdate: (details) {
                            setState(() {
                              _position = _clampPosition(
                                effectivePos + details.delta,
                                width,
                                totalHeight,
                                areaW,
                                areaH,
                              );
                            });
                          },
                          child: Container(
                            height: _headerHeight,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            color: themeState.preset.surfaceElevated,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.drag_indicator_rounded,
                                  size: 15,
                                  color: themeState.preset.textSecondary,
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.play_circle_fill_rounded,
                                  size: 13,
                                  color: Color(0xFFFF3B5C),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    currentTitle ?? 'Player Oficial YouTube',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Tooltip(
                                  message: 'Diminuir',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: canShrink
                                        ? () => _stepSize(-72, areaW, areaH)
                                        : null,
                                    child: Padding(
                                      padding: const EdgeInsets.all(3),
                                      child: Icon(
                                        Icons.remove_rounded,
                                        size: 15,
                                        color: canShrink
                                            ? null
                                            : themeState.preset.textSecondary
                                                .withValues(alpha: 0.35),
                                      ),
                                    ),
                                  ),
                                ),
                                Tooltip(
                                  message: 'Aumentar',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: canGrow
                                        ? () => _stepSize(72, areaW, areaH)
                                        : null,
                                    child: Padding(
                                      padding: const EdgeInsets.all(3),
                                      child: Icon(
                                        Icons.add_rounded,
                                        size: 15,
                                        color: canGrow
                                            ? null
                                            : themeState.preset.textSecondary
                                                .withValues(alpha: 0.35),
                                      ),
                                    ),
                                  ),
                                ),
                                Tooltip(
                                  message: 'Abrir no YouTube',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () => launchUrl(
                                      Uri.parse(
                                        'https://www.youtube.com/watch?v=$videoId',
                                      ),
                                      mode: LaunchMode.externalApplication,
                                    ),
                                    child: const Padding(
                                      padding: EdgeInsets.all(3),
                                      child: Icon(
                                        Icons.open_in_new_rounded,
                                        size: 13,
                                      ),
                                    ),
                                  ),
                                ),
                                Tooltip(
                                  message: 'Fechar player',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () => ref
                                        .read(playerControllerProvider.notifier)
                                        .closeYouTubeDock(),
                                    child: const Padding(
                                      padding: EdgeInsets.all(3),
                                      child: Icon(
                                        Icons.close_rounded,
                                        size: 15,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // Video surface + bottom-right smooth drag resize corner
                      Stack(
                        children: [
                          SizedBox(
                            width: width,
                            height: videoHeight,
                            child: InAppWebView(
                              key: const ValueKey('zynk_official_yt_webview'),
                              webViewEnvironment: zynkWebViewEnvironment,
                              initialUrlRequest:
                                  URLRequest(url: WebUri(embedUrl)),
                              initialSettings: InAppWebViewSettings(
                                javaScriptEnabled: true,
                                mediaPlaybackRequiresUserGesture: false,
                                allowsInlineMediaPlayback: true,
                                transparentBackground: true,
                              ),
                              onWebViewCreated: (controller) {
                                _webCtrl = controller;
                                _loadedGen = ref
                                    .read(playerControllerProvider)
                                    .playbackGeneration;
                              },
                              onLoadStop: (controller, _) async {
                                _pageLoaded = true;
                                final current =
                                    ref.read(playerControllerProvider);
                                final vol = current.isMuted
                                    ? 0
                                    : (current.volume * 100).round();
                                await controller.evaluateJavascript(
                                  source:
                                      'window.zynkSetVolume($vol); window.zynkPlay();',
                                );
                              },
                            ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.resizeUpLeftDownRight,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanUpdate: (details) {
                                  final nextW = (_dockWidth + details.delta.dx)
                                      .clamp(_minWidth, maxW);
                                  final nextH =
                                      _headerHeight + (nextW * 9 / 16);
                                  setState(() {
                                    _dockWidth = nextW;
                                    _position = _clampPosition(
                                      effectivePos,
                                      nextW,
                                      nextH,
                                      areaW,
                                      areaH,
                                    );
                                  });
                                },
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    borderRadius: const BorderRadius.only(
                                      topLeft: Radius.circular(8),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.south_east_rounded,
                                    size: 13,
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
