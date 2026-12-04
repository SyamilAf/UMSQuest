// Debug-only layout preview of shared pop-ups that are hard to reach in a
// normal session (the location-discovered screen, the badge-unlocked
// pop-up, the bottom nav, a snackbar). No Firebase. Never used by the
// Android build or the hosted web app.
//
//   flutter run -d chrome -t tool/preview_widgets.dart
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:umsquest_app/models/campus_badge.dart';
import 'package:umsquest_app/platform/web_app_setup_io.dart' if (dart.library.js_interop) 'package:umsquest_app/platform/web_app_setup_web.dart';
import 'package:umsquest_app/services/theme_service.dart';
import 'package:umsquest_app/theme/app_colors.dart';
import 'package:umsquest_app/widgets/app_bottom_nav.dart';
import 'package:umsquest_app/widgets/app_layout.dart';
import 'package:umsquest_app/widgets/badge_artwork.dart';
import 'package:umsquest_app/widgets/navigation_overlays.dart';
import 'package:umsquest_app/widgets/web_phone_frame.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => ThemeService(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: AppColors.brandGreen, scaffoldBackgroundColor: const Color(0xFFF1FAF5), useMaterial3: true),
        home: const _Preview(),
        builder: (context, child) {
          final app = MediaQuery.withClampedTextScaling(maxScaleFactor: AppLayout.maxTextScale, child: child!);
          return kIsWeb ? WebSafeAreaInsets(child: WebPhoneFrame(child: app)) : app;
        },
      ),
    ),
  );
}

const _badges = [
  CampusBadge(
    id: 'b2',
    name: 'Faculty of Business Gallery Connoisseur',
    description: 'Visit the gallery of the Faculty of Business, Economics and Accountancy three times during the semester.',
    category: 'exploration',
    icon: 'trophy',
    criteriaType: 'questCount',
    rarity: 'legendary',
  ),
  CampusBadge(id: 'b1', name: 'First Steps', description: 'Complete your first quest.', category: 'exploration', icon: 'trophy', criteriaType: 'questCount'),
];

class _Preview extends StatelessWidget {
  const _Preview();

  void _discovery(BuildContext context, {required bool primary}) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (routeContext) => Scaffold(
        body: DiscoveryOverlay(
          name: 'Faculty of Business, Economics and Accountancy Gallery',
          icon: Icons.museum_outlined,
          firstTime: true,
          message: 'You’ve discovered a new place on campus! 3 quests are waiting here. Complete them to earn XP, badges and rewards.',
          rewardText: 'Up to +1,250 XP here',
          primaryLabel: primary ? 'View Quests' : null,
          onPrimary: primary ? () => Navigator.of(routeContext).pop() : null,
          onContinue: () => Navigator.of(routeContext).pop(),
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: SafeArea(
              bottom: false,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ElevatedButton(onPressed: () => _discovery(context, primary: true), child: const Text('Open discovery')),
                  ElevatedButton(onPressed: () => _discovery(context, primary: false), child: const Text('Open discovery plain')),
                  ElevatedButton(onPressed: () => showBadgesUnlocked(context, _badges), child: const Text('Open badge popup')),
                  ElevatedButton(
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Could not set that photo: the image is too large. Please choose a smaller one and try again.'),
                    )),
                    child: const Text('Open snackbar'),
                  ),
                ],
              ),
            ),
          ),
          AppBottomNav(activeLabel: 'Profile', onTap: (_) {}),
        ],
      ),
    );
  }
}
