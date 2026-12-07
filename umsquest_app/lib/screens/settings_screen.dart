import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../services/app_status_service.dart';
import '../services/auth_service.dart';
import '../widgets/guest_save_sheet.dart';
import '../services/theme_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';
import '../widgets/user_avatar.dart';
import '../theme/game_haptics.dart';
import '../theme/game_motion.dart';
import '../widgets/game_button.dart';
import '../widgets/game_card.dart';
import '../widgets/game_header.dart';
import '../widgets/game_pressable.dart';
import 'account_information_screen.dart';
import 'change_password_screen.dart';
import 'feedback_screen.dart';
import 'legal_screen.dart';
import 'my_feedback_screen.dart';
import 'profile_visibility_screen.dart';
import '../widgets/app_icon.dart';

/// The Settings screen: Account, Privacy, Preferences, About, then Sign
/// Out. Per explicit instruction, Sign Out, Account Information, Change
/// Password, Profile Visibility, Dark Mode, Feedback, and the Terms of
/// Service / Privacy Policy pages (written by an admin in the portal's
/// Settings > About) are the real ones. Push
/// Notifications and Language are local UI state only -- push
/// notifications were deliberately dropped in favor of in-app-only
/// notifications (see NotificationsScreen), so that toggle has nothing
/// real left to control.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _pushNotifications = true;
  String _language = 'English';

  Future<void> _confirmSignOut() async {
    if (context.read<AuthService>().isGuest) {
      await _confirmGuestSignOut();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Sign out of UMSQuest?'),
        content: const Text('You\'ll need to sign in again to continue.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('Sign Out', style: TextStyle(color: AppColors.of(dialogContext).errorText, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // Sign out FIRST, then pop all the way back to the very first route.
    // Settings is pushed a couple of levels deep (Dashboard/etc -> Profile
    // -> Settings), and AppRoot -- the widget that actually decides
    // "show login vs show dashboard" -- sits at the bottom of that stack,
    // not on top. Without popping back to it explicitly, the screen would
    // stay stuck showing this stale Settings page even after the account
    // is genuinely signed out underneath.
    await context.read<AuthService>().logout();
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  /// A guest's progress isn't saved to any account: warn before it's lost.
  Future<void> _confirmGuestSignOut() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        icon: AppIcon(Icons.warning_amber_rounded, color: AppColors.of(dialogContext).warningText, size: 32),
        title: const Text('You\'ll lose your guest progress'),
        content: const Text(
          'You are playing as a guest, so your points, badges and photos aren\'t saved to an account. '
          'If you sign out now, you can\'t get them back.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop('cancel'), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop('save'), child: const Text('Save progress')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('signout'),
            child: Text('Sign out anyway', style: TextStyle(color: AppColors.of(dialogContext).errorText, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'save') {
      await showGuestSaveSheet(context);
      return;
    }
    if (choice != 'signout') return;
    await context.read<AuthService>().logout();
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isGuest = context.watch<AuthService>().isGuest;
    final profile = context.watch<AuthService>().userProfile;
    final displayName = (profile?.displayName.isNotEmpty ?? false) ? profile!.displayName : 'Explorer';
    final isStudent = profile?.userType == UserType.student;

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: 'Settings',
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                AppLayout.pagePadding(context),
                16,
                AppLayout.pagePadding(context),
                16 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                GameCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: colors.accentText, width: 2)),
                        child: UserAvatar(
                          photoBase64: profile?.photoBase64,
                          initial: displayName[0].toUpperCase(),
                          backgroundColor: AppColors.avatarFill(isStudent: isStudent),
                          radius: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: colors.textPrimary)),
                            const SizedBox(height: 1),
                            Text(profile?.email ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _SectionLabel('ACCOUNT', colors: colors),
                const SizedBox(height: 8),
                _SettingsCard(colors: colors, children: [
                  _SettingsRow(
                    colors: colors,
                    icon: Icons.badge_outlined,
                    title: 'Account Information',
                    subtitle: 'View your account details',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountInformationScreen())),
                  ),
                  // Guests have no password yet; they get one by saving.
                  if (!isGuest) ...[
                    _RowDivider(colors: colors),
                    _SettingsRow(
                      colors: colors,
                      icon: Icons.lock_outline,
                      title: 'Change Password',
                      subtitle: 'Update your password',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordScreen())),
                    ),
                  ] else ...[
                    _RowDivider(colors: colors),
                    _SettingsRow(
                      colors: colors,
                      icon: Icons.cloud_upload_outlined,
                      title: 'Save your progress',
                      subtitle: 'Link Google or an email to keep everything',
                      onTap: () => showGuestSaveSheet(context),
                    ),
                  ],
                ]),
                const SizedBox(height: 20),
                _SectionLabel('PRIVACY', colors: colors),
                const SizedBox(height: 8),
                _SettingsCard(colors: colors, children: [
                  _SettingsRow(
                    colors: colors,
                    icon: Icons.shield_outlined,
                    title: 'Profile Visibility',
                    subtitle: 'Control what others see about you',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileVisibilityScreen())),
                  ),
                ]),
                const SizedBox(height: 20),
                _SectionLabel('PREFERENCES', colors: colors),
                const SizedBox(height: 8),
                _SettingsCard(colors: colors, children: [
                  _ToggleRow(
                    colors: colors,
                    icon: Icons.notifications_rounded,
                    title: 'Push Notifications',
                    subtitle: 'Quest alerts & achievements',
                    value: _pushNotifications,
                    onChanged: (v) => setState(() => _pushNotifications = v),
                  ),
                  _RowDivider(colors: colors),
                  _ToggleRow(
                    colors: colors,
                    icon: Icons.dark_mode_rounded,
                    title: 'Dark Mode',
                    subtitle: 'Switch to dark theme',
                    value: context.watch<ThemeService>().isDarkMode,
                    onChanged: (v) => context.read<ThemeService>().setDarkMode(v),
                  ),
                  _RowDivider(colors: colors),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        _RowIcon(icon: Icons.translate_rounded, colors: colors),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Language Preference', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                              Text('Choose English or Bahasa Melayu', style: TextStyle(color: colors.textSecondary, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: _LanguagePill(
                            colors: colors,
                            label: 'English',
                            selected: _language == 'English',
                            onTap: () => setState(() => _language = 'English'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _LanguagePill(
                            colors: colors,
                            label: 'Bahasa Melayu',
                            selected: _language == 'Bahasa Melayu',
                            onTap: () => setState(() => _language = 'Bahasa Melayu'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                _SectionLabel('ABOUT', colors: colors),
                const SizedBox(height: 8),
                _SettingsCard(colors: colors, children: [
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        _RowIcon(icon: Icons.info_rounded, colors: colors),
                        const SizedBox(width: 12),
                        Expanded(child: Text('App Version', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary))),
                        const SizedBox(width: 12),
                        Text('v2.0.0 (Beta)', style: TextStyle(color: colors.textSecondary, fontSize: 13, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  _RowDivider(colors: colors),
                  _SettingsRow(
                    colors: colors,
                    icon: Icons.description_outlined,
                    title: 'Terms of Service',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LegalScreen(kind: LegalKind.terms))),
                  ),
                  _RowDivider(colors: colors),
                  _SettingsRow(
                    colors: colors,
                    icon: Icons.privacy_tip_outlined,
                    title: 'Privacy Policy',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LegalScreen(kind: LegalKind.privacy))),
                  ),
                  _RowDivider(colors: colors),
                  _SettingsRow(
                    colors: colors,
                    icon: Icons.feedback_outlined,
                    title: 'Feedback',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FeedbackScreen())),
                  ),
                  _RowDivider(colors: colors),
                  _SettingsRow(
                    colors: colors,
                    icon: Icons.forum_outlined,
                    title: 'My Feedback',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyFeedbackScreen())),
                  ),
                ]),
                const SizedBox(height: 24),
                GameButton.danger(
                  label: 'Sign Out of UMSQuest',
                  icon: Icons.logout_rounded,
                  onPressed: _confirmSignOut,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {required this.colors});
  final String text;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(text, style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w800, fontSize: 11.5, letterSpacing: 0.4)),
    );
  }
}

