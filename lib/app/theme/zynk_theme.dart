import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme_presets.dart';

class ZynkThemeState {
  const ZynkThemeState({
    required this.preset,
    this.customAccent,
    this.dynamicPlayerColor = true,
    this.layoutStyle = ZynkLayoutStyle.classic,
    this.enableThemeAnimations = true,
  });

  final ZynkThemePreset preset;
  final Color? customAccent;
  final bool dynamicPlayerColor;
  final ZynkLayoutStyle layoutStyle;
  final bool enableThemeAnimations;

  Color get accent => customAccent ?? preset.defaultAccent;
  Color get secondaryAccent =>
      customAccent != null ? accent.withValues(alpha: 0.72) : preset.secondaryAccent;

  bool get shouldAnimateBackground =>
      enableThemeAnimations && preset.isAnimated;

  ZynkThemeState copyWith({
    ZynkThemePreset? preset,
    Color? customAccent,
    bool clearCustomAccent = false,
    bool? dynamicPlayerColor,
    ZynkLayoutStyle? layoutStyle,
    bool? enableThemeAnimations,
  }) {
    return ZynkThemeState(
      preset: preset ?? this.preset,
      customAccent:
          clearCustomAccent ? null : (customAccent ?? this.customAccent),
      dynamicPlayerColor: dynamicPlayerColor ?? this.dynamicPlayerColor,
      layoutStyle: layoutStyle ?? this.layoutStyle,
      enableThemeAnimations:
          enableThemeAnimations ?? this.enableThemeAnimations,
    );
  }

