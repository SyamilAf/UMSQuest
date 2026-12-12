import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import 'app_icon.dart';
import 'game_pressable.dart';

/// A language choice (DESIGN.md, Settings): the chosen one is lit in the
/// App Theme's colour (deepened so white reads at 4.5:1) and raised on its
/// edge, like the quest details' mode pill; the other is a quiet outline.
///
/// Settings' Language Preference uses the full size. [compact] is a small
/// EN / BM switch, with the full language name as [semanticLabel]. The
/// Tours builder uses it for its choices too: with an [icon] (Walk, Bike),
/// and [exclusive] false where several can be picked (interests).
class LanguagePill extends StatelessWidget {
  const LanguagePill({
    super.key,
    required this.colors,
    required this.label,
    required this.selected,
    required this.onTap,
    this.compact = false,
    this.semanticLabel,
    this.icon,
    this.exclusive = true,
  });

  final AppColors colors;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  /// What a screen reader says (defaults to [label]).
  final String? semanticLabel;

  /// Shown before the label.
  final IconData? icon;

  /// One of a group (a screen reader hears it as such); false for a choice
  /// that can be picked alongside others.
  final bool exclusive;

  @override
  Widget build(BuildContext context) {
    final fill = AppColors.readableOn(AppColors.brandGreen, Colors.white);
    final edge = compact ? 2.0 : 3.0;
    final ink = selected ? Colors.white : colors.textSecondary;
    final text = Text(
      label,
      maxLines: 1,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: ink,
        fontWeight: FontWeight.w900,
        fontSize: compact ? 12.5 : 13,
      ),
    );
    return Semantics(
      inMutuallyExclusiveGroup: exclusive,
      checked: selected,
      child: GamePressable(
        onTap: onTap,
        semanticLabel: semanticLabel ?? label,
        builder: (context, pressed) => AnimatedContainer(
          duration: GameMotion.of(context, GameMotion.press),
          margin: EdgeInsets.only(
            top: selected && pressed ? edge - 1 : 0,
            bottom: selected && !pressed ? edge : (selected ? 1 : edge),
          ),
          padding: compact
              ? const EdgeInsets.symmetric(vertical: 7, horizontal: 14)
              : const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
          constraints: compact ? const BoxConstraints(minWidth: 48, minHeight: 36) : null,
          decoration: BoxDecoration(
            color: selected ? fill : colors.cardBackground,
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color.lerp(fill, Colors.white, 0.16)!, fill],
                  )
                : null,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? Colors.white.withValues(alpha: 0.3) : colors.cardBorder, width: 1.5),
            boxShadow: selected ? [BoxShadow(color: Color.lerp(fill, Colors.black, 0.4)!, offset: Offset(0, pressed ? 1 : edge))] : null,
          ),
          // One line; "Bahasa Melayu" shrinks a little on 320 px phones with large text.
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: icon == null
                  ? text
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(icon, size: 18, color: selected ? Colors.white : AppColors.of(context).accentText),
                        const SizedBox(width: 6),
                        text,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
