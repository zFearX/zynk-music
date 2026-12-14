import 'package:material_ui/material_ui.dart';

enum ZynkAnimatedEffect {
  none,
  aurora,
  cyberpulse,
  nebula,
  solarFlare,
  deepOcean,
  matrixPulse,
}

enum ZynkLayoutStyle {
  classic(
    id: 'classic',
    name: 'Clássico',
    subtitle: 'Barra lateral completa com suas playlists sempre à mão',
  ),
  compact(
    id: 'compact',
    name: 'Compacto',
    subtitle: 'Barra lateral fina só com ícones e mais espaço pras capas',
  ),
  floating(
    id: 'floating',
    name: 'Flutuante (Glass)',
    subtitle: 'Dock arredondado flutuante estilo moderno no PC e celular',
  ),
  minimal(
    id: 'minimal',
    name: 'Minimalista (Topo)',
    subtitle: 'Navegação limpa no topo, 100% da largura livre pro conteúdo',
  );

  const ZynkLayoutStyle({
    required this.id,
    required this.name,
    required this.subtitle,
  });

  final String id;
  final String name;
  final String subtitle;

  static ZynkLayoutStyle byId(String? id) {
    return ZynkLayoutStyle.values.firstWhere(
      (s) => s.id == id,
      orElse: () => ZynkLayoutStyle.classic,
    );
  }
}

class ZynkThemePreset {
  const ZynkThemePreset({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.defaultAccent,
    required this.secondaryAccent,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    this.tertiaryAccent,
    this.animatedEffect = ZynkAnimatedEffect.none,
  });

  final String id;
  final String name;
  final String subtitle;
  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color defaultAccent;
  final Color secondaryAccent;
  final Color? tertiaryAccent;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final ZynkAnimatedEffect animatedEffect;

  bool get isAnimated => animatedEffect != ZynkAnimatedEffect.none;
}

