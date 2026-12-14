import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/player/controller/player_controller.dart';
import '../../services/platform/android_playback_bridge.dart';

/// State provider controlling OLED Pocket Mode (pure black screen + touch lock).
class PocketModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void enable() {
    state = true;
    unawaited(AndroidPlaybackBridge.setKeepScreenOn(true));
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
  }

  void disable() {
    state = false;
    unawaited(AndroidPlaybackBridge.setKeepScreenOn(false));
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      ),
    );
  }

  void toggle() => state ? disable() : enable();
}

final pocketModeProvider =
    NotifierProvider<PocketModeNotifier, bool>(PocketModeNotifier.new);

/// Full-screen pure black (#000000) OLED Pocket Mode overlay with touch lock.
///
/// Turns off OLED pixels to save battery while keeping the official player
/// alive without accidental pocket taps. Requires holding the unlock button
/// for 1.5 seconds to exit.
class PocketModeOverlay extends ConsumerStatefulWidget {
  const PocketModeOverlay({super.key});

  @override
  ConsumerState<PocketModeOverlay> createState() => _PocketModeOverlayState();
}

class _PocketModeOverlayState extends ConsumerState<PocketModeOverlay> {
  static const int _holdDurationMs = 1500;
  Timer? _holdTimer;
  Timer? _clockTimer;
  double _holdProgress = 0.0;
  bool _hintVisible = true;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _hintVisible = false);
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  void _startHold() {
    _holdTimer?.cancel();
    final startedAt = DateTime.now();
    setState(() {
      _hintVisible = true;
      _holdProgress = 0.02;
    });
    _holdTimer = Timer.periodic(const Duration(milliseconds: 30), (t) {
      final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
      final p = (elapsed / _holdDurationMs).clamp(0.0, 1.0);
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _holdProgress = p);
      if (p >= 1.0) {
        t.cancel();
        ref.read(pocketModeProvider.notifier).disable();
      }
    });
  }

  void _cancelHold() {
    _holdTimer?.cancel();
    if (mounted) {
      setState(() => _holdProgress = 0.0);
    }
  }

  void _brieflyShowControls() {
    setState(() => _hintVisible = true);
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted && _holdProgress == 0.0) {
        setState(() => _hintVisible = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final track = ref.watch(playerControllerProvider.select((s) => s.currentTrack));
    final isPlaying =
        ref.watch(playerControllerProvider.select((s) => s.isPlaying));
    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');

    return Positioned.fill(
      child: Material(
        color: const Color(0xFF000000),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _brieflyShowControls,
          child: SafeArea(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: _hintVisible || _holdProgress > 0 ? 1.0 : 0.14,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 16,
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'MODO BOLSO OLED',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.45),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.4,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$hh:$mm',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.38),
                            fontSize: 52,
                            fontWeight: FontWeight.w300,
                            letterSpacing: 2,
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (track != null) ...[
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${track.artist} • ${isPlaying ? "Tocando" : "Pausado"}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.32),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                    GestureDetector(
                      onTapDown: (_) => _startHold(),
                      onTapUp: (_) => _cancelHold(),
                      onTapCancel: _cancelHold,
                      child: Container(
                        width: 240,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: _holdProgress > 0 ? 0.55 : 0.16,
                            ),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.lock_open_rounded,
                                  size: 16,
                                  color: Colors.white.withValues(alpha: 0.65),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _holdProgress > 0
                                      ? 'Desbloqueando...'
                                      : 'Segure para desbloquear',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.65),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            if (_holdProgress > 0) ...[
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: _holdProgress,
                                  minHeight: 3,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.12),
                                  valueColor: const AlwaysStoppedAnimation(
                                    Color(0xFF00E5FF),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
