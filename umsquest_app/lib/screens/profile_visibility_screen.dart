import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import '../widgets/game_button.dart';
import '../widgets/game_header.dart';
import '../widgets/game_nav_tile.dart' show GameIconTile;
import '../widgets/game_pressable.dart';
import '../utils/friendly_error.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

/// Lets the user choose whether other players can see their profile
/// details (photo, level, badges, bio) when they tap this account from
/// the leaderboard -- see PlayerProfileDialog, which is what actually
/// reads this setting. Username always stays visible either way; this
/// only controls the rest.
class ProfileVisibilityScreen extends StatefulWidget {
  const ProfileVisibilityScreen({super.key});

  @override
  State<ProfileVisibilityScreen> createState() => _ProfileVisibilityScreenState();
}

class _ProfileVisibilityScreenState extends State<ProfileVisibilityScreen> {
  late String _selected;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _selected = context.read<AuthService>().userProfile?.profileVisibility ?? 'public';
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      await context.read<AuthService>().updateProfile(profileVisibility: _selected);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_selected == 'public'
              ? tr('Profile visibility set to Public.', 'Keterlihatan profil ditetapkan kepada Awam.')
              : tr('Profile visibility set to Private.', 'Keterlihatan profil ditetapkan kepada Peribadi.'))),
        );
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: tr('Profile Visibility', 'Keterlihatan Profil'),
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  tr('Choose who can see your full profile when they tap you on the leaderboard.', 'Pilih siapa yang boleh melihat profil penuh anda apabila mereka mengetik nama anda dalam carta kedudukan.'),
                  style: TextStyle(color: colors.textSecondary, fontSize: 13.5, height: 1.4),
                ),
                const SizedBox(height: 20),
                _VisibilityOption(
                  colors: colors,
                  icon: Icons.public_rounded,
                  title: tr('Public', 'Awam'),
                  description: tr('Other players can see your profile photo, level, badges, and bio.', 'Pemain lain boleh melihat foto profil, tahap, lencana dan bio anda.'),
                  selected: _selected == 'public',
                  onTap: () => setState(() => _selected = 'public'),
                ),
                const SizedBox(height: 12),
                _VisibilityOption(
                  colors: colors,
                  icon: Icons.lock_rounded,
                  title: tr('Private', 'Peribadi'),
                  description: tr('Other players see only your name, photo, banner, rank and points. Your level, badges and bio stay hidden.', 'Pemain lain hanya melihat nama, foto, sepanduk, kedudukan dan mata anda. Tahap, lencana dan bio anda kekal tersembunyi.'),
                  selected: _selected == 'private',
                  onTap: () => setState(() => _selected = 'private'),
                ),
                const SizedBox(height: 24),
                GameButton(
                  label: tr('Save', 'Simpan'),
                  icon: Icons.check_rounded,
                  loading: _isSaving,
                  onPressed: _isSaving ? null : _save,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VisibilityOption extends StatelessWidget {
  const _VisibilityOption({
    required this.colors,
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final AppColors colors;
  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // A choice card that stands on its edge (like a nav tile) and squashes
    // when pressed; the chosen one is tinted green with a theme-coloured
    // border and edge, and its radio fills.
    final accent = colors.accentText;
    final edge = selected ? Color.lerp(accent, Colors.black, colors.isDark ? 0 : 0.15)! : colors.cardBorder;
    final duration = GameMotion.of(context, GameMotion.state);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: GamePressable(
        onTap: onTap,
        semanticLabel: '$title. $description',
        builder: (context, pressed) => AnimatedContainer(
          duration: duration,
          curve: GameMotion.arrive,
          margin: EdgeInsets.only(top: pressed ? 3 : 0, bottom: pressed ? 0 : 3),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? colors.successBackground : colors.cardBackground,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? accent : colors.cardBorder, width: selected ? 2 : 1.2),
            boxShadow: [
              BoxShadow(color: edge, offset: Offset(0, pressed ? 1 : 4)),
              BoxShadow(color: colors.shadow, offset: const Offset(0, 8), blurRadius: 16),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GameIconTile(icon: icon, tone: selected ? AppColors.brandGreen : colors.textSecondary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: colors.textPrimary)),
                    const SizedBox(height: 3),
                    Text(description, style: TextStyle(color: colors.textSecondary, fontSize: 13, height: 1.35)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedContainer(
                duration: duration,
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? accent : Colors.transparent,
                  border: Border.all(color: selected ? accent : colors.textSecondary, width: 2),
                ),
                child: selected ? AppIcon(Icons.check_rounded, size: 16, color: colors.isDark ? colors.cardBackground : Colors.white) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
