import 'package:flutter/material.dart';

import 'app_layout.dart';
import 'campus_scene.dart';

/// Web only (main.dart applies it when kIsWeb): on wide screens -- a laptop,
/// a tablet, a phone turned sideways -- the app is shown in a centred,
/// phone-width column over the campus scene from the splash screen, so the
/// layouts look as they do on a phone. Phones (480 px wide or less) use the
/// full width and are passed through unchanged.
class WebPhoneFrame extends StatelessWidget {
  const WebPhoneFrame({super.key, required this.child});

  final Widget child;

  /// Wider than this, the app goes in the frame.
  static const double breakpoint = AppLayout.webFrameBreakpoint;

  /// Width of the frame (a large phone).
  static const double frameWidth = AppLayout.webFrameWidth;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width <= breakpoint) return child;

    return Stack(
      fit: StackFit.expand,
      children: [
        const ExcludeSemantics(child: CampusScene(horizon: 0.55)),
        Center(
          child: Container(
            width: frameWidth,
            height: double.infinity,
            decoration: const BoxDecoration(
              boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 32, spreadRadius: 2)],
            ),
            child: ClipRect(
              // Screens size themselves from MediaQuery, so it reports the
              // frame, not the whole window. Only the sides are trimmed: the
              // frame still reaches the top and bottom edges, so top/bottom
              // safe areas still apply.
              child: MediaQuery(
                data: media.copyWith(
                  size: Size(frameWidth, media.size.height),
                  padding: media.padding.copyWith(left: 0, right: 0),
                  viewPadding: media.viewPadding.copyWith(left: 0, right: 0),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
