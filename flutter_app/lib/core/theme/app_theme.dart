import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Exact design tokens extracted from `src/index.css` and `src/App.tsx`.
class AppColors {
  const AppColors._();

  static const Color ink = Color(0xFF08090C);
  static const Color headerBg = Color(0xFF0D1018);
  static const Color surface = Color(0xFF111319);
  static const Color raised = Color(0xFF1B1F2A);
  static const Color line = Color(0xFF2B3040);
  static const Color muted = Color(0xFF9AA3B2);

  static const Color hot = Color(0xFFFF526D);
  static const Color hotHover = Color(0xFFFF7086);
  static const Color hotSoft = Color(0xFFFF95A5);
  static const Color hotGlow = Color(0xFFFF304F);
  static const Color orange = Color(0xFFFF8A24);
  static const Color orangeSoft = Color(0xFFFF9B48);
  static const Color orangeWarn = Color(0xFFFFAE70);
  static const Color mint = Color(0xFF25D695);
  static const Color mintSoft = Color(0xFF76E9C1);
  static const Color ghost = Color(0xFFC4A8FF);
  static const Color ghostDeep = Color(0xFFA377FF);
  static const Color ghostText = Color(0xFFDFCAFF);
  static const Color ghostBorder = Color(0xFF61487E);
  static const Color ghostBadgeBg = Color(0xFF221830);
  static const Color ghostBadgeBorder = Color(0xFF70538E);
  static const Color ghostCardBg = Color(0xFF20152E);
  static const Color ghostCardBorder = Color(0xFF76569D);

  static const Color heroBorder = Color(0xFF59312E);
  static const Color heroBg = Color(0xFF100C10);
  static const Color heroPillBg = Color(0xFF3A1826);
  static const Color heroPillBorder = Color(0xFF823A48);
  static const Color heroPillText = Color(0xFFFFB0BA);
  static const Color heroSubtext = Color(0xFFF1DCE0);
  static const Color heroFig = Color(0xFFFFD0AD);

  static const Color ctaPrimaryStart = Color(0xFFFF5573);
  static const Color ctaPrimaryEnd = Color(0xFFFF994F);
  static const Color ctaPrimaryBorder = Color(0xFFFF9879);
  static const Color ctaPrimaryDesc = Color(0xFF37141C);

  static const Color ctaSecondaryStart = Color(0xFF21191A);
  static const Color ctaSecondaryEnd = Color(0xFF141317);
  static const Color ctaSecondaryBorder = Color(0xFF584038);
  static const Color ctaSecondaryIconBg = Color(0xFF39231C);
  static const Color ctaSecondaryIconBorder = Color(0xFF77503C);
  static const Color ctaSecondaryIconText = Color(0xFFFFB481);

  static const Color selectedModeBg = Color(0xFF251723);
  static const Color connPillBg = Color(0xFF121E1D);
  static const Color connPillBorder = Color(0xFF284238);
  static const Color profileBtnBg = Color(0xFF301C29);
  static const Color profileBtnBorder = Color(0xFF703447);
  static const Color noticeBg = Color(0xFF172824);
  static const Color noticeBorder = Color(0xFF49675C);

  static const Color winBorder = Color(0xFF286753);
  static const Color winGlowTop = Color(0xFF174F40);
  static const Color winGlowBottom = Color(0xFF121921);
  static const Color loseBorder = Color(0xFF67303E);
  static const Color loseGlowTop = Color(0xFF581729);
  static const Color loseGlowBottom = Color(0xFF17121D);
}

class AppTypography {
  const AppTypography._();

  static TextStyle display({
    double size = 40,
    Color color = Colors.white,
    FontWeight weight = FontWeight.w800,
    double height = 0.96,
    double letterSpacing = 0.0,
  }) {
    return GoogleFonts.barlowCondensed(
      fontSize: size,
      fontWeight: weight,
      fontStyle: FontStyle.italic,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle body({
    double size = 14,
    Color color = Colors.white,
    FontWeight weight = FontWeight.w400,
    double height = 1.4,
    double letterSpacing = 0.0,
  }) {
    return GoogleFonts.spaceGrotesk(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle label({
    Color color = AppColors.muted,
    double size = 13,
  }) {
    return GoogleFonts.spaceGrotesk(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: color,
      letterSpacing: size * 0.15,
    );
  }

  static TextStyle mono({
    double size = 14,
    Color color = Colors.white,
    FontWeight weight = FontWeight.w700,
    double letterSpacing = 0.0,
    double height = 1.1,
  }) {
    return TextStyle(
      fontFamily: 'monospace',
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}

class AppTheme {
  const AppTheme._();

  static ThemeData buildDarkTheme() {
    final baseText = GoogleFonts.spaceGroteskTextTheme(
      ThemeData.dark().textTheme,
    ).apply(
      bodyColor: Colors.white,
      displayColor: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.ink,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.hot,
        onPrimary: AppColors.ink,
        secondary: AppColors.orange,
        onSecondary: AppColors.ink,
        surface: AppColors.surface,
        onSurface: Colors.white,
        error: AppColors.hotSoft,
        onError: AppColors.ink,
      ),
      textTheme: baseText,
      dividerColor: AppColors.line,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.ink,
        hintStyle: AppTypography.body(size: 16, color: AppColors.muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.hot, width: 1.5),
        ),
      ),
    );
  }
}
