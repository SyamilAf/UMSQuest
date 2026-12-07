import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/app_icon.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  String _error = '';
  bool _isSubmitting = false;
  bool _sent = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    setState(() => _error = '');

    try {
      setState(() => _isSubmitting = true);
      await context.read<AuthService>().resetPassword(_emailController.text.trim());
      setState(() => _sent = true);
    } catch (err) {
      setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return AuthScaffold(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: kBackgroundGreen, borderRadius: BorderRadius.circular(999)),
              child: const AppIcon(Icons.mail_outline, color: kBrandGreen, size: 30),
            ),
            const SizedBox(height: 18),
            const AuthHeading(
              title: 'Reset link sent',
              subtitle: 'Check your email for a password reset link. Follow the instructions to create a new password.',
              center: true,
            ),
            const SizedBox(height: 20),
            PrimaryButton(label: 'Back to Sign In', onPressed: widget.onBack),
          ],
        ),
      );
    }

    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          BackLink(label: 'Back to Sign In', onPressed: widget.onBack),
          const AuthHeading(
            title: 'Reset your password',
            subtitle: 'Enter the email address associated with your UMSQuest account '
                'and we\'ll send you a link to reset your password.',
          ),
          const SizedBox(height: 20),

          AuthTextField(
            label: 'Email address',
            controller: _emailController,
            hint: 'Enter your email address',
            keyboardType: TextInputType.emailAddress,
          ),

          if (_error.isNotEmpty) ErrorText(_error),

          PrimaryButton(label: 'Send Reset Link', onPressed: _handleSubmit, loading: _isSubmitting),

          SwitchText(text: '', actionLabel: 'Back to Sign In', onPressed: widget.onBack),
        ],
      ),
    );
  }
}
