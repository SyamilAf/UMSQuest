import 'package:flutter/material.dart';

import 'game_stat_tile.dart';

/// A quick-action tile (DESIGN.md, "Quick-action tile"): the dashboard's
/// shortcuts, a raised [GameStatTile] with no number. A wash of the
/// action's own [color] with a 3D coin in that colour and the label under
/// it; it sinks onto its edge when pressed. Shrinks with the space it's
/// given on a 320 px phone.
class ActionTile extends StatelessWidget {
  const ActionTile({super.key, required this.icon, required this.label, required this.color, required this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GameStatTile(icon: icon, label: label, gem: color, onTap: onTap);
}
