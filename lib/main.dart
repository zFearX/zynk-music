import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';

/// Shared Windows WebView2 environment configured with
/// `--autoplay-policy=no-user-gesture-required` so the very first track
/// clicked in Zynk Music begins playing automatically with audio.
WebViewEnvironment? zynkWebViewEnvironment;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    MediaKit.ensureInitialized();
  } catch (_) {
    // Fallback gracefully on environments without native media_kit binaries
  }

  if (!kIsWeb && Platform.isWindows) {
    try {
      final supportDir = await getApplicationSupportDirectory();
      zynkWebViewEnvironment = await WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(
          userDataFolder: p.join(supportDir.path, 'webview2_data'),
          additionalBrowserArguments:
              '--autoplay-policy=no-user-gesture-required '
              '--disable-extensions '
              '--disable-background-networking '
              '--disable-sync '
              '--no-first-run',
        ),
      );
    } catch (_) {
      // Fallback to default WebView2 environment if unavailable
    }
  }

  runApp(const ProviderScope(child: ZynkMusicApp()));
}
