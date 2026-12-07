import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/link_google_dialog.dart';
import '../widgets/app_icon.dart';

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
  final _newEmailController = TextEditingController();

  String _error = '';
  String _message = '';
  bool _isSubmitting = false;
  bool _isChecking = false;
  bool _isResending = false;
  bool _isGoogleLoading = false;
  bool _isStarting = false;
  bool _showChangeEmail = false;
  bool _isChangingEmail = false;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthService>();
    // The verify stage shows right after registering, and for visitors who
    // registered before verification became optional (still pending).
    _stage = (auth.userProfile?.userType == UserType.external &&
            (auth.showVisitorVerifyPrompt || auth.userProfile?.registrationStatus == 'pending_email_verification'))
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
    _newEmailController.dispose();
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
      final emailWarning = await context.read<AuthService>().registerExternal(ExternalRegisterData(
            displayName: _displayNameController.text.trim(),
            email: _emailController.text,
            password: _passwordController.text,
          ));
      if (!mounted) return;
      setState(() {
        _stage = _VisitorStage.verification;
        if (emailWarning == null) {
          _message = 'Account created! We\'ve sent you a verification email.';
        } else {
          _error = 'Your account was created, but $emailWarning';
        }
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
      } else if (!silent && context.read<AuthService>().currentUser != null) {
        setState(() => _error = 'Your email is not verified yet. Open the link in the email, then tap '
            '"I\'ve Verified My Email" again. You can also start exploring and verify later.');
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
      if (!mounted) return;
      setState(() => _message = 'A new verification email is on its way.');
    } catch (err) {
      if (mounted) setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _handleStartExploring() async {
    setState(() {
      _error = '';
      _message = '';
      _isStarting = true;
    });
    try {
      // AppRoot shows the dashboard as soon as this finishes.
      await context.read<AuthService>().startExploringUnverified();
    } catch (err) {
      if (mounted) setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  Future<void> _handleChangeEmail() async {
    setState(() {
      _error = '';
      _message = '';
      _isChangingEmail = true;
    });
    try {
      await context.read<AuthService>().changeVisitorEmail(_newEmailController.text);
      if (!mounted) return;
      setState(() {
        _showChangeEmail = false;
        _newEmailController.clear();
      });
    } catch (err) {
      if (mounted) setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isChangingEmail = false);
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

    final auth = context.read<AuthService>();
    try {
      setState(() => _isGoogleLoading = true);
      final result = await auth.signInWithGoogle(fromRegistration: true);
      if (!mounted) return;
      if (result.outcome == GoogleAuthOutcome.needsPasswordToLink) {
        await showLinkGoogleDialog(context, auth, email: result.email);
      } else if (result.outcome == GoogleAuthOutcome.alreadyRegistered) {
        final proceed = await _confirmExistingAccount(result);
        if (proceed) {
          await auth.confirmExistingGoogleAccount();
        } else {
          await auth.cancelExistingGoogleAccount();
        }
      }
      // Otherwise AppRoot shows the dashboard once the new visitor profile
      // is in place.
    } catch (err) {
      if (mounted) setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  /// "This Google account already has a UMSQuest account." Nothing about
  /// the existing account is changed either way.
  Future<bool> _confirmExistingAccount(GoogleAuthResult result) async {
    final typeLabel = result.existingType == UserType.student ? 'UMS Student' : 'Campus Visitor';
    final proceed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        icon: const AppIcon(Icons.account_circle_outlined, color: kBrandGreen, size: 32),
        title: const Text('Account already exists'),
        content: Text(
          'This Google account${result.email != null ? ' (${result.email})' : ''} already has a '
          'UMSQuest account ($typeLabel). Continue to sign in?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kBrandGreen),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    return proceed ?? false;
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
    final email = auth.currentUser?.email ?? _emailController.text.trim();
    final pendingNewEmail = auth.pendingNewEmail;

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
          const SizedBox(height: 16),
          const AuthHeading(
            tag: 'Campus Visitor',
            tagIsBlue: true,
            title: 'Check your email',
            subtitle: 'We sent a verification link to:',
            center: true,
          ),
          const SizedBox(height: 16),

          InfoBox(
            title: email,
            icon: Icons.mark_email_unread_outlined,
            message: 'Open the link in that email to verify your account. You don\'t have to wait: '
                'you can start exploring now and verify later.',
          ),
          if (pendingNewEmail != null)
            InfoBox(
              title: 'Link sent to $pendingNewEmail',
              icon: Icons.alternate_email,
              message: 'Your account switches to this address once you open that link. Until then, '
                  'sign in with $email.',
            ),
          const InfoBox(
            icon: Icons.search,
            message: 'Can\'t find it? Check your Spam or Junk folder. It comes from a '
                'noreply address and can take a few minutes to arrive.',
          ),

          if (_message.isNotEmpty) SuccessText(_message),
          if (_error.isNotEmpty) ErrorText(_error),

          PrimaryButton(label: 'Start Exploring', onPressed: _handleStartExploring, loading: _isStarting),
          const SizedBox(height: 10),
          SecondaryButton(
            label: 'I\'ve Verified My Email',
            icon: Icons.verified_outlined,
            onPressed: () => _checkVerification(),
            loading: _isChecking,
          ),
          const SizedBox(height: 10),
          CooldownBuilder(
            since: auth.verificationEmailSentAt,
            duration: AuthService.verificationEmailCooldown,
            builder: (context, secondsLeft) => SecondaryButton(
              label: secondsLeft > 0 ? 'Resend Email in ${secondsLeft}s' : 'Resend Email',
              icon: Icons.refresh,
              onPressed: secondsLeft > 0 ? null : _handleResend,
              loading: _isResending,
            ),
          ),

          if (_showChangeEmail) ...[
            const SizedBox(height: 18),
            AuthTextField(
              label: 'New email address',
              controller: _newEmailController,
              hint: 'your@email.com',
              keyboardType: TextInputType.emailAddress,
            ),
            SecondaryButton(
              label: 'Send Link to New Email',
              icon: Icons.send_outlined,
              onPressed: _handleChangeEmail,
              loading: _isChangingEmail,
            ),
            SwitchText(text: '', actionLabel: 'Cancel', onPressed: () => setState(() => _showChangeEmail = false)),
          ] else
            SwitchText(
              text: 'Wrong address?',
              actionLabel: 'Use a different email',
              onPressed: () => setState(() {
                _error = '';
                _message = '';
                _showChangeEmail = true;
              }),
            ),

          SwitchText(text: '', actionLabel: 'Back to Sign In', onPressed: _handleBackToSignIn),
        ],
      ),
    );
  }
}
