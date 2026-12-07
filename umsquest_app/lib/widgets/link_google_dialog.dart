import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import 'auth_widgets.dart';
import 'app_icon.dart';

/// "This email already has a UMSQuest account with a password": asks for
/// that password, then connects Google to the same account. Shown on the
/// sign-in and visitor registration screens after Google sign-in returns
/// GoogleAuthOutcome.needsPasswordToLink.
Future<void> showLinkGoogleDialog(BuildContext context, AuthService auth, {String? email}) async {
  final linked = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LinkGoogleDialog(auth: auth, email: email),
  );
  if (linked != true) await auth.cancelPendingGoogleLink();
}

class _LinkGoogleDialog extends StatefulWidget {
  const _LinkGoogleDialog({required this.auth, this.email});

  final AuthService auth;
  final String? email;

  @override
  State<_LinkGoogleDialog> createState() => _LinkGoogleDialogState();
}

class _LinkGoogleDialogState extends State<_LinkGoogleDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _busy = false;
  String _error = '';

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await widget.auth.linkPendingGoogleWithPassword(
        email: widget.email ?? _emailController.text,
        password: _passwordController.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (mounted) setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.email;

    return AlertDialog(
      scrollable: true,
      icon: const AppIcon(Icons.link_rounded, color: kBrandGreen, size: 32),
      title: const Text('Connect Google to your account'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${email ?? 'This email'} already has a UMSQuest account that signs in with a password. '
              'Enter that password to connect Google to it, so you can use either one. '
              'You keep one account and all your progress.',
              style: const TextStyle(color: kTextMuted, fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 16),
            if (email == null)
              AuthTextField(
                label: 'Email address',
                controller: _emailController,
                hint: 'your@email.com',
                keyboardType: TextInputType.emailAddress,
              ),
            AuthTextField(
              label: 'Password',
              controller: _passwordController,
              hint: 'Your UMSQuest password',
              obscureText: true,
            ),
            if (_error.isNotEmpty) ErrorText(_error),
            const Text(
              'Forgot it? Tap Cancel, then use "Forgot Password?" on the sign-in screen.',
              style: TextStyle(color: kTextMuted, fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: kBrandGreen),
          onPressed: _busy ? null : _connect,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Connect'),
        ),
      ],
    );
  }
}
