import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'app_layout.dart';
import 'campus_scene.dart';
import '../theme/game_haptics.dart';
import '../theme/game_motion.dart';
import 'app_icon.dart';
import '../screens/legal_screen.dart';
import '../services/app_status_service.dart' show LegalKind;
import '../models/localized_text.dart';

/// Shared visual building blocks for the auth screens, so
/// login/register/verification/forgot-password all look consistent without
/// repeating styling code five times over. Mirrors the website's
/// styles.css classes (.auth-card, .tag, .info-box, etc.) as Flutter
/// widgets instead of CSS.
const kBrandGreen = Color(0xFF127C58);
const kBackgroundGreen = Color(0xFFF1FAF5);
const kTextDark = Color(0xFF10231D);
const kTextMuted = Color(0xFF4B5F58);

/// The layout every sign-in and registration screen shares: the animated
/// campus scene behind, the UMSQuest badge at the top, and the screen's
/// content on a white card in the lower part of the screen. Long forms
/// scroll over the scene; the scene itself stays still behind them (also
/// when the keyboard opens).
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.child});

  final Widget child;

  /// Where the campus buildings stand, as a fraction of the screen height.
  static const sceneHorizon = 0.27;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final safeTop = MediaQuery.paddingOf(context).top;
    // Keep the landmarks visible above the card when the screen opens.
    final minGap = math.max(12.0, screen.height * sceneHorizon + 6 - safeTop - 12 - AuthBrandHeader.height);

    return Stack(
      children: [
        const Positioned.fill(child: CampusScene(horizon: sceneHorizon)),
        Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                // 16 at the sides (12 on compact phones such as the 320 px
                // iPhone SE), so the card keeps room for its text.
                padding: EdgeInsets.fromLTRB(
                  AppLayout.pagePadding(context),
                  12,
                  AppLayout.pagePadding(context),
                  20,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: math.max(0.0, constraints.maxHeight - 32)),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        const AuthBrandHeader(),
                        SizedBox(height: minGap),
                        const Spacer(),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: _AuthCard(child: child),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The UMSQuest badge and name shown over the sky on every auth screen.
class AuthBrandHeader extends StatelessWidget {
  const AuthBrandHeader({super.key});

  static const height = 52.0;

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: height,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          UmsQuestLogo(size: 30),
          SizedBox(width: 4),
          UmsQuestWordmark(fontSize: 26),
        ],
      ),
    );
  }
}

/// The white card with a green-to-gold strip along the top.
class _AuthCard extends StatelessWidget {
  const _AuthCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // A little less side padding inside the card on compact phones.
    final side = AppLayout.isCompact(context) ? 18.0 : 22.0;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(color: const Color(0xFF0B3D2C).withValues(alpha: 0.22), blurRadius: 30, offset: const Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(27),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 5,
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF16946A), Color(0xFF2BB47F), Color(0xFFF2C14E)]),
              ),
            ),
            Padding(padding: EdgeInsets.fromLTRB(side, 18, side, 18), child: child),
          ],
        ),
      ),
    );
  }
}

/// A small rounded label, e.g. "Welcome back", "UMS Student".
class AuthTag extends StatelessWidget {
  const AuthTag(this.text, {super.key, this.blue = false});

  final String text;
  final bool blue;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: blue ? const Color(0xFFE0EAFE) : const Color(0xFFE3F6ED),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(Icons.auto_awesome_rounded, size: 13, color: blue ? const Color(0xFF2452D9) : kBrandGreen),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: blue ? const Color(0xFF2452D9) : kBrandGreen,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Title + subtitle heading block used at the top of most screens.
class AuthHeading extends StatelessWidget {
  const AuthHeading({
    super.key,
    this.tag,
    this.tagIsBlue = false,
    required this.title,
    required this.subtitle,
    this.center = false,
  });

  final String? tag;
  final bool tagIsBlue;
  final String title;
  final String subtitle;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (tag != null) ...[
          AuthTag(tag!, blue: tagIsBlue),
          const SizedBox(height: 10),
        ],
        Text(
          title,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: kTextDark, height: 1.2),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: const TextStyle(fontSize: 14, color: kTextMuted, height: 1.4),
        ),
      ],
    );
  }
}

class AuthTextField extends StatefulWidget {
  const AuthTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.obscureText = false,
    this.keyboardType,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool obscureText;
  final TextInputType? keyboardType;

  @override
  State<AuthTextField> createState() => _AuthTextFieldState();
}

class _AuthTextFieldState extends State<AuthTextField> {
  late bool _hidden = widget.obscureText;

