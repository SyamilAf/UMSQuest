import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_haptics.dart';
import '../theme/game_motion.dart';
import 'game_sparkle.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

enum _GameButtonKind { primary, secondary, compact, gold, hero, onHeader, danger }

/// The game's one button (DESIGN.md, "Buttons"). Every in-game action uses
/// it, so pressing anything feels the same everywhere.
///
/// - [GameButton.new]: the main action. A brand-green face on a darker edge
///   that presses down, with a light haptic. Full width.
/// - [GameButton.secondary]: the other choice beside it. Outlined, same
///   height, so the two line up in a row.
/// - [GameButton.compact]: a small pill for cards and list rows ("Go",
///   "Equip"). Its tap area is at least 48 x 48 px even though it looks
///   smaller.
/// - [GameButton.gold]: the Reward Gold accent, for the one main "Play"
///   action on a screen. A treasure-gold pill with a deep gold edge, a gold
///   glow and a small sparkle; [shine] adds the slow shine sweep. At most
///   one on screen.
///
/// States: enabled; disabled ([onPressed] null: flat and grey, label still
/// readable); [loading] (spinner, taps ignored); [completed] (flat success
/// colours with a tick, for "Completed" / "Done" labels).
///
/// Colours follow the App Theme reward (AppColors.brandGreen). The label
/// switches to dark ink when a theme's colour is too light for white text.
/// With reduce motion on, the press still shows (the edge drops) but
/// without animating.
class GameButton extends StatefulWidget {
  const GameButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.completed = false,
  })  : _kind = _GameButtonKind.primary,
        trailingIcon = null,
        sparkle = false,
        iconAfter = false,
        subdued = false,
        shine = false,
        iconOnly = false;

  const GameButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  })  : _kind = _GameButtonKind.secondary,
        trailingIcon = null,
        sparkle = false,
        iconAfter = false,
        completed = false,
        subdued = false,
        shine = false,
        iconOnly = false;

  /// [subdued]: a quiet grey pill for a lesser action next to brand-coloured
  /// ones (for example "Unequip").
  const GameButton.compact({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.subdued = false,
  })  : _kind = _GameButtonKind.compact,
        trailingIcon = null,
        sparkle = false,
        iconAfter = false,
        completed = false,
        shine = false,
        iconOnly = false;

  /// [iconOnly] keeps just the icon (narrow phones); the label is still
  /// what screen readers hear.
  const GameButton.gold({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.play_arrow_rounded,
    this.shine = false,
    this.iconOnly = false,
    this.sparkle = true,
    this.iconAfter = false,
  })  : _kind = _GameButtonKind.gold,
        trailingIcon = null,
        loading = false,
        completed = false,
        subdued = false;

  /// The screen's one big call to action (DESIGN.md, "Hero button"): the
  /// gold button at full width and 3D, a deep gold edge under a glossy face
  /// with a warm glow, an icon on each side, a sparkle at each end and one
  /// shine when [shine]. Loading, completed and disabled look like the
  /// primary button's, without the glow.
  const GameButton.hero({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.explore_rounded,
    this.trailingIcon = Icons.chevron_right_rounded,
    this.loading = false,
    this.completed = false,
    this.shine = false,
    this.sparkle = true,
  })  : _kind = _GameButtonKind.hero,
        subdued = false,
        iconOnly = false,
        iconAfter = false;

  /// A pill for the header gradient ("Edit Profile"): the App Theme's
  /// colour, deepened until white reads at 4.5:1, raised on its edge under a
  /// light gloss and a white rim, so it stands off the darker header. The
  /// gold button's size; not gold, because gold means achievement.
  const GameButton.onHeader({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  })  : _kind = _GameButtonKind.onHeader,
        trailingIcon = null,
        sparkle = false,
        iconAfter = false,
        completed = false,
        shine = false,
        subdued = false,
        iconOnly = false;

  /// A full-width action that can't be taken back ("Sign Out of
  /// UMSQuest"): the error tint with an error-red label, rim and edge, the
  /// primary button's size and press. No haptic beyond the press.
  const GameButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  })  : _kind = _GameButtonKind.danger,
        trailingIcon = null,
        sparkle = false,
        iconAfter = false,
        completed = false,
        shine = false,
        subdued = false,
        iconOnly = false;

  final String label;
  final VoidCallback? onPressed;

  /// The hero button's icon after the label (a chevron).
  final IconData? trailingIcon;
  final IconData? icon;
  final bool loading;
  final bool completed;
  final bool subdued;
  final bool shine;
  final bool iconOnly;

  /// The gold button's small sparkle at its corner: on for the one hero
  /// call to action, off when every card in a list has a gold button.
  final bool sparkle;

  /// The icon after the label ("Go ›") instead of before it ("▶ Play").
  final bool iconAfter;
  final _GameButtonKind _kind;

  @override
  State<GameButton> createState() => _GameButtonState();
}

