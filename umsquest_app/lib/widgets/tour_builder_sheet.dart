import 'package:flutter/material.dart';

import '../models/campus_tour.dart';
import '../models/localized_text.dart';
import '../services/directions_service.dart';
import '../services/tour_planner.dart';
import '../services/tour_preview.dart';
import '../services/travel_mode_prefs.dart';
import '../theme/app_colors.dart';
import '../theme/game_haptics.dart';
import 'app_icon.dart';
import 'game_button.dart';
import 'game_stat_tile.dart';
import 'language_pill.dart';
import 'travel_mode_look.dart';

/// "Build my tour": how long, what the player likes, Walk or Bike, and
/// whether to end where they started. Returns the choices, or null when
/// the sheet is closed. The last choices are offered again next time.
Future<TourSetup?> showTourBuilderSheet(BuildContext context) {
  return showModalBottomSheet<TourSetup>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.read(context).cardBackground,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => const _TourBuilderSheet(),
  );
}

class _TourBuilderSheet extends StatefulWidget {
  const _TourBuilderSheet();

  @override
  State<_TourBuilderSheet> createState() => _TourBuilderSheetState();
}

class _TourBuilderSheetState extends State<_TourBuilderSheet> {
  /// The choices from the last time this session.
  static TourSetup? _last;

  late TourBudget _budget = _last?.budget ?? TourBudget.hour1;
  late final Set<String> _interests = {...?_last?.interests};
  late TravelMode _mode = _last?.mode ?? TravelMode.walking;
  late bool _roundTrip = _last?.roundTrip ?? false;

  @override
  void initState() {
    super.initState();
    // The first time: the way the player last travelled, if it was a bike.
    if (_last == null) {
      TravelModePrefs.load().then((prefs) {
        if (mounted && prefs.lastMode == TravelMode.cycling) setState(() => _mode = TravelMode.cycling);
      });
    }
  }

  void _pick(VoidCallback change) {
    GameHaptics.select();
    setState(change);
  }

  void _done() {
    final setup = TourSetup.custom(budget: _budget, interests: {..._interests}, mode: _mode, roundTrip: _roundTrip);
    _last = setup;
    Navigator.of(context).pop(setup);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget pill(Widget child) => ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: child);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: colors.cardBorder, borderRadius: BorderRadius.circular(999)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                GameCoin(icon: Icons.route_rounded, gem: AppColors.brandGreen, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Build my tour', 'Bina lawatan saya'),
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: colors.textPrimary),
                      ),
                      Text(
                        tr('We’ll pick the stops and the best order from where you are.', 'Kami akan memilih hentian dan susunan terbaik dari lokasi anda.'),
                        style: TextStyle(fontSize: 13, height: 1.35, color: colors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            _Section(title: tr('How much time do you have?', 'Berapa lama masa anda?'), colors: colors),
            // Four in a row on most phones; two rows of two when large text
            // or a narrow screen would shrink "Half day".
            LayoutBuilder(builder: (context, constraints) {
              Widget chip(TourBudget b) => Expanded(
                    child: pill(
                      LanguagePill(
                        colors: colors,
                        label: b.label,
                        selected: b == _budget,
                        onTap: () => _pick(() => _budget = b),
                      ),
                    ),
                  );
              Widget row(List<TourBudget> budgets) => Row(
                    children: [
                      for (final b in budgets) ...[
                        if (b != budgets.first) const SizedBox(width: 8),
                        chip(b),
                      ],
                    ],
                  );
              final roomy = constraints.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= 330;
              if (roomy) return row(TourBudget.values);
              return Column(
                children: [
                  row(TourBudget.values.sublist(0, 2)),
                  const SizedBox(height: 8),
                  row(TourBudget.values.sublist(2)),
                ],
              );
            }),
            _Section(
              title: tr('What do you like?', 'Apa yang anda minati?'),
              hint: _interests.isEmpty
                  ? tr('Optional. Pick none for a bit of everything.', 'Pilihan. Jangan pilih apa-apa untuk sedikit daripada semuanya.')
                  : tr('Only places that match. If none do, we’ll pick from all.', 'Hanya tempat yang sepadan. Jika tiada, kami pilih daripada semua.'),
              colors: colors,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final interest in TourInterest.values)
                  pill(
                    LanguagePill(
                      colors: colors,
                      label: interest.label,
                      icon: interest.icon,
                      exclusive: false,
                      selected: _interests.contains(interest.key),
                      onTap: () => _pick(() {
                        if (!_interests.remove(interest.key)) _interests.add(interest.key);
                      }),
                    ),
                  ),
              ],
            ),
            _Section(title: tr('How will you get around?', 'Bagaimana anda akan bergerak?'), colors: colors),
            Row(
              children: [
                for (final m in const [TravelMode.walking, TravelMode.cycling]) ...[
                  if (m != TravelMode.walking) const SizedBox(width: 8),
                  Expanded(
                    child: pill(
                      LanguagePill(
                        colors: colors,
                        label: m.label,
                        icon: m.icon,
                        selected: m == _mode,
                        onTap: () => _pick(() => _mode = m),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            MergeSemantics(
              child: Material(
                color: colors.cardBackgroundSubtle,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _pick(() => _roundTrip = !_roundTrip),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                    child: Row(
                      children: [
                        AppIcon(Icons.loop_rounded, size: 22, color: colors.accentText),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('End where I started', 'Tamat di tempat saya mula'),
                                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: colors.textPrimary),
                              ),
                              Text(
                                tr('The tour comes back to its start.', 'Lawatan kembali ke tempat mula.'),
                                style: TextStyle(fontSize: 12, color: colors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _roundTrip,
                          onChanged: (v) => _pick(() => _roundTrip = v),
                          activeThumbColor: Colors.white,
                          activeTrackColor: AppColors.readableOn(AppColors.brandGreen, Colors.white, minContrast: 3),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            GameButton(label: tr('Plan my tour', 'Rancang lawatan saya'), icon: Icons.route_rounded, onPressed: _done),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.colors, this.hint});

  final String title;
  final String? hint;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final hint = this.hint;
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: colors.textPrimary)),
          if (hint != null) Text(hint, style: TextStyle(fontSize: 12.5, color: colors.textSecondary)),
        ],
      ),
    );
  }
}
