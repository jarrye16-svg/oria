import 'package:flutter/material.dart';

import '../core/browser_chrome.dart';

/// Cores do Ovinci para um tema (claro ou escuro).
///
/// O tema claro guarda exatamente as cores que o app já usava. O escuro tem
/// uma correspondente para cada uma delas.
@immutable
class OriaPalette {
  const OriaPalette({
    required this.brightness,
    required this.blue,
    required this.blueFill,
    required this.blueDark,
    required this.blueLight,
    required this.surface,
    required this.background,
    required this.surfaceAlt,
    required this.cardBorder,
    required this.text,
    required this.muted,
    required this.danger,
    required this.success,
    required this.soft,
    required this.shadow,
    required this.heroStart,
    required this.heroEnd,
    required this.heroShadow,
    required this.partial,
    required this.partialText,
    required this.paidSurface,
    required this.successSoft,
    required this.successBorder,
    required this.successBanner,
    required this.dangerSoft,
    required this.dangerButton,
    required this.errorSurface,
    required this.errorBorder,
    required this.errorSoft,
    required this.accentAlt,
    required this.blueSoft,
    required this.avatarBg,
    required this.infoSurface,
    required this.warnSurface,
    required this.warnBorder,
    required this.warnText,
    required this.nav,
  });

  final Brightness brightness;

  /// Azul de ícones, textos e indicadores.
  final Color blue;

  /// Azul de preenchimento: botões, chips selecionados, botão Novo.
  final Color blueFill;

  /// Azul forte de valores e títulos em destaque.
  final Color blueDark;
  final Color blueLight;
  final Color surface;
  final Color background;
  final Color surfaceAlt;
  final Color cardBorder;
  final Color text;
  final Color muted;
  final Color danger;
  final Color success;
  final Color soft;
  final Color shadow;

  /// Gradiente dos cabeçalhos azuis.
  final Color heroStart;
  final Color heroEnd;
  final Color heroShadow;
  final Color partial;
  final Color partialText;
  final Color paidSurface;
  final Color successSoft;
  final Color successBorder;
  final Color successBanner;
  final Color dangerSoft;
  final Color dangerButton;
  final Color errorSurface;
  final Color errorBorder;
  final Color errorSoft;
  final Color accentAlt;
  final Color blueSoft;
  final Color avatarBg;
  final Color infoSurface;
  final Color warnSurface;
  final Color warnBorder;
  final Color warnText;
  final Color nav;

  static const light = OriaPalette(
    brightness: Brightness.light,
    blue: Color(0xFF2453D4),
    blueFill: Color(0xFF2453D4),
    blueDark: Color(0xFF102B6B),
    blueLight: Color(0xFF4CC6F0),
    surface: Color(0xFFFFFFFF),
    background: Color(0xFFF4F7FC),
    surfaceAlt: Color(0xFFEFF4FF),
    cardBorder: Color(0xFFE3EAF5),
    text: Color(0xFF0F172A),
    muted: Color(0xFF64748B),
    danger: Color(0xFFDC2626),
    success: Color(0xFF15803D),
    soft: Color(0xFFF8FBFF),
    shadow: Color(0x140F172A),
    heroStart: Color(0xFF2453D4),
    heroEnd: Color(0xFF102B6B),
    heroShadow: Color(0x262453D4),
    partial: Color(0xFFCA8A04),
    partialText: Color(0xFF93510D),
    paidSurface: Color(0xFFF0FDF4),
    successSoft: Color(0xFFE9FFF1),
    successBorder: Color(0xFFBBF7D0),
    successBanner: Color(0xFFDCFCE7),
    dangerSoft: Color(0xFFFFF3F4),
    dangerButton: Color(0xFFFFEDEE),
    errorSurface: Color(0xFFFFF1F2),
    errorBorder: Color(0xFFFDA4AF),
    errorSoft: Color(0xFFFFE4E6),
    accentAlt: Color(0xFF204AC6),
    blueSoft: Color(0xFFEDF2FF),
    avatarBg: Color(0xFFEFF6FF),
    infoSurface: Color(0xFFEAF6FF),
    warnSurface: Color(0xFFFFF7ED),
    warnBorder: Color(0xFFFED7AA),
    warnText: Color(0xFF9A3412),
    nav: Color(0xFFFFFFFF),
  );

  static const dark = OriaPalette(
    brightness: Brightness.dark,
    blue: Color(0xFF8EA9FF),
    blueFill: Color(0xFF3B6BF0),
    blueDark: Color(0xFFB5C6FF),
    blueLight: Color(0xFF67D2F5),
    surface: Color(0xFF141C2E),
    background: Color(0xFF0B1220),
    surfaceAlt: Color(0xFF1C2840),
    cardBorder: Color(0xFF26344F),
    text: Color(0xFFE8EDF6),
    muted: Color(0xFF97A4BA),
    danger: Color(0xFFF87171),
    success: Color(0xFF4ADE80),
    soft: Color(0xFF111A2B),
    shadow: Color(0x00000000),
    heroStart: Color(0xFF2448BE),
    heroEnd: Color(0xFF0D1B47),
    heroShadow: Color(0x00000000),
    partial: Color(0xFFFACC15),
    partialText: Color(0xFFFBBF77),
    paidSurface: Color(0xFF0E2419),
    successSoft: Color(0xFF0E2419),
    successBorder: Color(0xFF1E5234),
    successBanner: Color(0xFF0E2A1A),
    dangerSoft: Color(0xFF2A1418),
    dangerButton: Color(0xFF3A1A1F),
    errorSurface: Color(0xFF2A1216),
    errorBorder: Color(0xFF7F2A36),
    errorSoft: Color(0xFF3A1A1F),
    accentAlt: Color(0xFF8EA9FF),
    blueSoft: Color(0xFF1C2840),
    avatarBg: Color(0xFF1C2840),
    infoSurface: Color(0xFF17233F),
    warnSurface: Color(0xFF2A1C0E),
    warnBorder: Color(0xFF6B3F12),
    warnText: Color(0xFFFDBA74),
    nav: Color(0xFF0F1626),
  );
}

