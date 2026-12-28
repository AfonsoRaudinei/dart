import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:soloforte_app/core/ui/sheets/sheet_tokens.dart';
import 'design_tokens.dart';

/// O novo Tema Premium do aplicativo (Responsável pela Fase 1)
class PremiumAppTheme {
  static const Color _greenAccent = PremiumTokens.brandGreenAccessible;
  static const Color _blueAccent = Color(0xFF1B6EE0);

  /// Fonte do sistema em todos os estilos. Sem `fontFamily`, o iOS aplica
  /// CupertinoSystemDisplay da tipografia Material nos títulos grandes, que
  /// desenha diferente; `CupertinoSystemText` cai na fonte padrão da engine
  /// (no Android também).
  static const String _systemFontFamily = 'CupertinoSystemText';

  static ThemeData themeFor(String mode) {
    final themeId = switch (mode) {
      'blue' => 'blue',
      'black' => 'black',
      _ => 'green',
    };
    final base = switch (mode) {
      'blue' => _buildLightTheme(_blueAccent),
      'black' => darkTheme,
      'green' || _ => lightTheme,
    };
    // Append/replace only the semantic extension — cores/shapes intocados.
    return base.copyWith(
      extensions: <ThemeExtension<dynamic>>[
        SoloForteThemeExtension(themeId: themeId),
      ],
    );
  }

  static ThemeMode themeModeFor(String mode) {
    return mode == 'black' ? ThemeMode.dark : ThemeMode.light;
  }

  // ============================================
  // TEXT THEMES: fonte do sistema — cor primária (títulos/corpo) vs secundária (metadados)
  // Verde/Azul: PremiumTokens text*Light · Black: text*Dark
  // ============================================

  static TextStyle _text({
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    double letterSpacing = 0,
    double? height,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static TextTheme _buildTextTheme(
    Color primaryTextColor,
    Color secondaryTextColor,
  ) {
    TextStyle primary({
      required double size,
      required FontWeight weight,
      double letterSpacing = 0,
    }) =>
        _text(
          fontSize: size,
          fontWeight: weight,
          color: primaryTextColor,
          letterSpacing: letterSpacing,
        );

    TextStyle secondary({
      required double size,
      required FontWeight weight,
      double letterSpacing = 0,
    }) =>
        _text(
          fontSize: size,
          fontWeight: weight,
          color: secondaryTextColor,
          letterSpacing: letterSpacing,
        );

    return TextTheme(
      displayLarge: primary(size: 34, weight: FontWeight.w700, letterSpacing: 0.37),
      displayMedium: primary(size: 28, weight: FontWeight.w700, letterSpacing: 0.36),
      displaySmall: primary(size: 22, weight: FontWeight.w700, letterSpacing: 0.35),
      headlineLarge: primary(size: 28, weight: FontWeight.w700),
      headlineMedium: primary(size: 24, weight: FontWeight.w600),
      headlineSmall: primary(size: 20, weight: FontWeight.w600),
      titleLarge: primary(size: 20, weight: FontWeight.w600, letterSpacing: -0.4),
      titleMedium: primary(size: 17, weight: FontWeight.w600, letterSpacing: -0.4),
      titleSmall: primary(size: 15, weight: FontWeight.w600),
      bodyLarge: primary(size: 17, weight: FontWeight.w400, letterSpacing: -0.4),
      bodyMedium: secondary(size: 15, weight: FontWeight.w500),
      bodySmall: secondary(size: 13, weight: FontWeight.w400),
      labelLarge: primary(size: 15, weight: FontWeight.w600),
      labelMedium: secondary(size: 13, weight: FontWeight.w500),
      labelSmall: secondary(size: 11, weight: FontWeight.w500, letterSpacing: 0.07),
    );
  }

  // ============================================
  // COMPONENTES PREMIUM (Inputs e Botões M3 Adaptados)
  // ============================================

  /// Transição de página única (deslize iOS) em iOS e Android.
  static const PageTransitionsTheme _pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
    },
  );