  /// A leading icon that matches what the field asks for.
  IconData? get _icon {
    final label = widget.label.toLowerCase();
    if (widget.obscureText) return Icons.lock_outline_rounded;
    // English or Malay labels ("E-mel", "Nama penuh", "No. Matrik").
    if (widget.keyboardType == TextInputType.emailAddress || label.contains('email') || label.contains('e-mel')) {
      return Icons.alternate_email_rounded;
    }
    if (label.contains('name') || label.contains('nama')) return Icons.person_outline_rounded;
    if (label.contains('id') || label.contains('matrik')) return Icons.badge_outlined;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final icon = _icon;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: kTextDark)),
          const SizedBox(height: 6),
          TextField(
            controller: widget.controller,
            obscureText: _hidden,
            keyboardType: widget.keyboardType,
            decoration: InputDecoration(
              hintText: widget.hint,
              filled: true,
              fillColor: kBackgroundGreen,
              prefixIcon: icon == null ? null : AppIcon(icon, size: 20, color: kTextMuted),
              suffixIcon: widget.obscureText
                  ? IconButton(
                      tooltip: _hidden ? tr('Show password', 'Tunjukkan kata laluan') : tr('Hide password', 'Sembunyikan kata laluan'),
                      icon: AppIcon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20, color: kTextMuted),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: kBrandGreen, width: 1.6),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A labeled dropdown, styled the same as AuthTextField -- used for Faculty.
class AuthDropdown extends StatelessWidget {
  const AuthDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint,
    this.itemLabel,
  });

  final String label;
  final String? value;
  final List<String> items;
  final ValueChanged<String?> onChanged;
  final String? hint;

  /// The text shown for an item (the item itself when null).
  final String Function(String item)? itemLabel;

  String _shown(String item) => itemLabel?.call(item) ?? item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: kTextDark)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: kBackgroundGreen,
              borderRadius: BorderRadius.circular(14),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: value,
                hint: Text(hint ?? tr('Select', 'Pilih'), maxLines: 1, overflow: TextOverflow.ellipsis),
                isExpanded: true,
                // Long names (e.g. "Faculty of Business, Economics and
                // Accountancy") take one line with "..." in the field, and
                // wrap in the open list instead of overflowing it.
                itemHeight: null,
                selectedItemBuilder: (context) => items
                    .map((item) => Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(_shown(item), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                items: items
                    .map((item) => DropdownMenuItem(
                          value: item,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(_shown(item)),
                          ),
                        ))
                    .toList(),
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The main action button on the sign-in and sign-up screens: the same
/// pressed-edge game button as GameButton (lib/widgets/game_button.dart),
/// with the same timing, haptic and reduce-motion behaviour. It stays on
/// the standard UMSQuest green and a light surface because these screens
/// are always light and come before any App Theme reward; in-game screens
/// use GameButton.
class PrimaryButton extends StatefulWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = !widget.loading && widget.onPressed != null;
    final depth = _down ? 1.0 : 4.0;
    final radius = BorderRadius.circular(16);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: AnimatedContainer(
        duration: GameMotion.of(context, GameMotion.press),
        curve: GameMotion.arrive,
        width: double.infinity,
        transform: Matrix4.translationValues(0, 4 - depth, 0),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: enabled ? const [Color(0xFF24AC7A), kBrandGreen] : const [Color(0xFF86C4AC), Color(0xFF74B39B)],
          ),
          boxShadow: [
            BoxShadow(color: const Color(0xFF0B5A3E), offset: Offset(0, depth), blurRadius: 0),
            BoxShadow(color: kBrandGreen.withValues(alpha: 0.25), offset: Offset(0, depth + 6), blurRadius: 14),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled
                ? () {
                    GameHaptics.press();
                    widget.onPressed!();
                  }
                : null,
            onHighlightChanged: (value) => setState(() => _down = value),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Center(
                child: widget.loading
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 0.3),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Continue with Google" button. Deliberately simple (text + a generic
/// account icon) rather than a hand-transcribed multi-color Google logo --
/// recreating that logo's bezier curves by hand without being able to
/// preview the result is more risk than it's worth for a cosmetic detail.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, required this.onPressed, this.loading = false});

  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: loading ? null : onPressed,
        icon: loading
            ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const AppIcon(Icons.account_circle_outlined, size: 20, color: kTextDark),
        label: Text(
          loading ? tr('Connecting to Google...', 'Menyambung ke Google...') : tr('Continue with Google', 'Teruskan dengan Google'),
          style: const TextStyle(color: kTextDark, fontWeight: FontWeight.w800),
        ),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFD5E6DD), width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}