/// A group of settings (Level 3, calm): the card colour on a hairline.
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children, required this.colors});
  final List<Widget> children;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return GameCard.calm(
      padding: EdgeInsets.zero,
      child: Column(children: children),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider({required this.colors});
  final AppColors colors;
  @override
  Widget build(BuildContext context) => Divider(height: 1, color: colors.divider, indent: 62, endIndent: 14);
}

/// A setting's icon on a small tile tinted with the App Theme's colour.
class _RowIcon extends StatelessWidget {
  const _RowIcon({required this.icon, required this.colors});
  final IconData icon;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.brandGreen.withValues(alpha: colors.isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(11),
      ),
      child: AppIcon(icon, color: colors.accentText, size: 19),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.colors, required this.icon, required this.title, this.subtitle, required this.onTap});
  final AppColors colors;
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        GameHaptics.select();
        onTap();
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              _RowIcon(icon: icon, colors: colors),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                    if (subtitle != null) Text(subtitle!, style: TextStyle(color: colors.textSecondary, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(shape: BoxShape.circle, color: colors.cardBackgroundSubtle),
                child: AppIcon(Icons.chevron_right_rounded, size: 19, color: colors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.colors, required this.icon, required this.title, required this.subtitle, required this.value, required this.onChanged});
  final AppColors colors;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          _RowIcon(icon: icon, colors: colors),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                Text(subtitle, style: TextStyle(color: colors.textSecondary, fontSize: 12)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged == null
                ? null
                : (v) {
                    GameHaptics.select();
                    onChanged(v);
                  },
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.readableOn(AppColors.brandGreen, Colors.white, minContrast: 3),
          ),
        ],
      ),
    );
  }
}

/// A language choice: the chosen one is lit in the App Theme's colour
/// (deepened so white reads at 4.5:1) and raised on its edge, like the
/// quest details' mode pill; the other is a quiet outline.
class _LanguagePill extends StatelessWidget {
  const _LanguagePill({required this.colors, required this.label, required this.selected, required this.onTap});
  final AppColors colors;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fill = AppColors.readableOn(AppColors.brandGreen, Colors.white);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: GamePressable(
        onTap: onTap,
        semanticLabel: label,
        builder: (context, pressed) => AnimatedContainer(
          duration: GameMotion.of(context, GameMotion.press),
          margin: EdgeInsets.only(top: selected && pressed ? 2 : 0, bottom: selected && !pressed ? 3 : (selected ? 1 : 3)),
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? fill : colors.cardBackground,
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color.lerp(fill, Colors.white, 0.16)!, fill],
                  )
                : null,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? Colors.white.withValues(alpha: 0.3) : colors.cardBorder, width: 1.5),
            boxShadow: selected ? [BoxShadow(color: Color.lerp(fill, Colors.black, 0.4)!, offset: Offset(0, pressed ? 1 : 3))] : null,
          ),
          // One line; "Bahasa Melayu" shrinks a little on 320 px phones with large text.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: TextStyle(color: selected ? Colors.white : colors.textSecondary, fontWeight: FontWeight.w900, fontSize: 13),
            ),
          ),
        ),
      ),
    );
  }
}