  /// Switch estilo iOS: trilho na cor do tema quando ligado, cinza quando desligado.
  static SwitchThemeData _buildSwitchTheme(bool isDark, Color accent) {
    final offTrack = isDark ? const Color(0xFF3A3A3C) : const Color(0xFFE5E5EA);
    return SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? accent : offTrack,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    );
  }

  static InputDecorationTheme _buildInputDecoration(bool isDark, Color accent) {
    final fillColor = isDark ? PremiumTokens.surfaceDark : Colors.white;
    final borderColor = isDark
        ? PremiumTokens.hairlineDark
        : PremiumTokens.hairlineLight;

    return InputDecorationTheme(
      filled: true,
      fillColor: fillColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        borderSide: BorderSide(
          color: borderColor,
          width: PremiumTokens.hairlineThickness,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        borderSide: BorderSide(
          color: borderColor,
          width: PremiumTokens.hairlineThickness,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        borderSide: BorderSide(color: accent, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        borderSide: const BorderSide(
          color: PremiumTokens.alertError,
          width: 1.5,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        borderSide: const BorderSide(color: PremiumTokens.alertError, width: 2),
      ),
      labelStyle: TextStyle(
        color: isDark
            ? PremiumTokens.textSecondaryDark
            : PremiumTokens.textSecondaryLight,
        fontSize: 12.0,
      ),
      hintStyle: TextStyle(
        color: isDark
            ? PremiumTokens.textTertiaryDark
            : PremiumTokens.textTertiaryLight,
        fontSize: 15.0,
      ),
    );
  }

  static ElevatedButtonThemeData _buildElevatedButtonTheme(Color accent) {
    return ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        ),
        elevation:
            0, // Design flat/premium por default, sombras via BoxShadow nas views se precisar
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    );
  }

  // ============================================
  // TEMA GLOBAL CLARO
  // ============================================

  static ThemeData get lightTheme {
    return _buildLightTheme(_greenAccent);
  }

  static ThemeData _buildLightTheme(Color accent) {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: _systemFontFamily,

      // DESLIGAMENTO DAS FÍSICAS DO ANDROID (Sem círculos de água)
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,

      // Cores Massivas
      primaryColor: accent,
      scaffoldBackgroundColor: PremiumTokens.backgroundLight,

      // Esquema Oficial iOS (Monocromo com Destaque de TintColor)
      colorScheme: ColorScheme.light(
        primary: accent,
        secondary: accent,
        surface: PremiumTokens.surfaceLight,
        error: PremiumTokens.alertError,
        onPrimary: Colors.white,
        onSurface: PremiumTokens.textPrimaryLight,
        onSurfaceVariant: PremiumTokens.textSecondaryLight,
        outline: const Color(0xFF6C6C70), // subtítulos legíveis (≥4.5:1 no claro)
        outlineVariant: const Color(0xFFC6C6C8),
      ),

      appBarTheme: const AppBarTheme(
        backgroundColor: PremiumTokens.backgroundLight,
        elevation: 0,
        scrolledUnderElevation: 0, // Desliga efeito feio nativo ao scrolar
        centerTitle: true,
        iconTheme: IconThemeData(color: PremiumTokens.textPrimaryLight),
        titleTextStyle: TextStyle(
          color: PremiumTokens.textPrimaryLight,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
        ),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
      ),

      textTheme: _buildTextTheme(
        PremiumTokens.textPrimaryLight,
        PremiumTokens.textSecondaryLight,
      ),

      inputDecorationTheme: _buildInputDecoration(false, accent),
      switchTheme: _buildSwitchTheme(false, accent),
      pageTransitionsTheme: _pageTransitions,
      elevatedButtonTheme: _buildElevatedButtonTheme(accent),

      // Retirando fundos duros dos divisores (Finíssimos igual cabelo)
      dividerTheme: const DividerThemeData(
        color: PremiumTokens.hairlineLight,
        thickness: PremiumTokens.hairlineThickness,
        space: 1,
      ),
    );
  }

  // ============================================
  // TEMA GLOBAL ESCURO
  // ============================================

  static ThemeData get darkTheme {
    const accent = PremiumTokens.blackAccentPrimary;

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: _systemFontFamily,

      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,

      primaryColor: PremiumTokens.blackAccentPrimary,
      scaffoldBackgroundColor: PremiumTokens.backgroundDark,

      colorScheme: const ColorScheme.dark(
        primary: PremiumTokens.blackAccentPrimary,
        secondary: PremiumTokens.blackAccentVariant,
        surface: PremiumTokens.surfaceDark,
        error: PremiumTokens.alertError,
        onPrimary: Colors.white,
        onSurface: PremiumTokens.textPrimaryDark,
        onSurfaceVariant: PremiumTokens.textSecondaryDark,
        outline: Color(0xFF8E8E93),
        outlineVariant: Color(0xFF48484A),
        surfaceContainerHighest: Color(0xFF2C2C2E),
        surfaceContainerHigh: Color(0xFF242426),
      ),

      appBarTheme: const AppBarTheme(
        backgroundColor: PremiumTokens.backgroundDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: PremiumTokens.textPrimaryDark),
        titleTextStyle: TextStyle(
          color: PremiumTokens.textPrimaryDark,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
        ),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),

      textTheme: _buildTextTheme(
        PremiumTokens.textPrimaryDark,
        PremiumTokens.textSecondaryDark,
      ),

      inputDecorationTheme: _buildInputDecoration(true, accent),
      switchTheme: _buildSwitchTheme(true, accent),
      pageTransitionsTheme: _pageTransitions,
      elevatedButtonTheme: _buildElevatedButtonTheme(accent),

      dividerTheme: const DividerThemeData(
        color: PremiumTokens.hairlineDark,
        thickness: PremiumTokens.hairlineThickness,
        space: 1,
      ),

      // MaterialApp.darkTheme usa este getter direto (tema black).
      extensions: const <ThemeExtension<dynamic>>[
        SoloForteThemeExtension(themeId: 'black'),
      ],
    );
  }
}
