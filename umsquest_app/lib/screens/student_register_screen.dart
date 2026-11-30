import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';

enum _StudentStage { email, verification, details }

const _faculties = [
  'Faculty of Computing and Informatics',
  'Faculty of Science and Natural Resources',
  'Faculty of Business, Economics and Accountancy',
  'Faculty of Psychology and Education',
  'Faculty of Food Science and Nutrition',
  'Faculty of Engineering',
  'Faculty of Medicine and Health Sciences',
];

class StudentRegisterScreen extends StatefulWidget {
  const StudentRegisterScreen({super.key, required this.onBack, required this.onGoToLogin});

  final VoidCallback onBack;
  final VoidCallback onGoToLogin;

  @override
  State<StudentRegisterScreen> createState() => _StudentRegisterScreenState();
}

class _StudentRegisterScreenState extends State<StudentRegisterScreen> with WidgetsBindingObserver {
  late _StudentStage _stage;
  Timer? _pollTimer;

  final _emailController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _studentIdController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  String? _faculty;

  String _error = '';
  String _message = '';
  bool _isSubmitting = false;
  bool _isResending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final auth = context.read<AuthService>();
    _emailController.text = auth.currentUser?.email ?? '';
    _displayNameController.text = auth.userProfile?.displayName ?? '';
    _studentIdController.text = auth.userProfile?.studentId ?? '';
    _faculty = auth.userProfile?.faculty;