class _GameButtonState extends State<GameButton> {
  bool _down = false;

  bool get _enabled => widget.onPressed != null && !widget.loading && !widget.completed;

  void _handleTap() {
    if (!_enabled) return;
    if (widget._kind != _GameButtonKind.secondary) GameHaptics.press();
    widget.onPressed!();
  }

  void _handleHighlight(bool value) {
    if (_down != value) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = _resolveStyle(colors);
    final gold = widget._kind == _GameButtonKind.gold;
    final hero = widget._kind == _GameButtonKind.hero;
    final onHeader = widget._kind == _GameButtonKind.onHeader;
    // The gold button and the header pill share a size.
    final pill = gold || onHeader;
    final compact = widget._kind == _GameButtonKind.compact || pill;
    final glowing = hero && _enabled;
    final glossy = glowing || (onHeader && _enabled);

    // The edge: 4 px (compact 3 px, hero 5 px) at rest, 1 px while pressed.
    // The face moves down by the difference, so the button's own height
    // never changes and nothing around it jumps.
    final restDepth = style.hasEdge ? (compact ? 3.0 : (hero ? 5.0 : 4.0)) : 0.0;
    final depth = style.hasEdge && _down ? 1.0 : restDepth;
    final radius = BorderRadius.circular(compact || hero ? 999 : 16);
    final duration = GameMotion.of(context, GameMotion.press);

    Widget content = widget.loading
        ? SizedBox(
            height: compact ? 16 : 20,
            width: compact ? 16 : 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: style.label),
          )
        : gold && widget.iconOnly
            ? AppIcon(widget.icon, size: 20, color: style.label)
            : _Label(
                label: widget.label,
                icon: widget.completed ? Icons.check_circle : widget.icon,
                color: style.label,
                compact: compact,
                big: pill,
                hero: hero,
                trailing: hero && !widget.completed ? widget.trailingIcon : null,
                iconAfter: widget.iconAfter,
                weight: widget._kind == _GameButtonKind.primary || pill || hero ? FontWeight.w900 : FontWeight.w800,
              );

