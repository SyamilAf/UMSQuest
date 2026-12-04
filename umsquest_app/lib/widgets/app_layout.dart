import 'package:flutter/material.dart';

/// How wide the screen is, in logical pixels (portrait phones):
/// - compact: narrower than 360 (iPhone SE 1st gen, 320 px)
/// - regular: 360 to 430 (most phones)
/// - wide: wider than 430 (only on tablets and desktop browsers; the web
///   build shows those in a phone-width frame, see WebPhoneFrame)
enum ScreenSize { compact, regular, wide }

/// The app's shared layout rules, so screens don't each repeat their own
/// MediaQuery maths. Sizes stay the design's own: nothing here scales
/// fonts or spacing by screen width. Only the page's side padding gets a
/// little tighter on compact phones.
class AppLayout {
  AppLayout._();

  /// Narrower than this is [ScreenSize.compact].
  static const double compactBelow = 360;

  /// Wider than this is [ScreenSize.wide].
  static const double wideAbove = 430;

  /// The widest a page's content gets. On the web anything wider than
  /// [webFrameBreakpoint] is already shown in a 430 px phone frame.
  static const double maxContentWidth = 480;

  /// Web: wider than this, the app is shown in the centred phone frame.
  static const double webFrameBreakpoint = 480;

  /// Width of the web phone frame (a large phone).
  static const double webFrameWidth = wideAbove;

  /// The largest system text size the app follows. Larger accessibility
  /// sizes are shown at this size so layouts don't break.
  static const double maxTextScale = 1.3;

  /// Shorter than this (iPhone SE 1st gen, small Androids, phones in
  /// landscape), tall fixed-size artwork should shrink or scroll.
  static const double shortBelow = 640;

  static ScreenSize screenSizeOf(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < compactBelow) return ScreenSize.compact;
    if (width > wideAbove) return ScreenSize.wide;
    return ScreenSize.regular;
  }

  static bool isCompact(BuildContext context) => screenSizeOf(context) == ScreenSize.compact;

  static bool isShort(BuildContext context) => MediaQuery.sizeOf(context).height < shortBelow;

  /// Horizontal page padding. [regular] is the screen's design value
  /// (usually 16 or 20); compact phones get 4 px less, and never under 12.
  static double pagePadding(BuildContext context, {double regular = 16}) {
    if (!isCompact(context)) return regular;
    return (regular - 4).clamp(12.0, regular).toDouble();
  }

  /// [pagePadding] on the left and right, for EdgeInsets.
  static EdgeInsets horizontalPadding(BuildContext context, {double regular = 16}) {
    return EdgeInsets.symmetric(horizontal: pagePadding(context, regular: regular));
  }
}

/// Centres [child] and keeps it no wider than [maxWidth], so content is
/// never stretched across a wide screen. The child gets the full width up
/// to that limit, and its own height.
///
/// Doesn't use LayoutBuilder, so it also works inside IntrinsicHeight.
class ResponsivePage extends StatelessWidget {
  const ResponsivePage({
    super.key,
    required this.child,
    this.maxWidth = AppLayout.maxContentWidth,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final double maxWidth;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}
