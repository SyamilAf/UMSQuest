import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../services/app_status_service.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../widgets/guest_save_sheet.dart';
import '../services/theme_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';
import '../widgets/user_avatar.dart';
import '../theme/game_haptics.dart';
import '../widgets/game_button.dart';
import '../widgets/game_card.dart';
import '../widgets/game_header.dart';
import '../widgets/language_pill.dart';
import '../widgets/settings_rows.dart';
import '../services/app_version_service.dart';
import 'about_screen.dart';
import 'account_information_screen.dart';
import 'change_password_screen.dart';
import 'feedback_screen.dart';
import 'legal_screen.dart';
import 'my_feedback_screen.dart';
import 'profile_visibility_screen.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

/// The Settings screen: Account, Privacy, Preferences, About, then Sign
/// Out. Per explicit instruction, Sign Out, Account Information, Change
/// Password, Profile Visibility, Dark Mode, Language Preference (the
/// language of the content written in the admin portal, see
/// LanguageService), Feedback, and the Terms of Service / Privacy Policy
/// pages (written by an admin in the portal's Settings > About) are the
/// real ones. Push Notifications is local UI state only -- push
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

  Future<void> _confirmSignOut() async {
    if (context.read<AuthService>().isGuest) {
      await _confirmGuestSignOut();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(tr('Sign out of UMSQuest?', 'Log keluar daripada UMSQuest?')),
        content: Text(tr('You\'ll need to sign in again to continue.', 'Anda perlu log masuk semula untuk meneruskan.')),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(tr('Cancel', 'Batal'))),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(tr('Sign Out', 'Log Keluar'), style: TextStyle(color: AppColors.of(dialogContext).errorText, fontWeight: FontWeight.w800)),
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
        title: Text(tr('You\'ll lose your guest progress', 'Kemajuan tetamu anda akan hilang')),
        content: Text(
          tr(
            'You are playing as a guest, so your points, badges and photos aren\'t saved to an account. '
                'If you sign out now, you can\'t get them back.',
            'Anda bermain sebagai tetamu, jadi mata, lencana dan foto anda tidak disimpan dalam akaun. '
                'Jika anda log keluar sekarang, semuanya tidak dapat dikembalikan.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop('cancel'), child: Text(tr('Cancel', 'Batal'))),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop('save'), child: Text(tr('Save progress', 'Simpan kemajuan'))),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('signout'),
            child: Text(tr('Sign out anyway', 'Log keluar juga'), style: TextStyle(color: AppColors.of(dialogContext).errorText, fontWeight: FontWeight.w800)),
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
    final displayName = (profile?.displayName.isNotEmpty ?? false) ? profile!.displayName : tr('Explorer', 'Penjelajah');
    final isStudent = profile?.userType == UserType.student;

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: tr('Settings', 'Tetapan'),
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
                SettingsSectionLabel(tr('ACCOUNT', 'AKAUN'), colors: colors),
                const SizedBox(height: 8),
                SettingsCard(colors: colors, children: [
                  SettingsRow(
                    colors: colors,
                    icon: Icons.badge_outlined,
                    title: tr('Account Information', 'Maklumat Akaun'),
                    subtitle: tr('View your account details', 'Lihat butiran akaun anda'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountInformationScreen())),
                  ),
                  // Guests have no password yet; they get one by saving.
                  if (!isGuest) ...[
                    SettingsRowDivider(colors: colors),
                    SettingsRow(
                      colors: colors,
                      icon: Icons.lock_outline,
                      title: tr('Change Password', 'Tukar Kata Laluan'),
                      subtitle: tr('Update your password', 'Kemas kini kata laluan anda'),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordScreen())),
                    ),
                  ] else ...[
                    SettingsRowDivider(colors: colors),
                    SettingsRow(
                      colors: colors,
                      icon: Icons.cloud_upload_outlined,
                      title: tr('Save your progress', 'Simpan kemajuan anda'),
                      subtitle: tr('Link Google or an email to keep everything', 'Pautkan Google atau e-mel supaya semuanya tersimpan'),
                      onTap: () => showGuestSaveSheet(context),
                    ),
                  ],
                ]),
                const SizedBox(height: 20),
                SettingsSectionLabel(tr('PRIVACY', 'PRIVASI'), colors: colors),
                const SizedBox(height: 8),
                SettingsCard(colors: colors, children: [
                  SettingsRow(
                    colors: colors,
                    icon: Icons.shield_outlined,
                    title: tr('Profile Visibility', 'Keterlihatan Profil'),
                    subtitle: tr('Control what others see about you', 'Kawal perkara yang orang lain lihat tentang anda'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileVisibilityScreen())),
                  ),
                ]),
                const SizedBox(height: 20),
                SettingsSectionLabel(tr('PREFERENCES', 'KEUTAMAAN'), colors: colors),
                const SizedBox(height: 8),
                SettingsCard(colors: colors, children: [
                  _ToggleRow(
                    colors: colors,
                    icon: Icons.notifications_rounded,
                    title: tr('Push Notifications', 'Pemberitahuan'),
                    subtitle: tr('Quest alerts & achievements', 'Makluman misi & pencapaian'),
                    value: _pushNotifications,
                    onChanged: (v) => setState(() => _pushNotifications = v),
                  ),
                  SettingsRowDivider(colors: colors),
                  _ToggleRow(
                    colors: colors,
                    icon: Icons.dark_mode_rounded,
                    title: tr('Dark Mode', 'Mod Gelap'),
                    subtitle: tr('Switch to dark theme', 'Tukar kepada tema gelap'),
                    value: context.watch<ThemeService>().isDarkMode,
                    onChanged: (v) => context.read<ThemeService>().setDarkMode(v),
                  ),
                  SettingsRowDivider(colors: colors),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        SettingsRowIcon(icon: Icons.translate_rounded, colors: colors),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('Language Preference', 'Pilihan Bahasa'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                              Text(tr('Menus, quests, places, rewards and badges', 'Menu, misi, tempat, ganjaran dan lencana'), style: TextStyle(color: colors.textSecondary, fontSize: 12)),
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
                          child: LanguagePill(
                            colors: colors,
                            label: 'English',
                            selected: !context.watch<LanguageService>().isMalay,
                            onTap: () => context.read<LanguageService>().setLanguage('en'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: LanguagePill(
                            colors: colors,
                            label: 'Bahasa Melayu',
                            selected: context.watch<LanguageService>().isMalay,
                            onTap: () => context.read<LanguageService>().setLanguage('ms'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                SettingsSectionLabel(tr('ABOUT', 'PERIHAL'), colors: colors),
                const SizedBox(height: 8),
                SettingsCard(colors: colors, children: [
                  FutureBuilder<AppVersionInfo>(
                    future: AppVersionService.load(),
                    builder: (context, snapshot) => SettingsRow(
                      colors: colors,
                      icon: Icons.info_rounded,
                      title: tr('About UMSQuest', 'Perihal UMSQuest'),
                      subtitle: snapshot.data?.label ?? tr('Version, credits and support', 'Versi, kredit dan sokongan'),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AboutScreen())),
                    ),
                  ),
                  SettingsRowDivider(colors: colors),
                  SettingsRow(
                    colors: colors,
                    icon: Icons.description_outlined,
                    title: tr('Terms of Service', 'Terma Perkhidmatan'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LegalScreen(kind: LegalKind.terms))),
                  ),
                  SettingsRowDivider(colors: colors),
                  SettingsRow(
                    colors: colors,
                    icon: Icons.privacy_tip_outlined,
                    title: tr('Privacy Policy', 'Dasar Privasi'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LegalScreen(kind: LegalKind.privacy))),
                  ),
                  SettingsRowDivider(colors: colors),
                  SettingsRow(
                    colors: colors,
                    icon: Icons.feedback_outlined,
                    title: tr('Feedback', 'Maklum Balas'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FeedbackScreen())),
                  ),
                  SettingsRowDivider(colors: colors),
                  SettingsRow(
                    colors: colors,
                    icon: Icons.forum_outlined,
                    title: tr('My Feedback', 'Maklum Balas Saya'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyFeedbackScreen())),
                  ),
                ]),
                const SizedBox(height: 24),
                GameButton.danger(
                  label: tr('Sign Out of UMSQuest', 'Log Keluar daripada UMSQuest'),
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
          SettingsRowIcon(icon: icon, colors: colors),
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
