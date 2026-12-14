import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/models/track.dart';

/// Clean bridge to Android's native [MainActivity] & [ZynkPlaybackService]
/// (notification media controls, Picture-in-Picture, and OLED Pocket Mode keep-screen-on).
/// Safe no-op on Windows/non-Android platforms.
class AndroidPlaybackBridge {
  AndroidPlaybackBridge._();

  static const MethodChannel _channel = MethodChannel('zynk/playback');

  static void bindCallbacks({
    required void Function(String action) onMediaAction,
    required void Function(bool isInPip) onPipChanged,
  }) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onAction') {
        final action = call.arguments?.toString();
        if (action != null && action.isNotEmpty) {
          onMediaAction(action);
        }
      } else if (call.method == 'onPipChanged') {
        onPipChanged(call.arguments == true);
      }
    });
  }

  static Future<void> updateMetadata(Track? track, bool isPlaying) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('updateMetadata', {
        'title': track?.title ?? 'Zynk Music',
        'artist': track?.artist ?? 'Pronto para tocar',
        'artworkUrl': track?.artworkUrl,
        'isPlaying': isPlaying,
      });
    } catch (_) {}
  }

  static Future<void> updatePlaybackState(bool isPlaying) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('updatePlaybackState', {
        'isPlaying': isPlaying,
      });
    } catch (_) {}
  }

  static Future<bool> enterPip() async {
    if (!Platform.isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('enterPip');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setKeepScreenOn(bool keepOn) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('setKeepScreenOn', {'keepOn': keepOn});
    } catch (_) {}
  }
}
