import 'package:flutter/material.dart';

import '../widgets/app_layout.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

class AccountTypeScreen extends StatelessWidget {
  const AccountTypeScreen({
    super.key,
    required this.onSelectStudent,
    required this.onSelectVisitor,
    required this.onGoToLogin,
    this.setupEmail,
    this.busy = false,
    this.onPlayAsGuest,
  });

  final VoidCallback onSelectStudent;
  final VoidCallback onSelectVisitor;
  final VoidCallback onGoToLogin;

  /// Set when someone is already signed in but has no UMSQuest profile yet:
  /// the screen then reads "Let's finish setting up your account", and the
  /// bottom link signs them out instead of going to sign-in.
  final String? setupEmail;

  /// Shows progress and ignores taps while the account is being set up.
  final bool busy;

  /// "Play as Guest" (no account). Hidden when null and in setup mode.
  final VoidCallback? onPlayAsGuest;

  @override
  Widget build(BuildContext context) {
    final setupEmail = this.setupEmail;
    final isSetup = setupEmail != null;

    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isSetup)
            AuthHeading(
              tag: tr('Almost there', 'Hampir siap'),
              title: tr("Let's finish setting up your account", 'Mari lengkapkan persediaan akaun anda'),
              subtitle: tr('Choose how you will use UMSQuest.', 'Pilih cara anda akan menggunakan UMSQuest.'),
            )
          else
            AuthHeading(
              tag: tr('Join UMSQuest', 'Sertai UMSQuest'),
              title: tr('Choose your account type', 'Pilih jenis akaun anda'),
              subtitle: tr('Select the account that matches how you will use the app.', 'Pilih akaun yang sesuai dengan cara anda menggunakan aplikasi ini.'),
            ),
          const SizedBox(height: 20),

          if (isSetup && setupEmail.isNotEmpty)
            InfoBox(icon: Icons.account_circle_outlined, title: tr('Signed in as', 'Log masuk sebagai'), message: setupEmail),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(color: kBrandGreen, backgroundColor: kBackgroundGreen),
            ),

          AbsorbPointer(
            absorbing: busy,
            child: Column(
              children: [
                _ChoiceCard(
                  icon: Icons.school_rounded,
                  colors: const [Color(0xFF24AC7A), Color(0xFF0E6A49)],
                  title: tr('UMS Student', 'Pelajar UMS'),
                  subtitle: tr('Use your official UMS student email.', 'Gunakan e-mel rasmi pelajar UMS anda.'),
                  note: tr('Student ID required', 'Perlu No. Matrik'),
                  onTap: onSelectStudent,
                ),
                const SizedBox(height: 12),
                _ChoiceCard(
                  icon: Icons.explore_rounded,
                  colors: const [Color(0xFF4C7DF0), Color(0xFF2452D9)],
                  title: tr('Campus Visitor', 'Pelawat Kampus'),
                  subtitle: tr('Explore UMS through general campus features.', 'Terokai UMS melalui ciri kampus umum.'),
                  note: tr('Open access', 'Akses terbuka'),
                  onTap: onSelectVisitor,
                ),
              ],
            ),
          ),

          if (!isSetup && onPlayAsGuest != null) ...[
            const SizedBox(height: 16),
            SecondaryButton(
              label: tr('Play as Guest', 'Main sebagai Tetamu'),
              icon: Icons.person_outline_rounded,
              onPressed: onPlayAsGuest,
              loading: busy,
            ),
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: Center(
                child: Text(
                  tr('No account needed. Save your progress any time.', 'Tiada akaun diperlukan. Simpan kemajuan anda bila-bila masa.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kTextMuted, fontSize: 12.5),
                ),
              ),
            ),
            const LegalAgreementNote(),
          ],

          SwitchText(
            text: isSetup ? tr('Not you?', 'Bukan anda?') : tr('Already have an account?', 'Sudah mempunyai akaun?'),
            actionLabel: isSetup ? tr('Use a different account', 'Guna akaun lain') : tr('Sign in', 'Log masuk'),
            onPressed: onGoToLogin,
          ),
        ],
      ),
    );
  }
}

/// One account type, styled like a character-select card.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.icon,
    required this.colors,
    required this.title,
    required this.subtitle,
    required this.note,
    required this.onTap,
  });

  final IconData icon;
  final List<Color> colors;
  final String title;
  final String subtitle;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = colors.last;
    // Compact phones (320 px): slightly tighter, so the text keeps room.
    final compact = AppLayout.isCompact(context);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        // Ink (not Container) so the tap ripple shows over the gradient.
        child: Ink(
          padding: EdgeInsets.all(compact ? 12 : 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: accent.withValues(alpha: 0.22), width: 1.5),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [accent.withValues(alpha: 0.08), Colors.white],
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))],
                ),
                child: AppIcon(icon, color: Colors.white, size: 28),
              ),
              SizedBox(width: compact ? 10 : 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: kTextDark)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontSize: 12.5, color: kTextMuted, height: 1.3)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(999)),
                      child: Text(note, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: accent)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: accent.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: AppIcon(Icons.chevron_right_rounded, color: accent, size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