/// Acesso às cores do tema ativo.
///
/// As telas leem `OriaTheme.text`, `OriaTheme.surface` etc. Quando o tema
/// muda, [OriaThemeSync] troca a paleta e reconstrói as telas abertas.
class OriaTheme {
  OriaTheme._();

  static OriaPalette _palette = OriaPalette.light;

  static OriaPalette get palette => _palette;
  static bool get isDark => _palette.brightness == Brightness.dark;

  static void usePalette(Brightness brightness) {
    _palette =
        brightness == Brightness.dark ? OriaPalette.dark : OriaPalette.light;
    syncBrowserChrome(_palette.background.toARGB32());
  }

  /// Azul-marinho fixo, para texto sobre fundo branco nos dois temas.
  static const navy = Color(0xFF102B6B);

  static Color get blue => _palette.blue;
  static Color get blueFill => _palette.blueFill;
  static Color get blueDark => _palette.blueDark;
  static Color get blueLight => _palette.blueLight;
  static Color get surface => _palette.surface;
  static Color get background => _palette.background;
  static Color get surfaceAlt => _palette.surfaceAlt;
  static Color get cardBorder => _palette.cardBorder;
  static Color get text => _palette.text;
  static Color get muted => _palette.muted;
  static Color get danger => _palette.danger;
  static Color get success => _palette.success;
  static Color get soft => _palette.soft;
  static Color get shadow => _palette.shadow;
  static Color get heroStart => _palette.heroStart;
  static Color get heroEnd => _palette.heroEnd;
  static Color get heroShadow => _palette.heroShadow;
  static Color get partial => _palette.partial;
  static Color get partialText => _palette.partialText;
  static Color get paidSurface => _palette.paidSurface;
  static Color get successSoft => _palette.successSoft;
  static Color get successBorder => _palette.successBorder;
  static Color get successBanner => _palette.successBanner;
  static Color get dangerSoft => _palette.dangerSoft;
  static Color get dangerButton => _palette.dangerButton;
  static Color get errorSurface => _palette.errorSurface;
  static Color get errorBorder => _palette.errorBorder;
  static Color get errorSoft => _palette.errorSoft;
  static Color get accentAlt => _palette.accentAlt;
  static Color get blueSoft => _palette.blueSoft;
  static Color get avatarBg => _palette.avatarBg;
  static Color get infoSurface => _palette.infoSurface;
  static Color get warnSurface => _palette.warnSurface;
  static Color get warnBorder => _palette.warnBorder;
  static Color get warnText => _palette.warnText;

  static ThemeData? _lightTheme;
  static ThemeData? _darkTheme;

  static ThemeData light() => _lightTheme ??= _build(OriaPalette.light);
  static ThemeData dark() => _darkTheme ??= _build(OriaPalette.dark);

  static ThemeData _build(OriaPalette p) {
    final isDark = p.brightness == Brightness.dark;
    final scheme = isDark
        ? ColorScheme.fromSeed(
            seedColor: OriaPalette.light.blue,
            brightness: Brightness.dark,
            primary: p.blueFill,
            onPrimary: Colors.white,
            secondary: p.blueDark,
            surface: p.surface,
            onSurface: p.text,
            error: p.danger,
          )
        : ColorScheme.fromSeed(
            seedColor: p.blue,
            brightness: Brightness.light,
            primary: p.blue,
            secondary: p.blueDark,
            surface: p.surface,
          );

    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: p.background,
      fontFamily: 'OriaSans',
    );
    final appTextTheme = base.textTheme.apply(fontFamily: 'OriaSans');
    final themed = base.copyWith(
      appBarTheme: AppBarTheme(
        elevation: 0,
        centerTitle: false,
        backgroundColor: Colors.transparent,
        foregroundColor: p.text,
        titleTextStyle: TextStyle(
          color: p.text,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      textTheme: appTextTheme.copyWith(
        headlineLarge: TextStyle(
          color: p.text,
          fontWeight: FontWeight.w900,
          letterSpacing: -1.1,
        ),
        headlineMedium: TextStyle(
          color: p.text,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.8,
        ),
        titleLarge: TextStyle(
          color: p.text,
          fontWeight: FontWeight.w800,
        ),
        titleMedium: TextStyle(
          color: p.text,
          fontWeight: FontWeight.w700,
        ),
        bodyMedium: TextStyle(
          color: p.text,
          height: 1.35,
        ),
        bodySmall: TextStyle(
          color: p.muted,
          height: 1.35,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: p.surface,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: p.cardBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: p.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: p.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: p.blue, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.blueFill,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.blueFill,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: p.text,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          side: BorderSide(color: p.cardBorder),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: p.surfaceAlt,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: TextStyle(fontWeight: FontWeight.w700, color: p.text),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      dividerTheme: DividerThemeData(
        color: p.cardBorder,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.nav,
        height: 74,
        indicatorColor: p.blue.withValues(alpha: isDark ? 0.16 : 0.12),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? p.blue : p.muted);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected ? p.blue : p.muted,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
            fontSize: 12,
          );
        }),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.blueFill,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        showDragHandle: true,
        surfaceTintColor: p.surface,
      ),
    );

    if (!isDark) return themed;

    return themed.copyWith(
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.text,
        contentTextStyle: TextStyle(color: p.background),
      ),
    );
  }
}