    _stage = _resolveStage(auth);
    if (_stage == _StudentStage.verification) {
      _startPolling();
    }
  }

  _StudentStage _resolveStage(AuthService auth) {
    final verifiedFromFirebase = auth.currentUser?.emailVerified ?? false;
    if (verifiedFromFirebase || auth.userProfile?.registrationStatus == 'pending_details') {
      return _StudentStage.details;
    }
    if (auth.userProfile?.registrationStatus == 'pending_email_verification') {
      return _StudentStage.verification;
    }
    return _StudentStage.email;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _emailController.dispose();
    _displayNameController.dispose();
    _studentIdController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // Mirrors the website's window "focus"/"visibilitychange" listeners:
  // when the user comes back to the app (e.g. after checking their UMS
  // Outlook mailbox in a separate app), check verification immediately
  // instead of waiting for the next timer tick.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _stage == _StudentStage.verification) {
      _checkVerification();
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _checkVerification();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) => _checkVerification());
  }

  Future<void> _checkVerification() async {
    if (!mounted || _stage != _StudentStage.verification) return;

    try {
      final verified = await context.read<AuthService>().refreshStudentVerificationStatus();
      if (verified && mounted) {
        _pollTimer?.cancel();
        setState(() {
          _error = '';
          _message = 'Email verified. Please complete your student details below.';
          _stage = _StudentStage.details;
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _handleEmailSubmit() async {
    setState(() {
      _error = '';
      _message = '';
    });

    final normalizedEmail = _emailController.text.trim().toLowerCase();
    if (!normalizedEmail.endsWith('@iluv.ums.edu.my')) {
      setState(() => _error = 'Please use your UMS student email ending with @iluv.ums.edu.my.');
      return;
    }

    try {
      setState(() => _isSubmitting = true);
      await context.read<AuthService>().registerStudentEmail(normalizedEmail);
      setState(() {
        _emailController.text = normalizedEmail;
        _stage = _StudentStage.verification;
        _message = 'Verification email sent. Check your UMS Outlook inbox.';
      });
      _startPolling();
    } catch (err) {
      setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleResend() async {
    setState(() {
      _error = '';
      _message = '';
    });

    try {
      setState(() => _isResending = true);
      await context.read<AuthService>().resendStudentVerificationEmail();
      setState(() => _message = 'A new verification email has been sent to your UMS Outlook inbox.');
    } catch (err) {
      setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _handleDetailsSubmit() async {
    setState(() {
      _error = '';
      _message = '';
    });

    if (_displayNameController.text.trim().isEmpty) {
      setState(() => _error = 'Please enter your full name.');
      return;
    }
    if (_studentIdController.text.trim().isEmpty) {
      setState(() => _error = 'Please enter your student ID.');
      return;
    }
    if (_faculty == null || _faculty!.isEmpty) {
      setState(() => _error = 'Please select your faculty.');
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
      await context.read<AuthService>().completeStudentRegistration(StudentDetailsData(
            displayName: _displayNameController.text.trim(),
            studentId: _studentIdController.text.trim(),
            faculty: _faculty!,
            password: _passwordController.text,
          ));
      // Once app-level routing (Stage D) is wired up, a successful
      // completion here will automatically show the dashboard.
    } catch (err) {
      setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_stage) {
      case _StudentStage.verification:
        return _buildVerificationStage(context);
      case _StudentStage.details:
        return _buildDetailsStage(context);
      case _StudentStage.email:
        return _buildEmailStage(context);
    }
  }

  Widget _buildEmailStage(BuildContext context) {
    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          BackLink(label: 'Back', onPressed: widget.onBack),
          const AuthHeading(
            tag: 'UMS Student',
            title: 'Verify your UMS email',
            subtitle: 'Enter your official UMS student email to start registration.',
          ),
          const SizedBox(height: 20),

          AuthTextField(
            label: 'UMS student email',
            controller: _emailController,
            hint: 'yourid@iluv.ums.edu.my',
            keyboardType: TextInputType.emailAddress,
          ),

          const InfoBox(icon: Icons.mail_outline, message: 'We will send a verification link to this UMS email.'),

          if (_error.isNotEmpty) ErrorText(_error),

          PrimaryButton(label: 'Continue', onPressed: _handleEmailSubmit, loading: _isSubmitting),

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
          Align(
            alignment: Alignment.centerLeft,
            child: BackLink(label: 'Cancel registration', onPressed: () => context.read<AuthService>().logout()),
          ),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: kBackgroundGreen, borderRadius: BorderRadius.circular(999)),
            child: const Icon(Icons.mail_outline, color: kBrandGreen, size: 30),
          ),
          const SizedBox(height: 16),
          const AuthHeading(
            tag: 'UMS Student',
            title: 'Check your UMS email',
            subtitle: 'We sent a verification link to your UMS student mailbox.',
            center: true,
          ),
          const SizedBox(height: 16),

          InfoBox(
            title: auth.currentUser?.email ?? _emailController.text,
            message: 'Open UMS Outlook and click Verify your email. After it says your email is '
                'verified, return to UMSQuest -- this screen will move on to your details form '
                'automatically.',
          ),

          if (_message.isNotEmpty) SuccessText(_message),
          if (_error.isNotEmpty) ErrorText(_error),

          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 10),
                Text('Waiting for verification...', style: TextStyle(color: kTextMuted, fontWeight: FontWeight.w700)),
              ],
            ),
          ),

          SecondaryButton(
            label: 'Resend verification email',
            icon: Icons.refresh,
            onPressed: _handleResend,
            loading: _isResending,
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsStage(BuildContext context) {
    final auth = context.watch<AuthService>();

    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          BackLink(label: 'Cancel registration', onPressed: () => context.read<AuthService>().logout()),
          AuthHeading(
            tag: 'Email verified',
            title: 'Complete your student account',
            subtitle: auth.currentUser?.email ?? _emailController.text,
          ),
          const SizedBox(height: 16),

          if (_message.isNotEmpty) SuccessText(_message),
          if (_error.isNotEmpty) ErrorText(_error),

          AuthTextField(label: 'Full name', controller: _displayNameController, hint: 'Ahmad Bin Abdullah'),
          AuthTextField(label: 'Student ID', controller: _studentIdController, hint: 'CB22110001'),
          AuthDropdown(
            label: 'Faculty',
            value: _faculty,
            items: _faculties,
            hint: 'Select your faculty',
            onChanged: (value) => setState(() => _faculty = value),
          ),
          AuthTextField(label: 'Password', controller: _passwordController, hint: 'Create a strong password', obscureText: true),
          AuthTextField(label: 'Confirm password', controller: _confirmPasswordController, hint: 'Repeat your password', obscureText: true),

          const SizedBox(height: 6),
          PrimaryButton(
            label: 'Complete Student Registration',
            onPressed: _handleDetailsSubmit,
            loading: _isSubmitting,
          ),
        ],
      ),
    );
  }
}
