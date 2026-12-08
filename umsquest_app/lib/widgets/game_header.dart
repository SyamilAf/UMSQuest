import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_layout.dart';
import 'campus_artwork.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

/// The header at the top of every game screen (DESIGN.md, "App header"):
/// the theme's forest-to-deep-sea gradient with soft contour lines (seeded
/// by the title, so each screen's differ) and a gloss across the top, a
/// 24 px heavy white title, and optional pieces in fixed places so every
/// screen reads the same way.
///
/// - [onBack]: a round back button before the title (sub-screens).
/// - [leading]: a picture between the back button and the title (an
///   event's icon).
/// - [trailing]: one round action after the title, usually a
///   [GameHeaderButton] (Profile's settings).
/// - [subtitle]: one quiet line under the title.
/// - [bottom]: what sits under the title inside the header, usually
///   [GameTabs], or a caption, or Profile's player card.
/// - [background]: a picture behind it all, in place of the contour
///   lines and gloss (the player's profile banner, `ProfileBanner`, which
///   brings its own scrim). The gradient stays under it.
class GameHeader extends StatelessWidget {
  const GameHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.leading,
    this.trailing,
    this.bottom,
    this.background,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? leading;
  final Widget? trailing;
  final Widget? bottom;
  final Widget? background;

  static const titleStyle = TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900, height: 1.15);

  @override
  Widget build(BuildContext context) {
    final side = AppLayout.pagePadding(context, regular: 20);
    final subtitle = this.subtitle;
    final bottom = this.bottom;
    final hasButton = onBack != null || trailing != null;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd],
        ),
      ),
      child: Stack(
        children: [
          if (background != null)
            Positioned.fill(child: background!)
          else ...[
          Positioned.fill(child: CampusContours(seed: CampusArtwork.seedOf(title), color: Colors.white.withValues(alpha: 0.08))),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 80,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white.withValues(alpha: 0.10), Colors.white.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          ],
          SafeArea(
        bottom: false,
        child: Padding(
          // Round buttons bring their own 48 px tap area, so the edge they
          // sit on is tighter and they line up with the page's content.
          padding: EdgeInsets.fromLTRB(onBack != null ? side - 10 : side, hasButton ? 6 : 16, trailing != null ? side - 10 : side, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (onBack != null) ...[
                    GameHeaderButton(icon: Icons.arrow_back, tooltip: tr('Back', 'Kembali'), onPressed: onBack!),
                    const SizedBox(width: 4),
                  ],
                  if (leading != null) ...[leading!, const SizedBox(width: 12)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: titleStyle),
                        ),
                        if (subtitle != null && subtitle.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              subtitle,
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 13, fontWeight: FontWeight.w600, height: 1.35),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                ],
              ),
              if (bottom != null)
                Padding(
                  padding: EdgeInsets.only(top: 14, left: onBack != null ? 10 : 0, right: trailing != null ? 10 : 0),
                  child: bottom,
                ),
            ],
          ),
        ),
      ),
        ],
      ),
    );
  }
}

/// A round, translucent icon button for a [GameHeader] (back, settings).
/// 36 px to look at, 48 x 48 px to tap.
class GameHeaderButton extends StatelessWidget {
  const GameHeaderButton({super.key, required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      padding: EdgeInsets.zero,
      icon: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: AppIcon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}

/// A short text action for a [GameHeader] ("Mark all read", "My
/// Feedback"): a translucent pill, 48 px tall to tap.
class GameHeaderTextButton extends StatelessWidget {
  const GameHeaderTextButton({super.key, required this.label, required this.onPressed, this.icon});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.16),
        minimumSize: const Size(48, 40),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[AppIcon(icon, size: 18), const SizedBox(width: 6)],
          Text(label, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
        ],
      ),
    );
  }
}
