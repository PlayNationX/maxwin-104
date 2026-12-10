import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppTheme {
  // OLED Dark Mode Palette (Pitch-Black + Deep Charcoal-Violet)
  static const Color pitchBlack = Color(0xFF070709);
  static const Color charcoalSurface = Color(0xFF131218);
  static const Color faintBorder = Color(0xFF262232);

  // High-Visibility Bright Color Theme
  // Primary: Bright Violet
  static const Color brightViolet = Color(0xFFB845FF); // Vibrant Electric Violet
  static const Color brightVioletLight = Color(0xFFC084FC);

  // Secondary Accents: Bright Green, Bright Blue, Bright Orange, Bright Red
  static const Color brightGreen = Color(0xFF22C55E); // Bright Emerald Green
  static const Color brightBlue = Color(0xFF38BDF8); // Bright Electric Blue (high visibility)
  static const Color brightOrange = Color(0xFFFF9100); // Bright Electric Orange
  static const Color brightRed = Color(0xFFFF3366); // Bright Neon Red
  static const Color brightCyan = Color(0xFF00E5FF); // Bright Electric Cyan (Bathroom)
  static const Color neonCyan = Color(0xFF06B6D4);

  // Requirement 7: Accent Palette Switcher (Emerald, Red, Purple, Blue, Amber)
  static final ValueNotifier<Color> accentNotifier = ValueNotifier<Color>(brightViolet);

  static const Map<String, Color> accentPalettes = {
    'purple': brightViolet,
    'emerald': brightGreen,
    'red': brightRed,
    'blue': brightBlue,
    'amber': brightOrange,
  };

  static Color get primaryAccent => accentNotifier.value;

  static void setAccentPalette(String name) {
    if (accentPalettes.containsKey(name)) {
      accentNotifier.value = accentPalettes[name]!;
    }
  }

  // Requirement 4 & 10: Haptic Feedback Trigger with Configurable Intensity
  static void triggerHaptic([String intensity = 'medium']) {
    switch (intensity.toLowerCase()) {
      case 'light':
        HapticFeedback.lightImpact();
        break;
      case 'heavy':
        HapticFeedback.heavyImpact();
        break;
      case 'off':
        break;
      case 'medium':
      default:
        HapticFeedback.mediumImpact();
        break;
    }
  }

  // Backward-compatible color aliases
  static const Color electricPurple = brightViolet;
  static const Color brightPurple = brightViolet;
  static const Color emeraldGreen = brightGreen;
  static const Color royalBlue = brightBlue;
  static const Color warmAmber = brightOrange;
  static const Color neonRose = brightRed;
  static const Color vividPurple = brightViolet;

  // Typography
  static const Color crispWhite = Color(0xFFFFFFFF);
  static const Color mutedSlate = Color(0xFF9E9DA8);

  // Light Theme Palette
  static const Color lightBg = Color(0xFFF8FAFC);
  static const Color lightSurface = Colors.white;
  static const Color lightTextDark = Color(0xFF0F172A);
  static const Color lightTextMuted = Color(0xFF64748B);
  static const Color lightBorder = Color(0xFFE2E8F0);

  // Compatibility aliases
  static const Color primary = brightViolet;
  static const Color background = pitchBlack;
  static const Color surface = charcoalSurface;
  static const Color textDark = crispWhite;
  static const Color textMuted = mutedSlate;
  static const Color borderSubtle = faintBorder;

  // Context-aware dynamic color getters
  static bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

  static Color bg(BuildContext context) => isDark(context) ? pitchBlack : lightBg;
  static Color surfaceColor(BuildContext context) => isDark(context) ? charcoalSurface : lightSurface;
  static Color borderColor(BuildContext context) => isDark(context) ? faintBorder : lightBorder;
  static Color textColor(BuildContext context) => isDark(context) ? crispWhite : lightTextDark;
  static Color subtextColor(BuildContext context) => isDark(context) ? mutedSlate : lightTextMuted;

  // Semantic 12% Opacity Neon Badge Container
  static Widget neonBadge({
    required IconData icon,
    required Color color,
    double size = 40,
    double iconSize = 20,
    double borderRadius = 14,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: color.withOpacity(0.45), width: 1.2),
      ),
      child: Center(
        child: Icon(icon, color: color, size: iconSize),
      ),
    );
  }

  // Universal Confirmation Dialog for Deleting Anything
  static Future<bool> confirmDelete(
    BuildContext context, {
    required String title,
    required String message,
    String deleteButtonText = 'Delete',
  }) async {
    final isDark = AppTheme.isDark(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? charcoalSurface : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: isDark ? faintBorder : lightBorder),
        ),
        title: Row(
          children: [
            neonBadge(icon: Icons.delete_outline_rounded, color: brightRed, size: 36, iconSize: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? crispWhite : lightTextDark,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            height: 1.4,
            color: isDark ? mutedSlate : lightTextMuted,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w600,
                color: isDark ? mutedSlate : lightTextMuted,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: brightRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              deleteButtonText,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: lightBg,
      colorScheme: const ColorScheme.light(
        primary: brightViolet,
        secondary: brightGreen,
        surface: lightSurface,
      ),
      fontFamily: 'Inter',
      appBarTheme: const AppBarTheme(
        backgroundColor: lightBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: lightTextDark,
        ),
        iconTheme: IconThemeData(color: lightTextDark),
      ),
      cardTheme: CardTheme(
        color: lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: lightBorder, width: 1),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: brightViolet,
        unselectedItemColor: Color(0xFF94A3B8),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: brightViolet,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: pitchBlack,
      colorScheme: const ColorScheme.dark(
        primary: brightViolet,
        secondary: brightGreen,
        surface: charcoalSurface,
      ),
      fontFamily: 'Inter',
      appBarTheme: const AppBarTheme(
        backgroundColor: pitchBlack,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: crispWhite,
        ),
        iconTheme: IconThemeData(color: crispWhite),
      ),
      cardTheme: CardTheme(
        color: charcoalSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: faintBorder, width: 1),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: charcoalSurface,
        selectedItemColor: brightViolet,
        unselectedItemColor: mutedSlate,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: brightViolet,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}