class ZynkThemePresets {
  static const obsidian = ZynkThemePreset(
    id: 'obsidian',
    name: 'Zynk Obsidian',
    subtitle: 'Slate profundo com brilho ciano e violeta',
    brightness: Brightness.dark,
    background: Color(0xFF090B10),
    surface: Color(0xFF111520),
    surfaceElevated: Color(0xFF192030),
    defaultAccent: Color(0xFF22D3EE),
    secondaryAccent: Color(0xFF8B5CF6),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF94A3B8),
    border: Color(0xFF21293B),
  );

  static const emerald = ZynkThemePreset(
    id: 'emerald',
    name: 'Spotify Carbon',
    subtitle: 'Carvão fosco com verde esmeralda icônico',
    brightness: Brightness.dark,
    background: Color(0xFF0C0E0D),
    surface: Color(0xFF141716),
    surfaceElevated: Color(0xFF1E2321),
    defaultAccent: Color(0xFF1ED760),
    secondaryAccent: Color(0xFF10B981),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFA1ACA6),
    border: Color(0xFF242B27),
  );

  static const crimson = ZynkThemePreset(
    id: 'crimson',
    name: 'Apple Midnight',
    subtitle: 'Preto cinematográfico com carmesim vivo',
    brightness: Brightness.dark,
    background: Color(0xFF0A0A0E),
    surface: Color(0xFF14141B),
    surfaceElevated: Color(0xFF1F1F29),
    defaultAccent: Color(0xFFFA2D48),
    secondaryAccent: Color(0xFFFF6B81),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFA3A3B5),
    border: Color(0xFF282836),
  );

  static const violet = ZynkThemePreset(
    id: 'violet',
    name: 'Velvet Amethyst',
    subtitle: 'Índigo noturno elegante com lilás luminoso',
    brightness: Brightness.dark,
    background: Color(0xFF0A0814),
    surface: Color(0xFF131024),
    surfaceElevated: Color(0xFF1E1938),
    defaultAccent: Color(0xFFA78BFA),
    secondaryAccent: Color(0xFFEC4899),
    textPrimary: Color(0xFFF5F3FF),
    textSecondary: Color(0xFFA49BC4),
    border: Color(0xFF2B244D),
  );

  static const amber = ZynkThemePreset(
    id: 'amber',
    name: 'Sunset Amber',
    subtitle: 'Espresso quente com dourado âmbar',
    brightness: Brightness.dark,
    background: Color(0xFF100C0A),
    surface: Color(0xFF191310),
    surfaceElevated: Color(0xFF261D18),
    defaultAccent: Color(0xFFF59E0B),
    secondaryAccent: Color(0xFFFB7185),
    textPrimary: Color(0xFFFFFBF5),
    textSecondary: Color(0xFFB8A394),
    border: Color(0xFF342720),
  );

  static const oceanic = ZynkThemePreset(
    id: 'oceanic',
    name: 'Oceanic Teal',
    subtitle: 'Azul abissal com destaque turquesa suave',
    brightness: Brightness.dark,
    background: Color(0xFF071018),
    surface: Color(0xFF0D1B28),
    surfaceElevated: Color(0xFF15293B),
    defaultAccent: Color(0xFF2DD4BF),
    secondaryAccent: Color(0xFF38BDF8),
    textPrimary: Color(0xFFF0F9FF),
    textSecondary: Color(0xFF8CA9C0),
    border: Color(0xFF1E364D),
  );

  static const rose = ZynkThemePreset(
    id: 'rose',
    name: 'Rose Quartz',
    subtitle: 'Ameixa escuro sofisticado com rosa neon',
    brightness: Brightness.dark,
    background: Color(0xFF110A10),
    surface: Color(0xFF1B111A),
    surfaceElevated: Color(0xFF291928),
    defaultAccent: Color(0xFFF472B6),
    secondaryAccent: Color(0xFFC084FC),
    textPrimary: Color(0xFFFDF2F8),
    textSecondary: Color(0xFFB89CB3),
    border: Color(0xFF382336),
  );

  static const nord = ZynkThemePreset(
    id: 'nord',
    name: 'Nord Frost',
    subtitle: 'Cinza nórdico suave com azul ártico',
    brightness: Brightness.dark,
    background: Color(0xFF191E28),
    surface: Color(0xFF222936),
    surfaceElevated: Color(0xFF2C3546),
    defaultAccent: Color(0xFF88C0D0),
    secondaryAccent: Color(0xFF81A1C1),
    textPrimary: Color(0xFFECEFF4),
    textSecondary: Color(0xFFA5B2C6),
    border: Color(0xFF374256),
  );

  static const amoled = ZynkThemePreset(
    id: 'amoled',
    name: 'AMOLED Pure',
    subtitle: 'Preto absoluto #000000 de alto contraste',
    brightness: Brightness.dark,
    background: Color(0xFF000000),
    surface: Color(0xFF0A0B0E),
    surfaceElevated: Color(0xFF14171D),
    defaultAccent: Color(0xFF38BDF8),
    secondaryAccent: Color(0xFF818CF8),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFF8D96A5),
    border: Color(0xFF1C2029),
  );

  static const light = ZynkThemePreset(
    id: 'light',
    name: 'Porcelain Light',
    subtitle: 'Claro editorial com cards brancos e índigo',
    brightness: Brightness.light,
    background: Color(0xFFF5F7FB),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFEDF1F8),
    defaultAccent: Color(0xFF4F46E5),
    secondaryAccent: Color(0xFF0EA5E9),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    border: Color(0xFFDCE3F0),
  );

  // --- Animated Ultra-Light GPU Themes ---
  static const auroraBorealis = ZynkThemePreset(
    id: 'aurora_borealis',
    name: 'Aurora Borealis',
    subtitle: 'Ondas suaves de esmeralda, ciano e violeta',
    brightness: Brightness.dark,
    background: Color(0xFF060B12),
    surface: Color(0xFF0C1521),
    surfaceElevated: Color(0xFF132234),
    defaultAccent: Color(0xFF34D399),
    secondaryAccent: Color(0xFF22D3EE),
    tertiaryAccent: Color(0xFF8B5CF6),
    textPrimary: Color(0xFFF0FDFA),
    textSecondary: Color(0xFF8FAFC2),
    border: Color(0xFF1B2E42),
    animatedEffect: ZynkAnimatedEffect.aurora,
  );

  static const cyberpulse = ZynkThemePreset(
    id: 'cyberpulse',
    name: 'Cyberpulse Neon',
    subtitle: 'Pulso luminoso magenta e ciano futurista',
    brightness: Brightness.dark,
    background: Color(0xFF090612),
    surface: Color(0xFF130D24),
    surfaceElevated: Color(0xFF1E1438),
    defaultAccent: Color(0xFFFF2E93),
    secondaryAccent: Color(0xFF00F0FF),
    tertiaryAccent: Color(0xFF9333EA),
    textPrimary: Color(0xFFFDF4FF),
    textSecondary: Color(0xFFA99BC7),
    border: Color(0xFF2E1E4F),
    animatedEffect: ZynkAnimatedEffect.cyberpulse,
  );

  static const nebulaDrift = ZynkThemePreset(
    id: 'nebula_drift',
    name: 'Nebula Drift',
    subtitle: 'Nebulosa espacial índigo, roxo e dourado',
    brightness: Brightness.dark,
    background: Color(0xFF070611),
    surface: Color(0xFF110F24),
    surfaceElevated: Color(0xFF1B1838),
    defaultAccent: Color(0xFFC084FC),
    secondaryAccent: Color(0xFF6366F1),
    tertiaryAccent: Color(0xFFF59E0B),
    textPrimary: Color(0xFFF5F3FF),
    textSecondary: Color(0xFF9E9AC4),
    border: Color(0xFF28234C),
    animatedEffect: ZynkAnimatedEffect.nebula,
  );

  static const solarFlare = ZynkThemePreset(
    id: 'solar_flare',
    name: 'Solar Flare',
    subtitle: 'Brilho quente de pôr do sol âmbar e coral',
    brightness: Brightness.dark,
    background: Color(0xFF100807),
    surface: Color(0xFF1B0F0D),
    surfaceElevated: Color(0xFF291714),
    defaultAccent: Color(0xFFFF7A18),
    secondaryAccent: Color(0xFFFF3D77),
    tertiaryAccent: Color(0xFFFACC15),
    textPrimary: Color(0xFFFFF7ED),
    textSecondary: Color(0xFFC2A092),
    border: Color(0xFF3A211C),
    animatedEffect: ZynkAnimatedEffect.solarFlare,
  );

  static const deepOcean = ZynkThemePreset(
    id: 'deep_ocean',
    name: 'Deep Ocean',
    subtitle: 'Reflexos suaves de azul abissal e água-marinha',
    brightness: Brightness.dark,
    background: Color(0xFF050C14),
    surface: Color(0xFF0A1726),
    surfaceElevated: Color(0xFF11243B),
    defaultAccent: Color(0xFF38BDF8),
    secondaryAccent: Color(0xFF2DD4BF),
    tertiaryAccent: Color(0xFF3B82F6),
    textPrimary: Color(0xFFF0F9FF),
    textSecondary: Color(0xFF8AA8C2),
    border: Color(0xFF18314C),
    animatedEffect: ZynkAnimatedEffect.deepOcean,
  );

  static const matrixPulse = ZynkThemePreset(
    id: 'matrix_pulse',
    name: 'Matrix Pulse',
    subtitle: 'Preto digital com varredura esmeralda sutil',
    brightness: Brightness.dark,
    background: Color(0xFF040A06),
    surface: Color(0xFF0A140D),
    surfaceElevated: Color(0xFF122217),
    defaultAccent: Color(0xFF00FF87),
    secondaryAccent: Color(0xFF10B981),
    tertiaryAccent: Color(0xFF22D3EE),
    textPrimary: Color(0xFFECFDF5),
    textSecondary: Color(0xFF86B098),
    border: Color(0xFF193222),
    animatedEffect: ZynkAnimatedEffect.matrixPulse,
  );

  static const List<ZynkThemePreset> animated = [
    auroraBorealis,
    cyberpulse,
    nebulaDrift,
    solarFlare,
    deepOcean,
    matrixPulse,
  ];

  static const List<ZynkThemePreset> classic = [
    obsidian,
    emerald,
    crimson,
    violet,
    amber,
    oceanic,
    rose,
    nord,
    amoled,
    light,
  ];

  static const List<ZynkThemePreset> all = [
    ...classic,
    ...animated,
  ];

  static const List<Color> customAccentSwatches = [
    Color(0xFF22D3EE),
    Color(0xFF1ED760),
    Color(0xFFFA2D48),
    Color(0xFFA78BFA),
    Color(0xFF38BDF8),
    Color(0xFFF59E0B),
    Color(0xFFF472B6),
    Color(0xFF2DD4BF),
    Color(0xFF4F46E5),
    Color(0xFFFACC15),
    Color(0xFFFB7185),
    Color(0xFF88C0D0),
  ];

  static ZynkThemePreset byId(String id) {
    return all.firstWhere(
      (preset) => preset.id == id,
      orElse: () => obsidian,
    );
  }
}
