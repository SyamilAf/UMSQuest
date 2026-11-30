import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/campus_reward.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// "18 October 2026", as on the certificate.
String certificateDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Draws the player's name (and the claim date) onto the admin's
/// certificate design at full resolution and returns it as a PNG.
/// Uses the same placement rules as the admin portal's preview: each text
/// is centred on its saved point, with its size a fraction of the width.
Future<Uint8List> renderCertificate({
  required Uint8List design,
  required CertificateLayout layout,
  required String name,
  required DateTime claimedAt,
}) async {
  final codec = await ui.instantiateImageCodec(design);
  final image = (await codec.getNextFrame()).image;
  final w = image.width.toDouble();
  final h = image.height.toDouble();

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));
  canvas.drawImage(image, Offset.zero, Paint()..filterQuality = FilterQuality.high);

  void drawText(String text, double x, double y, double size, Color color, bool bold) {
    var fontSize = size * w;
    TextPainter layoutText() => TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontSize: fontSize,
              color: color,
              height: 1.15,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              fontFamily: layout.serif ? 'serif' : null,
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();

    var painter = layoutText();
    // A very long name shrinks to fit inside the design instead of spilling over.
    final maxWidth = w * 0.9;
    if (painter.width > maxWidth) {
      fontSize = fontSize * maxWidth / painter.width;
      painter = layoutText();
    }
    painter.paint(canvas, Offset(x * w - painter.width / 2, y * h - painter.height / 2));
  }

  drawText(name, layout.nameX, layout.nameY, layout.nameSize, layout.nameColor, layout.nameBold);
  if (layout.showDate) {
    drawText(certificateDate(claimedAt), layout.dateX, layout.dateY, layout.dateSize, layout.dateColor, false);
  }

  final picture = recorder.endRecording();
  final output = await picture.toImage(image.width, image.height);
  final data = await output.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  output.dispose();
  return data!.buffer.asUint8List();
}
