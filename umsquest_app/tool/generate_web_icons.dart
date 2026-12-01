// Generates the web/PWA icons from the app's own UmsQuestLogo widget (the
// Android launcher icon is still the default Flutter logo, so it isn't
// used). The background is the splash screen's sky.
//
// Run from umsquest_app/:
//   flutter test tool/generate_web_icons.dart
//
// Writes web/icons/*.png (including logo.png for the loading screen) and
// web/favicon.png. Not part of the app build.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umsquest_app/widgets/campus_scene.dart';

/// The splash screen's sky (CampusScene), top to bottom.
const _sky = [Color(0xFF8FD3EA), Color(0xFFC9ECF2), Color(0xFFEEF9F1)];

class _IconSpec {
  const _IconSpec(this.path, this.size, {required this.logoHeight, this.background = true, this.cornerRadius = 0});

  final String path;
  final double size;

  /// Height of the logo as a share of the icon's size.
  final double logoHeight;
  final bool background;

  /// Rounded corners as a share of the icon's size (0 = square, full-bleed).
  final double cornerRadius;
}

const _specs = [
  // "any" icons: a rounded app-icon tile, used by desktop browsers.
  _IconSpec('web/icons/Icon-192.png', 192, logoHeight: 0.72, cornerRadius: 0.22),
  _IconSpec('web/icons/Icon-512.png', 512, logoHeight: 0.72, cornerRadius: 0.22),
  // Maskable: full-bleed, with the logo inside the 80% safe circle that
  // Android may crop to.
  _IconSpec('web/icons/Icon-maskable-192.png', 192, logoHeight: 0.58),
  _IconSpec('web/icons/Icon-maskable-512.png', 512, logoHeight: 0.58),
  // iOS home screen: must be opaque and square (iOS rounds the corners).
  _IconSpec('web/icons/apple-touch-icon.png', 180, logoHeight: 0.7),
  // Browser tab: just the logo.
  _IconSpec('web/favicon.png', 64, logoHeight: 0.94, background: false),
  // The logo alone, for the loading screen in web/index.html.
  _IconSpec('web/icons/logo.png', 256, logoHeight: 0.94, background: false),
];

Widget _icon(_IconSpec spec) {
  final logoBox = spec.size * spec.logoHeight;
  // UmsQuestLogo's box is 1.3 x 1.55 times its `size`.
  final logo = UmsQuestLogo(size: logoBox / 1.55);
  return SizedBox(
    width: spec.size,
    height: spec.size,
    child: DecoratedBox(
      decoration: spec.background
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(spec.size * spec.cornerRadius),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: _sky,
                stops: [0, 0.55, 1],
              ),
            )
          : const BoxDecoration(),
      child: Center(child: logo),
    ),
  );
}

void main() {
  testWidgets('generate web icons', (tester) async {
    tester.view.physicalSize = const Size(1024, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final spec in _specs) {
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(key: key, child: _icon(spec)),
          ),
        ),
      );
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(spec.path).writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
  });
}
