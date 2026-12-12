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

  /// [of] for code outside build (a tap handler opening a sheet): reads
  /// the mode without listening.
  static AppColors read(BuildContext context) => AppColors._(context.read<ThemeService>().isDarkMode);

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

  /// Borders of a highlighted card: unread notification, finished step,
  /// right answer (success) or the "New badges!" banner (warning).
  Color get successBorder => isDark ? const Color(0xFF2E5A44) : const Color(0xFFBEEBD1);
  Color get warningBorder => isDark ? const Color(0xFF5A4720) : const Color(0xFFF5D98B);

  // --- Glossy game style (DESIGN.md, "Gloss, glow and scrim") -------------

  /// Quick-action tiles: each action's coin colour, under a white icon
  /// (3:1 or better), the same in both modes so the coins stay rich on a
  /// dark tile. Quests uses the theme colour.
  Color get actionExplore => streakGem;
  Color get actionQuests => brandGreen;
  Color get actionRewards => const Color(0xFFD97706);
  Color get actionRanks => pointsGem;

  /// The thin highlight along a game card's top edge, as if lit from above.
  Color get cardHighlight => Colors.white.withValues(alpha: isDark ? 0.07 : 0.9);

  /// A game card's fill: the card colour, a touch lighter at the top.
  List<Color> get cardGloss => isDark
      ? [Color.lerp(cardBackground, Colors.white, 0.045)!, cardBackground]
      : [cardBackground, Color.lerp(cardBackground, cardBackgroundSubtle, 0.55)!];

  /// A soft glow in [color] under a card or tile; tighter while [pressed].
  BoxShadow glowOf(Color color, {bool pressed = false}) => BoxShadow(
        color: color.withValues(alpha: isDark ? 0.40 : 0.28),
        blurRadius: pressed ? 8 : 18,
        offset: Offset(0, pressed ? 2 : 6),
      );

  /// Over a photo or theme artwork, from clear to dark at the bottom, so
  /// white text on it reads at 4.5:1 or better. Same in both modes.
  static const photoScrim = [Color(0x00000000), Color(0xB8000000)];

  /// The wash behind pills at the top of a picture.
  static const photoTopWash = [Color(0x59000000), Color(0x00000000)];

  /// The code-drawn pattern on a theme card with no photo.
  static const patternInk = Color(0x1FFFFFFF);

  /// The bright middle of a shine sweep.
  static const shine = Color(0x59FFFFFF);

  /// Neutral information: an upcoming event, feedback that was reviewed.
  Color get infoBackground => isDark ? const Color(0xFF172A46) : const Color(0xFFE8F0FF);
  Color get infoText => isDark ? const Color(0xFF7DB3FF) : const Color(0xFF2952CC);
  Color get inputFill => isDark ? const Color(0xFF1B2C25) : Colors.white;
  Color get overlayBarrier => isDark ? Colors.black.withValues(alpha: 0.7) : Colors.black.withValues(alpha: 0.6);
  Color get shadow => isDark ? Colors.black.withValues(alpha: 0.4) : Colors.black.withValues(alpha: 0.08);

  // --- Game tokens -----------------------------------------------------------
  // The colours of the game's own vocabulary, so every screen shows XP,
  // points, time and student content the same way. Text values are at least
  // 4.5:1 on the card and on their own background, in both modes (readable
  // in sunlight).

  /// Brand-coloured text and links (greetings, "See All →"). Follows the App
  /// Theme reward, nudged lighter (dark mode) or darker (light mode) until
  /// it reads at 4.5:1 on both the card and the page, whatever colour the
  /// theme picked. Checked against whichever of the two is harder: the
  /// page in light mode, the card in dark mode.
  Color get accentText => readableOn(brandGreen, isDark ? cardBackground : scaffoldBackground);

  /// XP: amber.
  Color get xpText => isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
  Color get xpBackground => isDark ? const Color(0xFF3A2E14) : const Color(0xFFFEF3C7);

  /// Points: blue.
  Color get pointsText => isDark ? const Color(0xFF7DB3FF) : const Color(0xFF1D4ED8);
  Color get pointsBackground => isDark ? const Color(0xFF172A46) : const Color(0xFFDBEAFE);

  /// Gems: the solid fill of a raised stat coin with a white icon on it
  /// (Profile's stats). Each keeps 3:1 under white in both modes.
  Color get pointsGem => isDark ? const Color(0xFF3B82F6) : const Color(0xFF2563EB);
  /// Streak's orange is the same in both modes.
  Color get streakGem => const Color(0xFFEA580C);

  /// Student violet and success green as coins (the dashboard's Student
  /// Features and a met Daily Challenge), the same in both modes.
  Color get studentGem => const Color(0xFF6D28D9);
  Color get successGem => const Color(0xFF16A34A);

  /// Slate: other players' place coins on the leaderboard rows (4.8:1
  /// under white), calm so the player's own gold coin stands out.
  Color get rankGem => const Color(0xFF64748B);

  /// XP amber as a coin (quest history's "+50 XP"), the same in both modes.
  Color get xpGem => const Color(0xFFD97706);

  /// Achievement: treasure gold, for counts of things won (badges in the
  /// player popup). 6.5:1 light, 9.8:1 dark.
  Color get achievementText => isDark ? treasureGold : const Color(0xFF7A4F00);
  Color get achievementBackground => isDark ? const Color(0xFF352B12) : const Color(0xFFFFF4D1);

  /// Parchment: the warm panels of a game board (the quest details'
  /// sections, on the theme gradient). Text keeps the card's colours:
  /// textPrimary, textSecondary and the game tokens all read at 4.5:1 or
  /// more on the panel.
  Color get panelWarm => isDark ? const Color(0xFF1E2E28) : const Color(0xFFFFFBF0);
  Color get panelWarmBorder => isDark ? const Color(0xFF46452E) : const Color(0xFFEADBB0);

  /// The leaf sprigs drawn on a parchment card's corners (artwork, like
  /// the map's trees): a deep leaf and a light one. Muted in dark mode so
  /// they don't glow.
  Color get leafDeep => isDark ? const Color(0xFF3B7A47) : const Color(0xFF3E8E4C);
  Color get leafLight => isDark ? const Color(0xFF5C9A5E) : const Color(0xFF7CC277);

  /// A row inside a parchment panel (a rule, a checkpoint). Its text is
  /// textPrimary or a game token: textSecondary is only 4.4:1 here.
  Color get panelWarmInset => isDark ? const Color(0xFF273A33) : const Color(0xFFFBF5E6);

  /// Time and duration: violet.
  Color get timeText => isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9);
  Color get timeBackground => isDark ? const Color(0xFF2A2346) : const Color(0xFFEDE9FE);

  /// Student-only content as text or an icon on a card.
  Color get studentText => isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9);

  /// Student-only content as a filled pill, with white text (7:1).
  static const studentFill = Color(0xFF6D28D9);

  /// A player's avatar circle behind their initial: the theme colour for a
  /// UMS student, blue for a campus visitor. White initials read on both.
  static Color avatarFill({required bool isStudent}) => isStudent ? brandGreen : visitorBlue;
  static const visitorBlue = Color(0xFF245BE8);

  /// Leaderboard places 1-3. Same in both modes, like medals.
  static const rankGold = Color(0xFFF2A93B);
  static const rankSilver = Color(0xFF9CA3AF);
  static const rankBronze = Color(0xFFC2793D);

  /// The medal colour for a leaderboard place, or null outside the top 3.
  static Color? rankMedal(int? rank) => switch (rank) {
        1 => rankGold,
        2 => rankSilver,
        3 => rankBronze,
        _ => null,
      };

  /// The treasure gold of discoveries and rewards (the map's "nearby" glow,
  /// the discovery medallion). Artwork colours: same in both modes.
  /// Points Blue for the star icon on a quest card's dark theme panel, in
  /// both modes: a pale blue that keeps 3:1 or more on every theme's panel
  /// (mosque, the lightest, is 3.25:1).
  static const pointsOnDark = Color(0xFFBFD9FF);

  /// Success green on a white pill over a picture (a quest card's "Done"),
  /// in both modes.
  static const successInk = Color(0xFF15803D);

  static const treasureGold = Color(0xFFFFD45C);
  static const treasureGoldLight = Color(0xFFFFE08A);
  static const treasureGoldDeep = Color(0xFFE2A400);

  /// Text and icons drawn on treasure gold (the level medallion, the
  /// completed-quest tick): 8.6:1 on [treasureGold].
  static const treasureInk = Color(0xFF4A3000);

  /// Fills behind other players' initials on the leaderboards, picked by
  /// position. Every one keeps white initials at 4.5:1 or better.
  static const avatarPalette = [
    Color(0xFF6B7280),
    Color(0xFFC2410C),
    Color(0xFF92400E),
    Color(0xFF15803D),
    Color(0xFF2563EB),
    Color(0xFF7C3AED),
    Color(0xFFBE185D),
    Color(0xFF0E7490),
  ];

  /// Unread-count badges (the dashboard bell): white text on it is 4.8:1.
  /// The same in both modes so the count always reads.
  static const alertRed = Color(0xFFDC2626);

  /// [color], moved toward white (on a dark background) or black (on a light
  /// one) in small steps until it reaches [minContrast] against
  /// [background]. Returns [color] unchanged when it already does.
  static Color readableOn(Color color, Color background, {double minContrast = 4.5}) {
    final towardLight = background.computeLuminance() < 0.5;
    final target = towardLight ? Colors.white : Colors.black;
    var result = color;
    for (var step = 1; step <= 10 && contrastRatio(result, background) < minContrast; step++) {
      result = Color.lerp(color, target, step / 10)!;
    }
    return result;
  }

  /// WCAG contrast ratio between two opaque colours (1 to 21).
  static double contrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }
}
