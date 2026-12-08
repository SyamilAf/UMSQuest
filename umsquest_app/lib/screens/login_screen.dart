import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/link_google_dialog.dart';
import '../models/localized_text.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.onGoToRegister,
    required this.onForgotPassword,
  });

  final VoidCallback onGoToRegister;
  final VoidCallback onForgotPassword;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  String _error = '';
  bool _isSubmitting = false;
  bool _isGoogleLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    setState(() => _error = '');

    try {
      setState(() => _isSubmitting = true);
      await context.read<AuthService>().login(_emailController.text, _passwordController.text);
      // Once app-level routing (Stage D) is wired up, a successful login
      // here will automatically show the dashboard -- nothing to navigate
      // to manually from this screen.
    } catch (err) {
      setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() => _error = '');

    final auth = context.read<AuthService>();
    try {
      setState(() => _isGoogleLoading = true);
      final result = await auth.signInWithGoogle();
      if (!mounted) return;
      if (result.outcome == GoogleAuthOutcome.needsPasswordToLink) {
        await showLinkGoogleDialog(context, auth, email: result.email);
      }
    } catch (err) {
      if (mounted) setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = context.watch<AuthService>().authNotice;

    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AuthHeading(
            tag: tr('Welcome back', 'Selamat kembali'),
            title: tr('Sign in to UMSQuest', 'Log masuk ke UMSQuest'),
            subtitle: tr('Use your registered email and password.', 'Gunakan e-mel dan kata laluan berdaftar anda.'),
          ),
          const SizedBox(height: 20),

          if (notice != null) InfoBox(icon: Icons.info_outline, message: notice),

          GoogleSignInButton(onPressed: _handleGoogleSignIn, loading: _isGoogleLoading),
          AuthDivider(tr('or sign in with email', 'atau log masuk dengan e-mel')),

          AuthTextField(
            label: tr('Email', 'E-mel'),
            controller: _emailController,
            hint: 'example@email.com',
            keyboardType: TextInputType.emailAddress,
          ),
          AuthTextField(
            label: tr('Password', 'Kata laluan'),
            controller: _passwordController,
            hint: tr('Enter your password', 'Masukkan kata laluan anda'),
            obscureText: true,
          ),

          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: widget.onForgotPassword,
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0)),
              child: Text(tr('Forgot Password?', 'Lupa Kata Laluan?'), style: TextStyle(color: kBrandGreen, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ),
          const SizedBox(height: 14),

          if (_error.isNotEmpty) ErrorText(_error),

          PrimaryButton(label: tr('Sign In', 'Log Masuk'), onPressed: _handleSubmit, loading: _isSubmitting),

          SwitchText(text: tr('New to UMSQuest?', 'Baharu di UMSQuest?'), actionLabel: tr('Create account', 'Buat akaun'), onPressed: widget.onGoToRegister),
        ],
      ),
    );
  }
}
