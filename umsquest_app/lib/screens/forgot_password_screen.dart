import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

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
            AuthHeading(
              title: tr('Reset link sent', 'Pautan tetapan semula dihantar'),
              subtitle: tr('Check your email for a password reset link. Follow the instructions to create a new password.', 'Semak e-mel anda untuk pautan tetapan semula kata laluan. Ikut arahannya untuk mencipta kata laluan baharu.'),
              center: true,
            ),
            const SizedBox(height: 20),
            PrimaryButton(label: tr('Back to Sign In', 'Kembali ke Log Masuk'), onPressed: widget.onBack),
          ],
        ),
      );
    }

    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          BackLink(label: tr('Back to Sign In', 'Kembali ke Log Masuk'), onPressed: widget.onBack),
          AuthHeading(
            title: tr('Reset your password', 'Tetapkan semula kata laluan anda'),
            subtitle: tr('Enter the email address associated with your UMSQuest account '
                'and we\'ll send you a link to reset your password.', 'Masukkan alamat e-mel akaun UMSQuest anda dan kami akan menghantar pautan untuk menetapkan semula kata laluan anda.'),
          ),
          const SizedBox(height: 20),

          AuthTextField(
            label: tr('Email address', 'Alamat e-mel'),
            controller: _emailController,
            hint: tr('Enter your email address', 'Masukkan alamat e-mel anda'),
            keyboardType: TextInputType.emailAddress,
          ),

          if (_error.isNotEmpty) ErrorText(_error),

          PrimaryButton(label: tr('Send Reset Link', 'Hantar Pautan Tetapan Semula'), onPressed: _handleSubmit, loading: _isSubmitting),

          SwitchText(text: '', actionLabel: tr('Back to Sign In', 'Kembali ke Log Masuk'), onPressed: widget.onBack),
        ],
      ),
    );
  }
}
