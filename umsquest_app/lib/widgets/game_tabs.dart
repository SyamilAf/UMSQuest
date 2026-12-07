import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_haptics.dart';
import '../theme/game_motion.dart';
import 'app_icon.dart';

/// One choice in [GameTabs].
class GameTab<T> {
  const GameTab({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// The game's one tab bar (DESIGN.md, "Tabs"), for switching what a screen
/// shows: Daily / Weekly / Special, Rewards / Badges, General / Student /
/// Events. It sits in a [GameHeader] on the gradient: a translucent track
/// with a white pill that slides to the chosen tab. Each tab is 48 px tall
/// to tap, and gives a selection haptic.
///
/// Labels stay on one line and shrink a little rather than wrap, so it fits
/// a 320 px phone at text scale 1.3. With reduce motion on, the pill moves
/// without sliding.
class GameTabs<T> extends StatelessWidget {
  const GameTabs({super.key, required this.tabs, required this.selected, required this.onChanged});

  final List<GameTab<T>> tabs;
  final T selected;
  final ValueChanged<T> onChanged;

  static const _height = 48.0;
  static const _inset = 4.0;

  @override
  Widget build(BuildContext context) {
    final index = tabs.indexWhere((t) => t.value == selected);
    // Treasure Ink on the gold pill (8.6:1). Gold marks the chosen tab on
    // every screen (DESIGN.md, "The Gold Means Achievement Rule").
    const selectedInk = AppColors.treasureInk;
    final duration = GameMotion.of(context, GameMotion.state);

    return Container(
      height: _height,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth / tabs.length;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (index >= 0)
                AnimatedPositioned(
                  duration: duration,
                  curve: GameMotion.arrive,
                  left: width * index + _inset,
                  width: width - _inset * 2,
                  top: _inset,
                  bottom: _inset,
                  child: DecoratedBox(
                    // A glossy gold pill: lit from above, resting on a soft shadow.
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [AppColors.treasureGoldLight, AppColors.treasureGold],
                      ),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 8, offset: const Offset(0, 3))],
                    ),
                  ),
                ),
              Material(
                type: MaterialType.transparency,
                child: Row(
                  children: [
                    for (final tab in tabs)
                      Expanded(
                        child: _TabButton(
                          tab: tab,
                          isSelected: tab.value == selected,
                          selectedInk: selectedInk,
                          duration: duration,
                          onTap: () {
                            if (tab.value == selected) return;
                            GameHaptics.select();
                            onChanged(tab.value);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.tab, required this.isSelected, required this.selectedInk, required this.duration, required this.onTap});

  final GameTab<Object?> tab;
  final bool isSelected;
  final Color selectedInk;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? selectedInk : Colors.white;
    final icon = tab.icon;
    return Semantics(
      button: true,
      selected: isSelected,
      inMutuallyExclusiveGroup: true,
      label: tab.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedDefaultTextStyle(
                duration: duration,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: color),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: color),
                        duration: duration,
                        builder: (context, value, _) => AppIcon(icon, size: 15, color: value),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(tab.label, maxLines: 1),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A second, lighter choice under [GameTabs] in a [GameHeader] (DESIGN.md,
/// "Tabs"): separate pills, such as the leaderboard's Weekly / Monthly /
/// All Time. The chosen one is gold like the tab pill; the others sit
/// recessed on the gradient. Each is 48 px tall to tap and gives a
/// selection haptic; labels shrink rather than wrap.
class GameChips<T> extends StatelessWidget {
  const GameChips({super.key, required this.chips, required this.selected, required this.onChanged});

  final List<GameTab<T>> chips;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final duration = GameMotion.of(context, GameMotion.state);
    return Row(
      children: [
        for (var i = 0; i < chips.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _Chip(
              chip: chips[i],
              isSelected: chips[i].value == selected,
              duration: duration,
              onTap: () {
                if (chips[i].value == selected) return;
                GameHaptics.select();
                onChanged(chips[i].value);
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.chip, required this.isSelected, required this.duration, required this.onTap});

  final GameTab<Object?> chip;
  final bool isSelected;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      inMutuallyExclusiveGroup: true,
      label: chip.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: duration,
              curve: GameMotion.arrive,
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isSelected
                      ? const [AppColors.treasureGoldLight, AppColors.treasureGold]
                      : [Colors.black.withValues(alpha: 0.12), Colors.black.withValues(alpha: 0.12)],
                ),
                border: Border.all(color: isSelected ? AppColors.treasureGoldDeep : Colors.white.withValues(alpha: 0.16)),
                boxShadow: [
                  if (isSelected) BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 6, offset: const Offset(0, 2)),
                ],
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    chip.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: isSelected ? AppColors.treasureInk : Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
