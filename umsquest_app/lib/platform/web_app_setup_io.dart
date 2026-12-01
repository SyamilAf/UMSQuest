import 'package:flutter/widgets.dart';

// Android/iOS: nothing to set up. These exist only so main.dart compiles
// the same way on every platform; the web versions are in
// web_app_setup_web.dart.

void setUpWebApp() {}

/// On Android/iOS the system already gives Flutter the notch and home-bar
/// insets, so this passes [child] through unchanged.
class WebSafeAreaInsets extends StatelessWidget {
  const WebSafeAreaInsets({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