/// A plain "or ..." divider line, matching the website's .auth-divider.
class AuthDivider extends StatelessWidget {
  const AuthDivider(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          Expanded(child: Divider(color: Colors.grey.shade300)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(label, style: TextStyle(color: Colors.grey.shade500, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
          Expanded(child: Divider(color: Colors.grey.shade300)),
        ],
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: loading ? null : onPressed,
        icon: loading
            ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : AppIcon(icon, size: 18, color: kBrandGreen),
        label: Text(label, style: const TextStyle(color: kBrandGreen, fontWeight: FontWeight.w800)),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          backgroundColor: Colors.white,
          side: const BorderSide(color: kBrandGreen, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}

class BackLink extends StatelessWidget {
  const BackLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextButton.icon(
        onPressed: onPressed,
        icon: const AppIcon(Icons.arrow_back, size: 18, color: kTextMuted),
        label: Text(label, style: const TextStyle(color: kTextMuted, fontWeight: FontWeight.w700)),
        style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
      ),
    );
  }
}

class InfoBox extends StatelessWidget {
  const InfoBox({super.key, this.title, required this.message, this.icon});

  final String? title;
  final String message;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kBackgroundGreen,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            AppIcon(icon, size: 20, color: kBrandGreen),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(title!, style: const TextStyle(fontWeight: FontWeight.w800, color: kTextDark)),
                if (title != null) const SizedBox(height: 4),
                Text(message, style: const TextStyle(color: kTextMuted, fontSize: 13, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ErrorText extends StatelessWidget {
  const ErrorText(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Text(message, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 13)),
    );
  }
}

class SuccessText extends StatelessWidget {
  const SuccessText(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Text(message, style: const TextStyle(color: kBrandGreen, fontSize: 13, fontWeight: FontWeight.w700)),
    );
  }
}

/// "By continuing you agree to the Terms of Service and Privacy Policy",
/// with both names opening the page in the app. Under the sign-up buttons
/// and Play as Guest: the Terms say that creating an account or playing as
/// a guest means agreeing to them.
class LegalAgreementNote extends StatefulWidget {
  const LegalAgreementNote({super.key});

  @override
  State<LegalAgreementNote> createState() => _LegalAgreementNoteState();
}

class _LegalAgreementNoteState extends State<LegalAgreementNote> {
  late final TapGestureRecognizer _terms = TapGestureRecognizer()..onTap = () => _open(LegalKind.terms);
  late final TapGestureRecognizer _privacy = TapGestureRecognizer()..onTap = () => _open(LegalKind.privacy);

  void _open(LegalKind kind) {
    GameHaptics.select();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => LegalScreen(kind: kind)));
  }

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const link = TextStyle(color: kBrandGreen, fontWeight: FontWeight.w800, decoration: TextDecoration.underline, decorationColor: kBrandGreen);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text.rich(
        TextSpan(
          style: const TextStyle(color: kTextMuted, fontSize: 12.5, height: 1.5),
          children: [
            TextSpan(text: tr('By continuing you agree to the ', 'Dengan meneruskan, anda bersetuju dengan ')),
            TextSpan(text: tr('Terms of Service', 'Terma Perkhidmatan'), style: link, recognizer: _terms),
            TextSpan(text: tr(' and ', ' dan ')),
            TextSpan(text: tr('Privacy Policy', 'Dasar Privasi'), style: link, recognizer: _privacy),
            const TextSpan(text: '.'),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class SwitchText extends StatelessWidget {
  const SwitchText({super.key, required this.text, required this.actionLabel, required this.onPressed});

  final String text;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Center(
        // Centre the prompt and the button on the same line. The button is
        // taller than the text, so without this the text sat higher than it.
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (text.isNotEmpty) Text(text, style: const TextStyle(color: kTextMuted, fontSize: 13)),
            TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              child: Text(actionLabel, style: const TextStyle(color: kBrandGreen, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rebuilds once a second while a cooldown (for example "Resend email")
/// is running, passing how many seconds are left (0 when it's over).
class CooldownBuilder extends StatefulWidget {
  const CooldownBuilder({super.key, required this.since, required this.duration, required this.builder});

  /// When the cooldown started; null means no cooldown.
  final DateTime? since;
  final Duration duration;
  final Widget Function(BuildContext context, int secondsLeft) builder;

  @override
  State<CooldownBuilder> createState() => _CooldownBuilderState();
}

class _CooldownBuilderState extends State<CooldownBuilder> {
  Timer? _timer;

  int get _secondsLeft {
    final since = widget.since;
    if (since == null) return 0;
    final left = widget.duration - DateTime.now().difference(since);
    return left.isNegative ? 0 : left.inSeconds + 1;
  }

  void _syncTimer() {
    if (_secondsLeft > 0) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {});
        if (_secondsLeft == 0) {
          _timer?.cancel();
          _timer = null;
        }
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(CooldownBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.since != widget.since) _syncTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _secondsLeft);
}
