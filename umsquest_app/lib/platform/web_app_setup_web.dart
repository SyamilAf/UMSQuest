import 'dart:js_interop';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:web/web.dart' as web;

/// Web: called from main() before runApp.
void setUpWebApp() {
  // Clean links (umsquest.web.app/play/...) instead of "#/" URLs.
  usePathUrlStrategy();
  _applyViewportFitCover();
}

/// Flutter replaces index.html's viewport tag with its own when it starts,
/// without viewport-fit=cover. Adding it back lets the app draw edge to
/// edge on iPhones (behind the status bar and home bar, like on Android),
/// with [WebSafeAreaInsets] keeping content clear of them.
void _applyViewportFitCover() {
  final meta = web.document.head?.querySelector('meta[name="viewport"]');
  final content = meta?.getAttribute('content');
  if (meta == null || content == null || content.contains('viewport-fit')) return;
  meta.setAttribute('content', '$content, viewport-fit=cover');
}

/// Flutter on the web doesn't report the iPhone's notch and home-bar
/// insets (MediaQuery padding is always zero), so SafeArea would do
/// nothing. This reads them from the browser -- CSS env(safe-area-inset-*)
/// -- and adds them to MediaQuery, so every existing SafeArea in the app
/// works the same as on Android/iOS.
class WebSafeAreaInsets extends StatefulWidget {
  const WebSafeAreaInsets({super.key, required this.child});

  final Widget child;

  @override
  State<WebSafeAreaInsets> createState() => _WebSafeAreaInsetsState();
}

class _WebSafeAreaInsetsState extends State<WebSafeAreaInsets> {
  late final web.HTMLDivElement _probe;
  late final JSFunction _onResize;
  EdgeInsets _insets = EdgeInsets.zero;

  @override
  void initState() {
    super.initState();
    // Flutter's own viewport tag may only exist once the app is running.
    _applyViewportFitCover();

    // An invisible element whose padding is the safe-area insets; the
    // browser resolves env() for us.
    _probe = web.HTMLDivElement();
    _probe.style.cssText = 'position:fixed;top:0;left:0;width:0;height:0;'
        'visibility:hidden;pointer-events:none;'
        'padding:env(safe-area-inset-top) env(safe-area-inset-right) '
        'env(safe-area-inset-bottom) env(safe-area-inset-left);';
    web.document.body?.append(_probe);
    _read();

    // Insets change when the phone turns or the browser bars move.
    _onResize = ((web.Event _) => _read()).toJS;
    web.window.addEventListener('resize', _onResize);
    web.window.addEventListener('orientationchange', _onResize);
  }

  @override
  void dispose() {
    web.window.removeEventListener('resize', _onResize);
    web.window.removeEventListener('orientationchange', _onResize);
    _probe.remove();
    super.dispose();
  }

  void _read() {
    final style = web.window.getComputedStyle(_probe);
    double px(String value) => double.tryParse(value.replaceAll('px', '').trim()) ?? 0;
    final insets = EdgeInsets.fromLTRB(
      px(style.paddingLeft),
      px(style.paddingTop),
      px(style.paddingRight),
      px(style.paddingBottom),
    );
    if (insets != _insets && mounted) setState(() => _insets = insets);
  }

  @override
  Widget build(BuildContext context) {
    if (_insets == EdgeInsets.zero) return widget.child;
    final media = MediaQuery.of(context);
    final viewPadding = EdgeInsets.fromLTRB(
      math.max(media.viewPadding.left, _insets.left),
      math.max(media.viewPadding.top, _insets.top),
      math.max(media.viewPadding.right, _insets.right),
      math.max(media.viewPadding.bottom, _insets.bottom),
    );
    // Same rule as Flutter's own: padding is what the keyboard doesn't
    // already cover.
    final padding = EdgeInsets.fromLTRB(
      viewPadding.left,
      viewPadding.top,
      viewPadding.right,
      math.max(0, viewPadding.bottom - media.viewInsets.bottom),
    );
    return MediaQuery(
      data: media.copyWith(viewPadding: viewPadding, padding: padding),
      child: widget.child,
    );
  }
}