  ThemeData toThemeData() {
    final isDark = preset.brightness == Brightness.dark;
    final onAccent = accent.computeLuminance() > 0.42
        ? const Color(0xFF090B10)
        : Colors.white;

    // Ensure accent-colored text/links/icons always have crisp readability
    // on dark backgrounds (e.g. Crimson, Indigo, Deep Purple themes).
    final accentHsl = HSLColor.fromColor(accent);
    final readableAccent = isDark
        ? (accent.computeLuminance() < 0.28
            ? accentHsl
                .withLightness(accentHsl.lightness.clamp(0.66, 0.78))
                .toColor()
            : accent)
        : (accent.computeLuminance() > 0.45
            ? accentHsl
                .withLightness(accentHsl.lightness.clamp(0.28, 0.42))
                .toColor()
            : accent);

    final colorScheme = ColorScheme(
      brightness: preset.brightness,
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: accent.withValues(alpha: isDark ? 0.24 : 0.16),
      onPrimaryContainer: preset.textPrimary,
      secondary: readableAccent,
      onSecondary: onAccent,
      secondaryContainer: accent.withValues(alpha: isDark ? 0.22 : 0.15),
      onSecondaryContainer: preset.textPrimary,
      error: const Color(0xFFEF4444),
      onError: Colors.white,
      surface: preset.surface,
      onSurface: preset.textPrimary,
      onSurfaceVariant: preset.textSecondary,
      surfaceContainerHighest: preset.surfaceElevated,
      outline: preset.border,
    );

    final baseTextTheme = isDark
        ? ThemeData.dark(useMaterial3: true).textTheme
        : ThemeData.light(useMaterial3: true).textTheme;

    final bodyTheme = GoogleFonts.interTextTheme(baseTextTheme).apply(
      bodyColor: preset.textPrimary,
      displayColor: preset.textPrimary,
    );

    final headingFont = GoogleFonts.plusJakartaSans().fontFamily;

    return ThemeData(
      useMaterial3: true,
      brightness: preset.brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: preset.background,
      canvasColor: preset.surface,
      cardColor: preset.surface,
      dividerColor: preset.border,
      textTheme: bodyTheme.copyWith(
        displaySmall: bodyTheme.displaySmall?.copyWith(
          fontFamily: headingFont,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
        ),
        headlineMedium: bodyTheme.headlineMedium?.copyWith(
          fontFamily: headingFont,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        headlineSmall: bodyTheme.headlineSmall?.copyWith(
          fontFamily: headingFont,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: bodyTheme.titleLarge?.copyWith(
          fontFamily: headingFont,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: bodyTheme.titleMedium?.copyWith(
          fontFamily: headingFont,
          fontWeight: FontWeight.w600,
        ),
        bodySmall: bodyTheme.bodySmall?.copyWith(
          color: preset.textSecondary,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          foregroundColor: onAccent,
          backgroundColor: accent,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: preset.textPrimary,
          backgroundColor: preset.surfaceElevated.withValues(
            alpha: isDark ? 0.55 : 0.85,
          ),
          side: BorderSide(
            color: preset.border.withValues(alpha: isDark ? 0.95 : 1.0),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: readableAccent,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: preset.textPrimary,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: preset.background,
        foregroundColor: preset.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: preset.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: preset.border.withValues(alpha: 0.7)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: preset.surfaceElevated,
        hintStyle: TextStyle(color: preset.textSecondary),
        labelStyle: TextStyle(color: preset.textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: preset.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: preset.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: readableAccent, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: preset.surfaceElevated,
        selectedColor: accent.withValues(alpha: isDark ? 0.28 : 0.18),
        labelStyle: TextStyle(
          color: preset.textPrimary,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: TextStyle(
          color: preset.textPrimary,
          fontWeight: FontWeight.w700,
        ),
        checkmarkColor: readableAccent,
        side: BorderSide(color: preset.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: preset.border,
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: 0.2),
        trackHeight: 3.5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: preset.surface,
        indicatorColor: accent.withValues(alpha: 0.2),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? readableAccent : preset.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? readableAccent : preset.textSecondary,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: preset.surfaceElevated,
        contentTextStyle: TextStyle(color: preset.textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

class ZynkThemeNotifier extends Notifier<ZynkThemeState> {
  static const _kPresetKey = 'zynk_theme_preset_id';
  static const _kAccentKey = 'zynk_theme_custom_accent';
  static const _kDynamicKey = 'zynk_theme_dynamic_player';
  static const _kLayoutKey = 'zynk_layout_style_v1';
  static const _kAnimKey = 'zynk_theme_animations_v1';

  @override
  ZynkThemeState build() {
    _restore();
    return const ZynkThemeState(preset: ZynkThemePresets.obsidian);
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final presetId = prefs.getString(_kPresetKey) ?? ZynkThemePresets.obsidian.id;
    final accentVal = prefs.getInt(_kAccentKey);
    final dynamicColor = prefs.getBool(_kDynamicKey) ?? true;
    final layoutId = prefs.getString(_kLayoutKey);
    final animEnabled = prefs.getBool(_kAnimKey) ?? true;
    state = ZynkThemeState(
      preset: ZynkThemePresets.byId(presetId),
      customAccent: accentVal != null ? Color(accentVal) : null,
      dynamicPlayerColor: dynamicColor,
      layoutStyle: ZynkLayoutStyle.byId(layoutId),
      enableThemeAnimations: animEnabled,
    );
  }

  Future<void> setPreset(ZynkThemePreset preset) async {
    state = state.copyWith(preset: preset, clearCustomAccent: true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPresetKey, preset.id);
    await prefs.remove(_kAccentKey);
  }

  Future<void> setCustomAccent(Color? color) async {
    state = state.copyWith(
      customAccent: color,
      clearCustomAccent: color == null,
    );
    final prefs = await SharedPreferences.getInstance();
    if (color == null) {
      await prefs.remove(_kAccentKey);
    } else {
      await prefs.setInt(_kAccentKey, color.toARGB32());
    }
  }

  Future<void> setDynamicPlayerColor(bool enabled) async {
    state = state.copyWith(dynamicPlayerColor: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDynamicKey, enabled);
  }

  Future<void> setLayoutStyle(ZynkLayoutStyle style) async {
    state = state.copyWith(layoutStyle: style);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLayoutKey, style.id);
  }

  Future<void> setThemeAnimations(bool enabled) async {
    state = state.copyWith(enableThemeAnimations: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAnimKey, enabled);
  }
}

final zynkThemeProvider =
    NotifierProvider<ZynkThemeNotifier, ZynkThemeState>(ZynkThemeNotifier.new);
