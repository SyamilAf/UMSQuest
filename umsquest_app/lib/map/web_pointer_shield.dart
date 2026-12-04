import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

// Web only (imported only by CampusMapWebScreen).
//
// The 3D map is an HTML element under the Flutter UI. The browser hands a
// tap to the topmost HTML element under the finger, and Flutter only hears
// about it afterwards, so a tap on a Flutter button over the map would also
// pan the map or tap a pin under it. Under each Flutter control over the
// map, this puts an empty, invisible HTML element on top of the map: the
// tap lands on it instead, and still reaches Flutter as usual.
// (The same technique as the pointer_interceptor package, without adding a
// package.)

class WebPointerShield extends StatelessWidget {
  const WebPointerShield({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      // The child is laid out exactly as it would be without the shield.
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: HtmlElementView.fromTagName(
            tagName: 'div',
            // Nothing is drawn, so Flutter doesn't need an extra layer for it.
            isVisible: false,
            onElementCreated: (element) {
              (element as web.HTMLElement).style
                ..width = '100%'
                ..height = '100%';
            },
          ),
        ),
        child,
      ],
    );
  }
}
