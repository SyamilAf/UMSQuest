import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_haptics.dart';
import '../theme/game_motion.dart';

enum _GameButtonKind { primary, secondary, compact }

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
        subdued = false;

  const GameButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  })  : _kind = _GameButtonKind.secondary,
        completed = false,
        subdued = false;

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
        completed = false;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool completed;
  final bool subdued;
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
    final compact = widget._kind == _GameButtonKind.compact;

    // The edge: 4 px (compact 3 px) at rest, 1 px while pressed. The face
    // moves down by the difference, so the button's own height never
    // changes and nothing around it jumps.
    final restDepth = style.hasEdge ? (compact ? 3.0 : 4.0) : 0.0;
    final depth = style.hasEdge && _down ? 1.0 : restDepth;
    final radius = BorderRadius.circular(compact ? 999 : 16);
    final duration = GameMotion.of(context, GameMotion.press);

    Widget content = widget.loading
        ? SizedBox(
            height: compact ? 16 : 20,
            width: compact ? 16 : 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: style.label),
          )
        : _Label(
            label: widget.label,
            icon: widget.completed ? Icons.check_circle : widget.icon,
            color: style.label,
            compact: compact,
            weight: widget._kind == _GameButtonKind.primary ? FontWeight.w900 : FontWeight.w800,
          );

    final face = AnimatedContainer(
      duration: duration,
      curve: GameMotion.arrive,
      transform: Matrix4.translationValues(0, restDepth - depth, 0),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: style.gradient == null ? style.fill : null,
        gradient: style.gradient,
        border: style.border == null ? null : Border.all(color: style.border!, width: 1.5),
        boxShadow: [
          if (style.hasEdge) BoxShadow(color: style.edge, offset: Offset(0, depth), blurRadius: 0),
          if (style.hasEdge && !compact)
            BoxShadow(color: style.edge.withValues(alpha: 0.22), offset: Offset(0, depth + 6), blurRadius: 14),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: _enabled ? _handleTap : null,
          onHighlightChanged: _enabled ? _handleHighlight : null,
          child: Padding(
            padding: compact ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8) : const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Center(widthFactor: compact ? 1 : null, child: content),
          ),
        ),
      ),
    );

    final semanticLabel = widget.loading ? '${widget.label}, loading' : widget.label;
    // Every kind keeps room for the edge below it, so a secondary button
    // next to a primary one is exactly as tall.
    final body = Semantics(
      button: true,
      enabled: _enabled,
      label: semanticLabel,
      excludeSemantics: true,
      child: Padding(padding: EdgeInsets.only(bottom: compact ? 3 : 4), child: face),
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
  const _Label({required this.label, required this.icon, required this.color, required this.compact, required this.weight});

  final String label;
  final IconData? icon;
  final Color color;
  final bool compact;
  final FontWeight weight;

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
        fontSize: compact ? 12.5 : 15,
        letterSpacing: compact ? 0 : 0.3,
        height: 1.2,
      ),
    );
    final shown = compact ? FittedBox(fit: BoxFit.scaleDown, child: text) : text;
    if (icon == null) return shown;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: compact ? 15 : 19, color: color),
        SizedBox(width: compact ? 5 : 8),
        Flexible(child: shown),
      ],
    );
  }
}
