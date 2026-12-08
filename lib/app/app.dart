import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';
import 'theme/zynk_theme.dart';

class ZynkMusicApp extends ConsumerWidget {
  const ZynkMusicApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(zynkThemeProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Zynk Music',
      debugShowCheckedModeBanner: false,
      theme: themeState.toThemeData(),
      routerConfig: router,
    );
  }
}
