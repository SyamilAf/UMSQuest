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
import 'account_information_screen.dart';
import 'change_password_screen.dart';
import 'feedback_screen.dart';
import 'legal_screen.dart';
import 'my_feedback_screen.dart';
import 'profile_visibility_screen.dart';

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
            child: const Text('Sign Out', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w800)),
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
        icon: const Icon(Icons.warning_amber_rounded, color: Color(0xFFB45309), size: 32),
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
            child: const Text('Sign out anyway', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w800)),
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
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd]),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Padding(
                      padding: EdgeInsets.only(left: 12),
                      child: Text('Settings', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ),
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
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
                  child: Row(
                    children: [
                      UserAvatar(
                        photoBase64: profile?.photoBase64,
                        initial: displayName[0].toUpperCase(),
                        backgroundColor: isStudent ? AppColors.brandGreen : const Color(0xFF245BE8),
                        radius: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                            Text(profile?.email ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.textSecondary, fontSize: 12)),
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
                    title: 'Push Notifications',
                    subtitle: 'Quest alerts & achievements',
                    value: _pushNotifications,
                    onChanged: (v) => setState(() => _pushNotifications = v),
                  ),
                  _RowDivider(colors: colors),
                  _ToggleRow(
                    colors: colors,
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
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Language Preference', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                              Text('Choose English or Bahasa Melayu', style: TextStyle(color: colors.textMuted, fontSize: 12)),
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
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(child: Text('App Version', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary))),
                        const SizedBox(width: 12),
                        Text('v2.0.0 (Beta)', style: TextStyle(color: colors.textMuted, fontSize: 13)),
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
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _confirmSignOut,
                    icon: const Icon(Icons.logout, color: Color(0xFFDC2626), size: 18),
                    label: const Text('Sign Out of UMSQuest', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w800)),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: colors.errorBackground,
                      side: BorderSide.none,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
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

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children, required this.colors});
  final List<Widget> children;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
      child: Column(children: children),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider({required this.colors});
  final AppColors colors;
  @override
  Widget build(BuildContext context) => Divider(height: 1, color: colors.divider, indent: 14, endIndent: 14);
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
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: AppColors.brandGreen, size: 18),
            ),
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
            Icon(Icons.chevron_right, color: colors.iconMuted),
          ],
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.colors, required this.title, required this.subtitle, required this.value, required this.onChanged});
  final AppColors colors;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                Text(subtitle, style: TextStyle(color: colors.textSecondary, fontSize: 12)),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged, activeThumbColor: Colors.white, activeTrackColor: AppColors.brandGreenBright),
        ],
      ),
    );
  }
}

class _LanguagePill extends StatelessWidget {
  const _LanguagePill({required this.colors, required this.label, required this.selected, required this.onTap});
  final AppColors colors;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? colors.cardBackgroundSubtle : colors.cardBackground,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? AppColors.brandGreen : colors.cardBorder),
        ),
        // One line; "Bahasa Melayu" shrinks a little on 320 px phones with large text.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            textAlign: TextAlign.center,
            style: TextStyle(color: selected ? AppColors.brandGreen : colors.textSecondary, fontWeight: FontWeight.w800, fontSize: 12.5),
          ),
        ),
      ),
    );
  }
}
