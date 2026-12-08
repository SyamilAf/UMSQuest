import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/ums_faculties.dart';
import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

enum _StudentStage { email, verification, details }

final _faculties = umsFaculties.keys.toList();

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
  bool _isChecking = false;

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

  /// [manual] is the "Check Again" button: it shows progress and says so
  /// when the email isn't verified yet. The background checks stay quiet.
  Future<void> _checkVerification({bool manual = false}) async {
    if (!mounted || _stage != _StudentStage.verification) return;

    if (manual) {
      setState(() {
        _isChecking = true;
        _error = '';
        _message = '';
      });
    }
    try {
      final verified = await context.read<AuthService>().refreshStudentVerificationStatus();
      if (!mounted) return;
      if (verified) {
        _pollTimer?.cancel();
        setState(() {
          _error = '';
          _message = tr('Email verified. Please complete your student details below.', 'E-mel telah disahkan. Sila lengkapkan butiran pelajar anda di bawah.');
          _stage = _StudentStage.details;
        });
      } else if (manual) {
        setState(() => _error = tr(
              "Not verified yet. Open the link in the email (check Junk too), then tap Check Again.",
              'Belum disahkan. Buka pautan dalam e-mel itu (semak juga folder Junk), kemudian ketik Semak Semula.',
            ));
      }
    } catch (err) {
      if (mounted) {
        setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (manual && mounted) setState(() => _isChecking = false);
    }
  }

  Future<void> _handleEmailSubmit() async {
    setState(() {
      _error = '';
      _message = '';
    });

    final normalizedEmail = _emailController.text.trim().toLowerCase();
    if (_displayNameController.text.trim().isEmpty) {
      setState(() => _error = tr('Please enter your full name.', 'Sila masukkan nama penuh anda.'));
      return;
    }
    if (!normalizedEmail.endsWith('@iluv.ums.edu.my')) {
      setState(() => _error = tr('Please use your UMS student email ending with @iluv.ums.edu.my.', 'Sila gunakan e-mel pelajar UMS anda yang berakhir dengan @iluv.ums.edu.my.'));
      return;
    }

    try {
      setState(() => _isSubmitting = true);
      final emailWarning = await context.read<AuthService>().registerStudentEmail(
            normalizedEmail,
            displayName: _displayNameController.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _emailController.text = normalizedEmail;
        _stage = _StudentStage.verification;
        if (emailWarning == null) {
          _message = tr('Verification email sent.', 'E-mel pengesahan telah dihantar.');
        } else {
          _error = tr('Your account was created, but $emailWarning', 'Akaun anda telah dibuat, tetapi $emailWarning');
        }
      });
      _startPolling();
    } catch (err) {
      if (mounted) setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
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
      if (!mounted) return;
      setState(() => _message = tr('A new verification email is on its way.', 'E-mel pengesahan baharu sedang dihantar.'));
    } catch (err) {
      if (mounted) setState(() => _error = err.toString().replaceFirst('Exception: ', ''));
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
      setState(() => _error = tr('Please enter your full name.', 'Sila masukkan nama penuh anda.'));
      return;
    }
    if (_studentIdController.text.trim().isEmpty) {
      setState(() => _error = tr('Please enter your student ID.', 'Sila masukkan No. Matrik anda.'));
      return;
    }
    if (_faculty == null || _faculty!.isEmpty) {
      setState(() => _error = tr('Please select your faculty.', 'Sila pilih fakulti anda.'));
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
          BackLink(label: tr('Back', 'Kembali'), onPressed: widget.onBack),
          AuthHeading(
            tag: tr('UMS Student', 'Pelajar UMS'),
            title: tr('Verify your UMS email', 'Sahkan e-mel UMS anda'),
            subtitle: tr('Enter your official UMS student email to start registration.', 'Masukkan e-mel rasmi pelajar UMS anda untuk memulakan pendaftaran.'),
          ),
          const SizedBox(height: 20),

          AuthTextField(label: tr('Full name', 'Nama penuh'), controller: _displayNameController, hint: 'Ahmad Bin Abdullah'),
          AuthTextField(
            label: tr('UMS student email', 'E-mel pelajar UMS'),
            controller: _emailController,
            hint: 'yourid@iluv.ums.edu.my',
            keyboardType: TextInputType.emailAddress,
          ),

          InfoBox(icon: Icons.mail_outline, message: tr('We will send a verification link to this UMS email.', 'Kami akan menghantar pautan pengesahan ke e-mel UMS ini.')),

          if (_error.isNotEmpty) ErrorText(_error),

          PrimaryButton(label: tr('Continue', 'Teruskan'), onPressed: _handleEmailSubmit, loading: _isSubmitting),
          const LegalAgreementNote(),

          SwitchText(text: tr('Already have an account?', 'Sudah mempunyai akaun?'), actionLabel: tr('Sign in', 'Log masuk'), onPressed: widget.onGoToLogin),
        ],
      ),
    );
  }

  Widget _buildVerificationStage(BuildContext context) {
    final auth = context.watch<AuthService>();
    final email = auth.currentUser?.email ?? _emailController.text;

    return AuthScaffold(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: BackLink(label: tr('Cancel registration', 'Batalkan pendaftaran'), onPressed: () => context.read<AuthService>().logout()),
          ),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: kBackgroundGreen, borderRadius: BorderRadius.circular(999)),
            child: const AppIcon(Icons.mail_outline, color: kBrandGreen, size: 30),
          ),
          const SizedBox(height: 16),
          AuthHeading(
            tag: tr('UMS Student', 'Pelajar UMS'),
            title: tr('Check your UMS email', 'Semak e-mel UMS anda'),
            subtitle: tr('We sent a verification link to your UMS student mailbox.', 'Kami telah menghantar pautan pengesahan ke peti mel pelajar UMS anda.'),
            center: true,
          ),
          const SizedBox(height: 16),

          InfoBox(
            icon: Icons.mark_email_unread_outlined,
            message: tr(
              "We sent a link to $email. If it's not in your Inbox, check Junk or Quarantine "
                  "and mark it 'Not junk'.",
              'Kami telah menghantar pautan ke $email. Jika tiada dalam Peti Masuk, semak folder Junk atau Quarantine '
                  'dan tandakannya sebagai "Not junk".',
            ),
          ),
          InfoBox(
            icon: Icons.touch_app_outlined,
            message: tr('Open the link, then come back to UMSQuest. This screen moves on to your details '
                'form by itself once your email is verified.', 'Buka pautan itu, kemudian kembali ke UMSQuest. Skrin ini akan beralih ke borang butiran anda dengan sendirinya sebaik sahaja e-mel anda disahkan.'),
          ),

          if (_message.isNotEmpty) SuccessText(_message),
          if (_error.isNotEmpty) ErrorText(_error),

          Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 10),
                Flexible(
                  child: Text(tr('Waiting for verification...', 'Menunggu pengesahan...'), style: TextStyle(color: kTextMuted, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),

          PrimaryButton(label: tr('Check Again', 'Semak Semula'), onPressed: () => _checkVerification(manual: true), loading: _isChecking),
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
          BackLink(label: tr('Cancel registration', 'Batalkan pendaftaran'), onPressed: () => context.read<AuthService>().logout()),
          AuthHeading(
            tag: tr('Email verified', 'E-mel disahkan'),
            title: tr('Complete your student account', 'Lengkapkan akaun pelajar anda'),
            subtitle: auth.currentUser?.email ?? _emailController.text,
          ),
          const SizedBox(height: 16),

          if (_message.isNotEmpty) SuccessText(_message),
          if (_error.isNotEmpty) ErrorText(_error),

          AuthTextField(label: tr('Full name', 'Nama penuh'), controller: _displayNameController, hint: 'Ahmad Bin Abdullah'),
          AuthTextField(label: tr('Student ID', 'No. Matrik'), controller: _studentIdController, hint: 'CB22110001'),
          AuthDropdown(
            label: tr('Faculty', 'Fakulti'),
            value: _faculty,
            items: _faculties,
            itemLabel: facultyName,
            hint: tr('Select your faculty', 'Pilih fakulti anda'),
            onChanged: (value) => setState(() => _faculty = value),
          ),
          AuthTextField(label: tr('Password', 'Kata laluan'), controller: _passwordController, hint: tr('Create a strong password', 'Cipta kata laluan yang kukuh'), obscureText: true),
          AuthTextField(label: tr('Confirm password', 'Sahkan kata laluan'), controller: _confirmPasswordController, hint: tr('Repeat your password', 'Ulang kata laluan anda'), obscureText: true),

          const SizedBox(height: 6),
          PrimaryButton(
            label: tr('Complete Student Registration', 'Lengkapkan Pendaftaran Pelajar'),
            onPressed: _handleDetailsSubmit,
            loading: _isSubmitting,
          ),
        ],
      ),
    );
  }
}
