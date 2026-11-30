import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';

enum _VisitorStage { form, verification }

class VisitorRegisterScreen extends StatefulWidget {
  const VisitorRegisterScreen({super.key, required this.onBack, required this.onGoToLogin});

  final VoidCallback onBack;
  final VoidCallback onGoToLogin;

  @override
  State<VisitorRegisterScreen> createState() => _VisitorRegisterScreenState();
}

class _VisitorRegisterScreenState extends State<VisitorRegisterScreen> {
  late _VisitorStage _stage;

  final _displayNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String _error = '';
  String _message = '';
  bool _isSubmitting = false;
  bool _isChecking = false;
  bool _isResending = false;
  bool _isGoogleLoading = false;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthService>();
    _stage = (auth.userProfile?.userType == UserType.external &&
            auth.userProfile?.registrationStatus == 'pending_email_verification')
        ? _VisitorStage.verification
        : _VisitorStage.form;

    // If Firebase already says the account is verified by the time this
    // screen is visited (for example, the visitor verified earlier and
    // came back), sync that automatically instead of forcing an extra
    // manual tap.
    if (_stage == _VisitorStage.verification && (auth.currentUser?.emailVerified ?? false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkVerification(silent: true));
    }
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    setState(() {
      _error = '';
      _message = '';
    });

    if (_displayNameController.text.trim().isEmpty) {
      setState(() => _error = 'Please enter your full name.');
      return;
    }
    if (_passwordController.text.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() => _error = 'Password and confirm password do not match.');
      return;
    }

    try {
      setState(() => _isSubmitting = true);
      await context.read<AuthService>().registerExternal(ExternalRegisterData(
            displayName: _displayNameController.text.trim(),
            email: _emailController.text,
            password: _passwordController.text,
          ));
      setState(() {
        _stage = _VisitorStage.verification;
        _message = 'Verification email sent. Check your inbox.';
      });
    } catch (err) {
      setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _checkVerification({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _error = '';
        _message = '';
      });
    }

    try {
      if (!silent) setState(() => _isChecking = true);
      final verified = await context.read<AuthService>().refreshExternalVerificationStatus();
      if (!mounted) return;

      if (verified) {
        setState(() => _message = 'Email verified! Taking you to your dashboard...');
      } else if (!silent) {
        setState(() => _error =
            'Your email is not verified yet. Open the verification email and click the verification link, then try again.');
      }
    } catch (err) {
      if (!silent && mounted) {
        setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (!silent && mounted) setState(() => _isChecking = false);
    }
  }

  Future<void> _handleResend() async {
    setState(() {
      _error = '';
      _message = '';
    });

    try {
      setState(() => _isResending = true);
      await context.read<AuthService>().resendExternalVerificationEmail();
      setState(() => _message = 'A new verification email has been sent to your inbox.');
    } catch (err) {
      setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _handleBackToSignIn() async {
    await context.read<AuthService>().logout();
    widget.onGoToLogin();
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() {
      _error = '';
      _message = '';
    });

    try {
      setState(() => _isGoogleLoading = true);
      await context.read<AuthService>().signInWithGoogle();
      // AppRoot (Stage D) will render the dashboard automatically once
      // registrationStatus is "complete" for this account.
    } catch (err) {
      setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _stage == _VisitorStage.verification ? _buildVerificationStage(context) : _buildFormStage(context);
  }

  Widget _buildFormStage(BuildContext context) {
    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          BackLink(label: 'Back', onPressed: widget.onBack),
          const AuthHeading(
            tag: 'Campus Visitor',
            tagIsBlue: true,
            title: 'Visitor Registration',
            subtitle: 'Create your campus visitor account.',
          ),
          const SizedBox(height: 20),

          GoogleSignInButton(onPressed: _handleGoogleSignIn, loading: _isGoogleLoading),
          const AuthDivider('or register with email'),

          if (_error.isNotEmpty) ErrorText(_error),

          AuthTextField(label: 'Full name', controller: _displayNameController, hint: 'Your full name'),
          AuthTextField(label: 'Email address', controller: _emailController, hint: 'your@email.com', keyboardType: TextInputType.emailAddress),
          AuthTextField(label: 'Password', controller: _passwordController, hint: 'Create a strong password', obscureText: true),
          AuthTextField(label: 'Confirm password', controller: _confirmPasswordController, hint: 'Repeat your password', obscureText: true),

          PrimaryButton(label: 'Create Visitor Account', onPressed: _handleSubmit, loading: _isSubmitting),

          SwitchText(text: 'Already have an account?', actionLabel: 'Sign in', onPressed: widget.onGoToLogin),
        ],
      ),
    );
  }

  Widget _buildVerificationStage(BuildContext context) {
    final auth = context.watch<AuthService>();

    return AuthScaffold(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: kBackgroundGreen, borderRadius: BorderRadius.circular(999)),
            child: const Icon(Icons.mail_outline, color: kBrandGreen, size: 30),
          ),
          const SizedBox(height: 16),
          const AuthHeading(
            tag: 'Campus Visitor',
            tagIsBlue: true,
            title: 'Verify your email',
            subtitle: 'We\'ve sent a verification link to your email address.',
            center: true,
          ),
          const SizedBox(height: 16),

          InfoBox(
            title: auth.currentUser?.email ?? _emailController.text,
            message: 'Please check your inbox and click the verification link. Once you\'ve verified '
                'your email, return to UMSQuest to continue.',
          ),

          if (_message.isNotEmpty) SuccessText(_message),
          if (_error.isNotEmpty) ErrorText(_error),

          PrimaryButton(
            label: 'I\'ve Verified My Email',
            onPressed: () => _checkVerification(),
            loading: _isChecking,
          ),
          const SizedBox(height: 10),
          SecondaryButton(
            label: 'Resend Verification Email',
            icon: Icons.refresh,
            onPressed: _handleResend,
            loading: _isResending,
          ),

          SwitchText(text: '', actionLabel: 'Back to Sign In', onPressed: _handleBackToSignIn),
        ],
      ),
    );
  }
}
