import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/link_google_dialog.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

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
      setState(() => _error = tr('Please enter your full name.', 'Sila masukkan nama penuh anda.'));
      return;
    }
    if (_passwordController.text.length < 6) {
      setState(() => _error = tr('Password must be at least 6 characters.', 'Kata laluan mestilah sekurang-kurangnya 6 aksara.'));
      return;
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() => _error = tr('Password and confirm password do not match.', 'Kata laluan dan pengesahan kata laluan tidak sepadan.'));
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
          _message = tr('Account created! We\'ve sent you a verification email.', 'Akaun telah dibuat! Kami telah menghantar e-mel pengesahan kepada anda.');
        } else {
          _error = tr('Your account was created, but $emailWarning', 'Akaun anda telah dibuat, tetapi $emailWarning');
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
        setState(() => _message = tr('Email verified! Taking you to your dashboard...', 'E-mel disahkan! Membawa anda ke halaman utama...'));
      } else if (!silent && context.read<AuthService>().currentUser != null) {
        setState(() => _error = tr('Your email is not verified yet. Open the link in the email, then tap '
            '"I\'ve Verified My Email" again. You can also start exploring and verify later.', 'E-mel anda belum disahkan. Buka pautan dalam e-mel itu, kemudian ketik "Saya Sudah Sahkan E-mel" sekali lagi. Anda juga boleh mula meneroka dan mengesahkannya kemudian.'));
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
      setState(() => _message = tr('A new verification email is on its way.', 'E-mel pengesahan baharu sedang dihantar.'));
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
    final typeLabel = result.existingType == UserType.student ? tr('UMS Student', 'Pelajar UMS') : tr('Campus Visitor', 'Pelawat Kampus');
    final proceed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        icon: const AppIcon(Icons.account_circle_outlined, color: kBrandGreen, size: 32),
        title: Text(tr('Account already exists', 'Akaun sudah wujud')),
        content: Text(
          tr(
            'This Google account${result.email != null ? ' (${result.email})' : ''} already has a '
                'UMSQuest account ($typeLabel). Continue to sign in?',
            'Akaun Google ini${result.email != null ? ' (${result.email})' : ''} sudah mempunyai '
                'akaun UMSQuest ($typeLabel). Teruskan untuk log masuk?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kBrandGreen),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(tr('Continue', 'Teruskan')),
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
          BackLink(label: tr('Back', 'Kembali'), onPressed: widget.onBack),
          AuthHeading(
            tag: tr('Campus Visitor', 'Pelawat Kampus'),
            tagIsBlue: true,
            title: tr('Visitor Registration', 'Pendaftaran Pelawat'),
            subtitle: tr('Create your campus visitor account.', 'Buat akaun pelawat kampus anda.'),
          ),
          const SizedBox(height: 20),

          GoogleSignInButton(onPressed: _handleGoogleSignIn, loading: _isGoogleLoading),
          AuthDivider(tr('or register with email', 'atau daftar dengan e-mel')),

          if (_error.isNotEmpty) ErrorText(_error),

          AuthTextField(label: tr('Full name', 'Nama penuh'), controller: _displayNameController, hint: tr('Your full name', 'Nama penuh anda')),
          AuthTextField(label: tr('Email address', 'Alamat e-mel'), controller: _emailController, hint: 'your@email.com', keyboardType: TextInputType.emailAddress),
          AuthTextField(label: tr('Password', 'Kata laluan'), controller: _passwordController, hint: tr('Create a strong password', 'Cipta kata laluan yang kukuh'), obscureText: true),
          AuthTextField(label: tr('Confirm password', 'Sahkan kata laluan'), controller: _confirmPasswordController, hint: tr('Repeat your password', 'Ulang kata laluan anda'), obscureText: true),

          PrimaryButton(label: tr('Create Visitor Account', 'Buat Akaun Pelawat'), onPressed: _handleSubmit, loading: _isSubmitting),
          const LegalAgreementNote(),

          SwitchText(text: tr('Already have an account?', 'Sudah mempunyai akaun?'), actionLabel: tr('Sign in', 'Log masuk'), onPressed: widget.onGoToLogin),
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
          AuthHeading(
            tag: tr('Campus Visitor', 'Pelawat Kampus'),
            tagIsBlue: true,
            title: tr('Check your email', 'Semak e-mel anda'),
            subtitle: tr('We sent a verification link to:', 'Kami telah menghantar pautan pengesahan ke:'),
            center: true,
          ),
          const SizedBox(height: 16),

          InfoBox(
            title: email,
            icon: Icons.mark_email_unread_outlined,
            message: tr('Open the link in that email to verify your account. You don\'t have to wait: '
                'you can start exploring now and verify later.', 'Buka pautan dalam e-mel itu untuk mengesahkan akaun anda. Anda tidak perlu menunggu: anda boleh mula meneroka sekarang dan mengesahkannya kemudian.'),
          ),
          if (pendingNewEmail != null)
            InfoBox(
              title: tr('Link sent to $pendingNewEmail', 'Pautan dihantar ke $pendingNewEmail'),
              icon: Icons.alternate_email,
              message: tr('Your account switches to this address once you open that link. Until then, '
                  'sign in with $email.', 'Akaun anda akan bertukar kepada alamat ini sebaik sahaja anda membuka pautan itu. Sehingga itu, log masuk dengan $email.'),
            ),
          InfoBox(
            icon: Icons.search,
            message: tr('Can\'t find it? Check your Spam or Junk folder. It comes from a '
                'noreply address and can take a few minutes to arrive.', 'Tidak menjumpainya? Semak folder Spam atau Junk anda. E-mel ini datang daripada alamat noreply dan mungkin mengambil masa beberapa minit untuk sampai.'),
          ),

          if (_message.isNotEmpty) SuccessText(_message),
          if (_error.isNotEmpty) ErrorText(_error),

          PrimaryButton(label: tr('Start Exploring', 'Mula Meneroka'), onPressed: _handleStartExploring, loading: _isStarting),
          const SizedBox(height: 10),
          SecondaryButton(
            label: tr('I\'ve Verified My Email', 'Saya Sudah Sahkan E-mel'),
            icon: Icons.verified_outlined,
            onPressed: () => _checkVerification(),
            loading: _isChecking,
          ),
          const SizedBox(height: 10),
          CooldownBuilder(
            since: auth.verificationEmailSentAt,
            duration: AuthService.verificationEmailCooldown,
            builder: (context, secondsLeft) => SecondaryButton(
              label: secondsLeft > 0 ? tr('Resend Email in ${secondsLeft}s', 'Hantar Semula E-mel dalam ${secondsLeft}s') : tr('Resend Email', 'Hantar Semula E-mel'),
              icon: Icons.refresh,
              onPressed: secondsLeft > 0 ? null : _handleResend,
              loading: _isResending,
            ),
          ),

          if (_showChangeEmail) ...[
            const SizedBox(height: 18),
            AuthTextField(
              label: tr('New email address', 'Alamat e-mel baharu'),
              controller: _newEmailController,
              hint: 'your@email.com',
              keyboardType: TextInputType.emailAddress,
            ),
            SecondaryButton(
              label: tr('Send Link to New Email', 'Hantar Pautan ke E-mel Baharu'),
              icon: Icons.send_outlined,
              onPressed: _handleChangeEmail,
              loading: _isChangingEmail,
            ),
            SwitchText(text: '', actionLabel: tr('Cancel', 'Batal'), onPressed: () => setState(() => _showChangeEmail = false)),
          ] else
            SwitchText(
              text: tr('Wrong address?', 'Alamat salah?'),
              actionLabel: tr('Use a different email', 'Guna e-mel lain'),
              onPressed: () => setState(() {
                _error = '';
                _message = '';
                _showChangeEmail = true;
              }),
            ),

          SwitchText(text: '', actionLabel: tr('Back to Sign In', 'Kembali ke Log Masuk'), onPressed: _handleBackToSignIn),
        ],
      ),
    );
  }
}