    final face = AnimatedContainer(
      duration: duration,
      curve: GameMotion.arrive,
      transform: Matrix4.translationValues(0, restDepth - depth, 0),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: style.gradient == null ? style.fill : null,
        gradient: style.gradient,
        border: glowing
            ? Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.5)
            : (style.border == null ? null : Border.all(color: style.border!, width: 1.5)),
        boxShadow: [
          if (style.hasEdge) BoxShadow(color: style.edge, offset: Offset(0, depth), blurRadius: 0),
          // The hero's warm glow, tightening while pressed.
          if (glowing) BoxShadow(color: AppColors.treasureGold.withValues(alpha: 0.5), offset: Offset(0, depth + 6), blurRadius: _down ? 12 : 24),
          if (style.hasEdge && !compact)
            BoxShadow(color: style.edge.withValues(alpha: 0.22), offset: Offset(0, depth + 6), blurRadius: 14),
          if (pill) BoxShadow(color: style.edge.withValues(alpha: 0.35), offset: Offset(0, depth + 5), blurRadius: 14),
        ],
      ),
      // The gloss of the hero and the header pill: light on the top of the
      // face.
      foregroundDecoration: glossy
          ? BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white.withValues(alpha: onHeader ? 0.24 : 0.42), Colors.white.withValues(alpha: 0)],
                stops: const [0, 0.5],
              ),
            )
          : null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: _enabled ? _handleTap : null,
          onHighlightChanged: _enabled ? _handleHighlight : null,
          child: Padding(
            padding: hero
                ? const EdgeInsets.symmetric(horizontal: 20, vertical: 15)
                : pill
                ? EdgeInsets.symmetric(horizontal: widget.iconOnly ? 12 : 18, vertical: 10)
                : compact
                    ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
                    : const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Center(widthFactor: compact ? 1 : null, child: content),
          ),
        ),
      ),
    );

    Widget shownFace = face;
    if (gold) {
      if (widget.shine && _enabled) shownFace = GameShine(borderRadius: radius, child: shownFace);
      shownFace = Stack(
        clipBehavior: Clip.none,
        children: [
          shownFace,
          if (widget.sparkle) const Positioned(top: -5, right: -3, child: GameSparkle(size: 11)),
        ],
      );
    }
    if (hero && _enabled) {
      if (widget.shine) shownFace = GameShine(borderRadius: radius, child: shownFace);
      if (widget.sparkle) {
        shownFace = Stack(
          clipBehavior: Clip.none,
          children: [
            shownFace,
            const Positioned(top: -6, right: 18, child: GameSparkle(size: 13)),
            Positioned(bottom: -2, left: 14, child: GameSparkle(size: 9, color: Colors.white.withValues(alpha: 0.9))),
          ],
        );
      }
    }

    final semanticLabel = widget.loading ? tr('${widget.label}, loading', '${widget.label}, sedang dimuatkan') : widget.label;
    // Every kind keeps room for the edge below it, so a secondary button
    // next to a primary one is exactly as tall.
    final body = Semantics(
      button: true,
      enabled: _enabled,
      label: semanticLabel,
      excludeSemantics: true,
      child: Padding(padding: EdgeInsets.only(bottom: compact ? 3 : (hero ? 5 : 4)), child: shownFace),
    );

    if (compact) {
      // Looks small, but the tap area is at least 48 x 48 px: taps in the
      // margin around the pill still press it.
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _enabled ? _handleTap : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(widthFactor: 1, heightFactor: 1, child: body),
        ),
      );
    }
    return SizedBox(width: double.infinity, child: body);
  }

  _GameButtonStyle _resolveStyle(AppColors colors) {
    final brand = AppColors.brandGreen;
    final onBrand = AppColors.contrastRatio(Colors.white, brand) >= 4.5 ? Colors.white : const Color(0xFF10231D);

    if (widget.completed) {
      return _GameButtonStyle(fill: colors.successBackground, label: colors.successText);
    }
    final disabled = widget.onPressed == null && !widget.loading;
    if (disabled) {
      return _GameButtonStyle(fill: colors.progressTrack, label: colors.textSecondary);
    }
    switch (widget._kind) {
      case _GameButtonKind.gold:
        return const _GameButtonStyle(
          fill: AppColors.treasureGold,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.treasureGoldLight, AppColors.treasureGold],
          ),
          label: AppColors.treasureInk,
          edge: AppColors.treasureGoldDeep,
          hasEdge: true,
        );
      case _GameButtonKind.hero:
        return _GameButtonStyle(
          fill: AppColors.treasureGold,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.treasureGoldLight, AppColors.treasureGold, Color.lerp(AppColors.treasureGold, AppColors.treasureGoldDeep, 0.45)!],
          ),
          label: AppColors.treasureInk,
          edge: Color.lerp(AppColors.treasureGoldDeep, AppColors.treasureInk, 0.25)!,
          hasEdge: true,
        );
      case _GameButtonKind.onHeader:
        final face = AppColors.readableOn(brand, Colors.white);
        return _GameButtonStyle(
          fill: face,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(face, Colors.white, 0.14)!, face],
          ),
          label: Colors.white,
          edge: Color.lerp(face, Colors.black, 0.45)!,
          border: Colors.white.withValues(alpha: 0.6),
          hasEdge: true,
        );
      case _GameButtonKind.danger:
        return _GameButtonStyle(
          fill: colors.errorBackground,
          label: colors.errorText,
          border: colors.errorText.withValues(alpha: 0.45),
          edge: colors.errorText.withValues(alpha: 0.4),
          hasEdge: true,
        );
      case _GameButtonKind.secondary:
        return _GameButtonStyle(fill: colors.cardBackground, label: colors.accentText, border: colors.accentText);
      case _GameButtonKind.compact when widget.subdued:
        return _GameButtonStyle(fill: colors.progressTrack, label: colors.textPrimary);
      case _GameButtonKind.primary:
      case _GameButtonKind.compact:
        final hsl = HSLColor.fromColor(brand);
        Color shade(double delta) => hsl.withLightness((hsl.lightness + delta).clamp(0.0, 1.0)).toColor();
        return _GameButtonStyle(
          fill: brand,
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [shade(0.08), brand]),
          label: onBrand,
          edge: shade(-0.12),
          hasEdge: true,
        );
    }
  }
}

