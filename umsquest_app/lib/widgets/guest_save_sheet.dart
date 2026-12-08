import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_service.dart';
import 'auth_widgets.dart';
import 'link_google_dialog.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

/// "Save your progress" for guests: links Google or email/password to the
/// guest account (same uid, nothing lost). Opened from the first-quest
/// prompt, Profile, locked certificate rewards, the leaderboard and the
/// guest sign-out warning.
Future<void> showGuestSaveSheet(BuildContext context) async {
  final auth = context.read<AuthService>();
  if (!auth.isGuest) return;

  final result = await showModalBottomSheet<GuestSaveResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _GuestSaveSheet(auth: auth),
  );
  if (result == null || !context.mounted) return;

  if (result.outcome == GuestSaveOutcome.alreadyExists) {
    await _offerSwitchToExisting(context, auth, result);
  }
}

/// That Google account or email already has a UMSQuest account. Guest
/// progress can't be merged into it, so the player chooses.
Future<void> _offerSwitchToExisting(BuildContext context, AuthService auth, GuestSaveResult result) async {
  final what = result.email ?? (result.viaGoogle ? tr('This Google account', 'Akaun Google ini') : tr('This email', 'E-mel ini'));
  final switchNow = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      icon: const AppIcon(Icons.account_circle_outlined, color: kBrandGreen, size: 32),
      title: Text(tr('Account already exists', 'Akaun sudah wujud')),
      content: Text(
        tr(
          '$what already has a UMSQuest account, so your guest progress can\'t be saved to it '
              '(two accounts can\'t be merged).\n\nYou can keep playing as a guest and save with a different '
              'Google account or email, or sign in to that account. If you sign in, your guest progress stays '
              'behind.',
          '$what sudah mempunyai akaun UMSQuest, jadi kemajuan tetamu anda tidak dapat disimpan ke akaun itu '
              '(dua akaun tidak boleh digabungkan).\n\nAnda boleh terus bermain sebagai tetamu dan menyimpannya dengan '
              'akaun Google atau e-mel lain, atau log masuk ke akaun itu. Jika anda log masuk, kemajuan tetamu anda '
              'akan ditinggalkan.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(tr('Keep playing as guest', 'Terus bermain sebagai tetamu'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: kBrandGreen),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(tr('Sign in to that account', 'Log masuk ke akaun itu')),
        ),
      ],
    ),
  );
  if (switchNow != true) {
    auth.clearGuestConflict();
    return;
  }
  if (!context.mounted) return;

  // AppRoot sits at the bottom of the navigation stack: go back to it so
  // the sign-in result (dashboard, setup, sign-in screen) is what shows.
  final navigator = Navigator.of(context, rootNavigator: true);
  final rootContext = navigator.context;
  final messenger = ScaffoldMessenger.of(rootContext);
  navigator.popUntil((route) => route.isFirst);

  try {
    final googleResult = await auth.switchFromGuestToExistingAccount(google: result.viaGoogle);
    if (googleResult?.outcome == GoogleAuthOutcome.needsPasswordToLink && rootContext.mounted) {
      await showLinkGoogleDialog(rootContext, auth, email: googleResult!.email);
    }
  } catch (err) {
    messenger.showSnackBar(SnackBar(content: Text(err.toString().replaceFirst('Exception: ', ''))));
  }
}

/// Once per guest, after their first completed quest: suggest saving.
Future<void> maybePromptGuestSave(BuildContext context, {required int questsCompleted}) async {
  final auth = context.read<AuthService>();
  final uid = auth.currentUser?.uid;
  if (!auth.isGuest || uid == null || questsCompleted < 1) return;

  final key = 'guestSavePrompted_$uid';
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(key) ?? false) return;
    await prefs.setBool(key, true);
  } catch (_) {
    return; // Never nag if the flag can't be stored.
  }
  if (!context.mounted) return;

  final save = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      icon: const AppIcon(Icons.emoji_events_outlined, color: kBrandGreen, size: 32),
      title: Text(tr('Nice work, explorer!', 'Syabas, penjelajah!')),
      content: Text(
        tr(
          'You completed your first quest. Save your progress with Google or an email so your points and badges '
              'are kept, you can appear on the leaderboard, and claim certificates.\n\nGuest progress lives only on '
              'this device or browser.',
          'Anda telah menyelesaikan misi pertama anda. Simpan kemajuan anda dengan Google atau e-mel supaya mata dan '
              'lencana anda kekal, anda boleh muncul dalam carta kedudukan dan menuntut sijil.\n\nKemajuan tetamu hanya '
              'disimpan pada peranti atau pelayar ini.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(tr('Later', 'Nanti'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: kBrandGreen),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(tr('Save my progress', 'Simpan kemajuan saya')),
        ),
      ],
    ),
  );
  if (save == true && context.mounted) await showGuestSaveSheet(context);
}

class _GuestSaveSheet extends StatefulWidget {
  const _GuestSaveSheet({required this.auth});

  final AuthService auth;

  @override
  State<_GuestSaveSheet> createState() => _GuestSaveSheetState();
}

class _GuestSaveSheetState extends State<_GuestSaveSheet> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _googleBusy = false;
  bool _emailBusy = false;
  String _error = '';

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _run(Future<GuestSaveResult> Function() action, {required bool google}) async {
    setState(() {
      _error = '';
      if (google) {
        _googleBusy = true;
      } else {
        _emailBusy = true;
      }
    });
    try {
      final result = await action();
      if (!mounted) return;
      if (result.outcome != GuestSaveOutcome.cancelled) Navigator.of(context).pop(result);
    } catch (err) {
      if (mounted) setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _googleBusy = false;
          _emailBusy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _googleBusy || _emailBusy;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(22, 14, 22, 24 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(999)),
              ),
            ),
            const SizedBox(height: 16),
            AuthHeading(
              tag: tr('Guest', 'Tetamu'),
              tagIsBlue: true,
              title: tr('Save your progress', 'Simpan kemajuan anda'),
              subtitle: tr('Keep your points, badges and photos, appear on the leaderboard and unlock certificates. '
                  'Nothing you have earned is lost.', 'Simpan mata, lencana dan foto anda, muncul dalam carta kedudukan dan buka sijil. Tiada apa yang telah anda peroleh akan hilang.'),
            ),
            const SizedBox(height: 18),
            if (_error.isNotEmpty) ErrorText(_error),
            GoogleSignInButton(
              onPressed: busy ? null : () => _run(widget.auth.saveGuestWithGoogle, google: true),
              loading: _googleBusy,
            ),
            AuthDivider(tr('or use email', 'atau guna e-mel')),
            AuthTextField(label: tr('Full name', 'Nama penuh'), controller: _nameController, hint: tr('Your full name', 'Nama penuh anda')),
            AuthTextField(
              label: tr('Email address', 'Alamat e-mel'),
              controller: _emailController,
              hint: 'your@email.com',
              keyboardType: TextInputType.emailAddress,
            ),
            AuthTextField(
              label: tr('Password', 'Kata laluan'),
              controller: _passwordController,
              hint: tr('Create a strong password', 'Cipta kata laluan yang kukuh'),
              obscureText: true,
            ),
            PrimaryButton(
              label: tr('Save with Email', 'Simpan dengan E-mel'),
              onPressed: busy
                  ? null
                  : () => _run(
                        () => widget.auth.saveGuestWithEmail(
                          displayName: _nameController.text,
                          email: _emailController.text,
                          password: _passwordController.text,
                        ),
                        google: false,
                      ),
              loading: _emailBusy,
            ),
          ],
        ),
      ),
    );
  }
}
