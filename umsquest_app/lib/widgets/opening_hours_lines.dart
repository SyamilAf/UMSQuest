import 'package:flutter/material.dart';

import '../models/campus_location.dart';
import '../theme/app_colors.dart';
import 'app_icon.dart';

/// A place's opening hours under a clock: one line, or one per time of the
/// year ("Semester: ...", "Semester break: ..."). On the location card and
/// at each stop of the tour preview.
class OpeningHoursLines extends StatelessWidget {
  const OpeningHoursLines({super.key, required this.lines, required this.colors, this.fontSize = 13});

  final List<LocationHours> lines;
  final AppColors colors;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: fontSize, color: colors.textSecondary, height: 1.3);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIcon(Icons.schedule, size: fontSize + 2, color: colors.textSecondary),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, line) in lines.indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 3),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (line.label.isNotEmpty)
                          TextSpan(text: '${line.label}: ', style: const TextStyle(fontWeight: FontWeight.w800)),
                        TextSpan(text: line.hours),
                      ],
                    ),
                    style: style,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
