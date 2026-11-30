import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/theme_service.dart';

/// The colours an App Theme reward changes. Everything else (backgrounds,
/// text, status colours, quest and badge colours) stays the same.
class ThemePalette {
  final Color primary;
  final Color headerStart;
  final Color headerEnd;

  const ThemePalette({required this.primary, required this.headerStart, required this.headerEnd});

  static const standard = ThemePalette(
    primary: Color(0xFF127C58),
    headerStart: Color(0xFF1F6B52),
    headerEnd: Color(0xFF12384A),
  );
}

/// The app's semantic color palette -- ONE set of names (background,
/// cardBackground, textPrimary, etc.) that resolves to either the light
/// or dark value depending on the current theme. Screens call
/// `AppColors.of(context)` once at the top of build() and use the
/// getters instead of hardcoded Color(0xFF...) values.
///
/// Deliberately does NOT touch "content" colors -- badge icon
/// backgrounds, quest theme gradients, avatar photos, brand accent green
/// -- those stay exactly the same in both modes, per instruction: dark
/// mode changes the surrounding UI chrome, not images or the app's
/// existing color identity.
///
/// Dark values are a dark, slightly green-tinted charcoal (not neutral
/// gray, not near-black) -- keeps it feeling like part of the same
/// gamified app rather than a generic "inverted" theme, per instruction
/// to not go too dark.
class AppColors {
  final bool isDark;
  const AppColors._(this.isDark);

  static AppColors of(BuildContext context) {
    final isDark = context.watch<ThemeService>().isDarkMode;
    return AppColors._(isDark);
  }

  /// The brand colours come from the active App Theme reward (see
  /// ThemeService), or the standard UMSQuest green. Same in both light and
  /// dark mode: the header gradient is dark enough to read on either.
  static ThemePalette _palette = ThemePalette.standard;
  static ThemePalette get palette => _palette;

  /// Only ThemeService calls this, then rebuilds the app.
  static void setPalette(ThemePalette palette) => _palette = palette;

  static Color get headerGradientStart => _palette.headerStart;
  static Color get headerGradientEnd => _palette.headerEnd;

  /// Buttons, highlights and the selected tab.
  static Color get brandGreen => _palette.primary;

  static const brandGreenBright = Color(0xFF22C55E);
  static const brandGold = Color(0xFFCA8A04);

  Color get scaffoldBackground => isDark ? const Color(0xFF10201A) : const Color(0xFFF1FAF5);
  Color get cardBackground => isDark ? const Color(0xFF1B2C25) : Colors.white;
  Color get cardBackgroundSubtle => isDark ? const Color(0xFF223730) : const Color(0xFFECFBF3);
  Color get cardBorder => isDark ? const Color(0xFF2E453C) : const Color(0xFFE5EFE9);

  Color get textPrimary => isDark ? const Color(0xFFEFF7F2) : const Color(0xFF10231D);
  Color get textSecondary => isDark ? const Color(0xFF9AB3A8) : const Color(0xFF6B7280);
  Color get textMuted => isDark ? const Color(0xFF6E877C) : const Color(0xFF94A49E);

  Color get divider => isDark ? const Color(0xFF2E453C) : const Color(0xFFE5EFE9);
  Color get iconMuted => isDark ? const Color(0xFF6E877C) : const Color(0xFFB0BEC5);

  Color get progressTrack => isDark ? const Color(0xFF2E453C) : const Color(0xFFE5EFE9);

  Color get errorBackground => isDark ? const Color(0xFF3A2222) : const Color(0xFFFEF2F2);
  Color get errorText => isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);

  // --- Reserved for upcoming features -- add here, not ad-hoc per screen ---
  // Adding a new token later: pick a name describing its PURPOSE (not a
  // specific screen), add one getter below following the same
  // `isDark ? darkValue : lightValue` pattern, then use
  // `AppColors.of(context).yourNewToken` wherever needed. Every screen
  // already reading AppColors picks up the change automatically the next
  // time it rebuilds -- no per-screen edits required for tokens that
  // already exist by the time a screen adopts this system.
  Color get successBackground => isDark ? const Color(0xFF1C3524) : const Color(0xFFECFBF3);
  Color get successText => isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
  Color get warningBackground => isDark ? const Color(0xFF3A2E14) : const Color(0xFFFFF3D6);
  Color get warningText => isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
  Color get inputFill => isDark ? const Color(0xFF1B2C25) : Colors.white;
  Color get overlayBarrier => isDark ? Colors.black.withValues(alpha: 0.7) : Colors.black.withValues(alpha: 0.6);
  Color get shadow => isDark ? Colors.black.withValues(alpha: 0.4) : Colors.black.withValues(alpha: 0.08);
}
