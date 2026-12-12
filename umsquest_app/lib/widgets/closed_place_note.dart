import 'package:flutter/material.dart';

import '../models/campus_location.dart';
import '../models/localized_text.dart';
import '../theme/app_colors.dart';
import '../utils/app_dates.dart';
import 'route_preview_sheet.dart' show PanelNote;

/// What players are told about a place that is closed for now: "Closed for
/// now: Roof repairs. Reopens 1 March 2027." With [named], the place's
/// name leads ("Chancellor Hall is closed for now..."), for a quest card.
String closedPlaceText(CampusLocation location, {bool named = false}) {
  final head = named
      ? tr('${location.name} is closed for now', '${location.name} ditutup buat sementara')
      : tr('Closed for now', 'Ditutup buat sementara');
  final reason = location.closureNote.trim();
  final day = location.reopensOn;
  final reopens = day == null ? '' : tr('Reopens ${AppDates.dayMonthYearLong(day)}.', 'Dibuka semula ${AppDates.dayMonthYearLong(day)}.');
  if (reason.isNotEmpty) {
    final sentence = RegExp(r'[.!?]$').hasMatch(reason) || reopens.isEmpty ? reason : '$reason.';
    return [ '$head: $sentence', if (reopens.isNotEmpty) reopens ].join(' ');
  }
  if (reopens.isNotEmpty) return '$head. $reopens';
  return tr('$head, until further notice.', '$head sehingga diberitahu kelak.');
}

/// The red notice for a place that is closed for now.
class ClosedPlaceNote extends StatelessWidget {
  const ClosedPlaceNote({super.key, required this.location, this.named = false});

  final CampusLocation location;
  final bool named;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return PanelNote(
      icon: Icons.construction_rounded,
      text: closedPlaceText(location, named: named),
      background: colors.errorBackground,
      foreground: colors.errorText,
    );
  }
}
