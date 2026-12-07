import 'package:flutter/material.dart';

import '../map/open_campus_map.dart';
import 'leaderboard_screen.dart';
import 'profile_screen.dart';
import 'quests_screen.dart';

/// Tells screens when they are covered and uncovered (RouteAware). The
/// dashboard refreshes its numbers when it shows again.
final RouteObserver<ModalRoute<void>> appRouteObserver = RouteObserver<ModalRoute<void>>();

/// What every bottom-nav tap does, from any screen (DESIGN.md, "Bottom
/// nav"), so the tabs behave like tabs:
///
/// - Home goes back to the dashboard, however deep the player is.
/// - Quests, Ranks and Profile replace whatever is above the dashboard, so
///   there is only ever one tab screen on top of it, and Back (or Home)
///   from any tab lands on the dashboard.
/// - Map opens the campus map over the current screen; closing it comes
///   back here.
///
/// [current] is the tab the screen belongs to; tapping it does nothing.
Future<void> openTab(BuildContext context, String label, {String? current}) async {
  if (label == current) return;
  final navigator = Navigator.of(context);
  switch (label) {
    case 'Home':
      navigator.popUntil((route) => route.isFirst);
    case 'Map':
      await openCampusMap(context);
    case 'Quests':
      _replaceTab(navigator, const QuestsScreen());
    case 'Ranks':
      _replaceTab(navigator, const LeaderboardScreen());
    case 'Profile':
      _replaceTab(navigator, const ProfileScreen());
  }
}

void _replaceTab(NavigatorState navigator, Widget screen) {
  navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => screen), (route) => route.isFirst);
}