class _GameButtonStyle {
  const _GameButtonStyle({
    required this.fill,
    required this.label,
    this.gradient,
    this.border,
    this.edge = Colors.transparent,
    this.hasEdge = false,
  });

  final Color fill;
  final Color label;
  final Gradient? gradient;
  final Color? border;
  final Color edge;
  final bool hasEdge;
}

class _Label extends StatelessWidget {
  const _Label({
    required this.label,
    required this.icon,
    required this.color,
    required this.compact,
    required this.weight,
    this.big = false,
    this.iconAfter = false,
    this.hero = false,
    this.trailing,
  });

  final bool iconAfter;

  /// The hero button's larger label, with [trailing] after it.
  final bool hero;
  final IconData? trailing;

  final String label;
  final IconData? icon;
  final Color color;
  final bool compact;
  final FontWeight weight;

  /// The gold button's slightly larger pill label.
  final bool big;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      textAlign: TextAlign.center,
      // Full-width buttons wrap to two lines at large text sizes; a compact
      // pill stays on one line and shrinks a little instead.
      maxLines: compact ? 1 : 2,
      style: TextStyle(
        color: color,
        fontWeight: weight,
        fontSize: hero ? 17 : (big ? 14.5 : (compact ? 12.5 : 15)),
        letterSpacing: hero ? 0.2 : (compact ? 0 : 0.3),
        height: 1.2,
      ),
    );
    final shown = compact ? FittedBox(fit: BoxFit.scaleDown, child: text) : text;
    if (hero) {
      // Icon, label, chevron: the label centred, the chevron at the end.
      return Row(
        children: [
          if (icon != null) AppIcon(icon, size: 24, color: color) else const SizedBox(width: 24),
          const SizedBox(width: 10),
          Expanded(child: text),
          const SizedBox(width: 10),
          if (trailing != null) AppIcon(trailing, size: 24, color: color) else const SizedBox(width: 24),
        ],
      );
    }
    if (icon == null) return shown;
    final glyph = AppIcon(icon, size: big ? 18 : (compact ? 15 : 19), color: color);
    final gap = SizedBox(width: compact ? 5 : 8);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: iconAfter ? [Flexible(child: shown), gap, glyph] : [glyph, gap, Flexible(child: shown)],
    );
  }
}
