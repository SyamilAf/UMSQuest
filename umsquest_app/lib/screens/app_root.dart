import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/theme_service.dart';
import 'account_type_screen.dart';
import 'dashboard_screen.dart';
import 'forgot_password_screen.dart';
import 'login_screen.dart';
import 'splash_screen.dart';
import 'student_register_screen.dart';
import 'visitor_register_screen.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

enum _AuthScreen { login, chooseType, studentRegister, visitorRegister, forgotPassword }

/// Dart port of App.tsx's routing logic: decides between the loading
/// screen, an in-progress registration, the auth-flow screens, or the
/// dashboard, based on AuthService's currentUser/userProfile/loading --
/// mirroring the website's exact rules so both apps behave identically
/// given the same Firestore data. Replaces the temporary AuthFlowScreen
/// from Stage C.
///
/// Maintenance mode isn't handled here: MaintenanceGate (in main.dart's
/// MaterialApp.builder) covers the whole app, sign-in included.
///
/// And where the "Account Suspended" notice appears: AuthService signs a
/// suspended user out and sets blockedStatus; this shows the reason once and
/// returns them to the sign-in screen.
class AppRoot extends StatefulWidget {
  const AppRoot({super.key});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  _AuthScreen _authScreen = _AuthScreen.chooseType;
  bool _blockedNoticeShowing = false;
  String? _themeKey;

  /// The game-style splash plays once when the app opens.
  bool _splashDone = false;

  bool _finishingSetup = false;
  bool _startingGuest = false;

  Future<void> _playAsGuest(AuthService auth) async {
    if (_startingGuest) return;
    setState(() => _startingGuest = true);
    try {
      await auth.playAsGuest();
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _startingGuest = false);
    }
  }
  bool _accountNoticeShowing = false;

  /// One-off message about how this account signs in (see
  /// AuthService.accountNotice), shown once the dashboard is open.
  Future<void> _showAccountNotice(AuthService auth, (String, String) notice) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        icon: AppIcon(Icons.manage_accounts_outlined, color: AppColors.brandGreen, size: 32),
        title: Text(notice.$1),
        content: Text(notice.$2),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('OK')),
        ],
      ),
    );
    if (!mounted) return;
    auth.clearAccountNotice();
    _accountNoticeShowing = false;
  }

  Future<void> _setupAsVisitor(AuthService auth) async {
    if (_finishingSetup) return;
    setState(() => _finishingSetup = true);
    try {
      await auth.completeAccountSetupAsVisitor();
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _finishingSetup = false);
    }
  }

  /// UMS Student accounts are created with the @iluv.ums.edu.my email and a
  /// password, so a Google/other account can't become one. Explain, then
  /// sign out and start student registration.
  Future<void> _setupAsStudent(AuthService auth, String email) async {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        icon: AppIcon(Icons.school_rounded, color: AppColors.brandGreen, size: 32),
        title: Text(tr('Register as a UMS Student', 'Daftar sebagai Pelajar UMS')),
        content: Text(
          tr(
            'UMS Student accounts are created with your @iluv.ums.edu.my student email. '
                'You will be signed out of ${email.isEmpty ? 'this account' : email} first.',
            'Akaun Pelajar UMS dibuat dengan e-mel pelajar @iluv.ums.edu.my anda. '
                'Anda akan dilog keluar daripada ${email.isEmpty ? 'akaun ini' : email} terlebih dahulu.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(tr('Cancel', 'Batal'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.brandGreen),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(tr('Sign out and continue', 'Log keluar dan teruskan')),
          ),
        ],
      ),
    );
    if (proceed != true) return;
    await auth.logout();
    if (mounted) setState(() => _authScreen = _AuthScreen.studentRegister);
  }

  /// Keeps the app's colours on the signed-in player's App Theme (and back
  /// to the standard colours once they sign out).
  void _syncTheme(String? userId, String? themeId) {
    final key = '${userId ?? ''}|${themeId ?? ''}';
    if (key == _themeKey) return;
    _themeKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ThemeService>().syncWithAccount(userId, themeId);
    });
  }

  /// Shown once when AuthService has just signed the user out because an
  /// admin suspended (or removed) their account -- either at sign-in, on app
  /// open, or live while they were using the app.
  Future<void> _showBlockedNotice(AuthService auth, String status, String? reason) async {
    if (!mounted) return;

    // If the suspension landed while the user was deep inside the app
    // (quest detail, settings...), clear those screens first so the
    // sign-in screen is what's underneath the notice.
    Navigator.of(context).popUntil((route) => route.isFirst);

    final isRemoved = status == 'deleted';
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        icon: AppIcon(
          isRemoved ? Icons.person_off_outlined : Icons.block_rounded,
          color: AppColors.of(dialogContext).errorText,
          size: 32,
        ),
        title: Text(isRemoved ? tr('Account Removed', 'Akaun Dipadam') : tr('Account Suspended', 'Akaun Digantung')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isRemoved
                  ? tr('This UMSQuest account has been removed by an administrator.', 'Akaun UMSQuest ini telah dipadam oleh pentadbir.')
                  : tr('Your UMSQuest account has been suspended by an administrator, so you have been signed out.', 'Akaun UMSQuest anda telah digantung oleh pentadbir, jadi anda telah dilog keluar.'),
            ),
            if (reason != null) ...[
              const SizedBox(height: 12),
              Text(tr('Reason: $reason', 'Sebab: $reason'), style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
            if (!isRemoved) ...[
              const SizedBox(height: 12),
              Text(tr('If you think this is a mistake, please contact the UMSQuest team.', 'Jika anda rasa ini satu kesilapan, sila hubungi pasukan UMSQuest.')),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    auth.clearBlockedStatus();
    setState(() {
      _blockedNoticeShowing = false;
      _authScreen = _AuthScreen.login;
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();

    final blockedStatus = auth.blockedStatus;
    if (blockedStatus != null && !_blockedNoticeShowing) {
      _blockedNoticeShowing = true;
      final reason = auth.blockedReason;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showBlockedNotice(auth, blockedStatus, reason));
    }

    final (key, screen) = _pickScreen(auth);
    // Fade between screens. Each flow keeps one key (a student registration
    // stays 'studentRegister' after the account is created), so a screen's
    // progress is never reset by the switch.
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: KeyedSubtree(key: ValueKey(key), child: screen),
    );
  }

  (String, Widget) _pickScreen(AuthService auth) {
    if (!_splashDone || auth.loading) {
      return (
        'splash',
        SplashScreen(
          ready: !auth.loading,
          onFinished: () => setState(() => _splashDone = true),
        ),
      );
    }

    // While a sign-in waits for the user to decide something (the "already
    // has an account" dialog), keep showing the auth screen underneath.
    final currentUser = auth.holdRouting ? null : auth.currentUser;
    final profile = auth.userProfile;

    // Keep unfinished student registration in the app. Firebase
    // authentication alone never grants dashboard access; a student must
    // have registrationStatus == "complete" before the dashboard renders.
    final isStudentEmail = currentUser?.email?.toLowerCase().endsWith('@iluv.ums.edu.my') ?? false;
    final isIncompleteStudent = currentUser != null &&
        profile?.registrationStatus != 'complete' &&
        (profile?.userType == UserType.student || isStudentEmail);

    // Same principle for external (Campus Visitor) accounts: they must
    // verify their email (registrationStatus reaches "complete") before the
    // dashboard renders. Checked after isIncompleteStudent so the two flows
    // never collide on the same signed-in user.
    final isIncompleteExternal = currentUser != null &&
        !isIncompleteStudent &&
        profile?.userType == UserType.external &&
        profile?.registrationStatus != 'complete';

    // A visitor who just registered with email/password sees "Check your
    // email" once before the dashboard (they can skip it straight away).
    final showVisitorVerifyPrompt = currentUser != null &&
        !isIncompleteStudent &&
        profile?.userType == UserType.external &&
        auth.showVisitorVerifyPrompt;

    final isDashboard =
        currentUser != null && profile?.registrationStatus == 'complete' && !showVisitorVerifyPrompt;
    _syncTheme(isDashboard ? currentUser.uid : null, isDashboard ? profile?.activeThemeId : null);

    // The session ended with a message for the sign-in screen (for example
    // after a visitor changed their email): make sure that's where they land.
    if (currentUser == null && auth.authNotice != null && _authScreen != _AuthScreen.login) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _authScreen = _AuthScreen.login);
      });
    }

    if (isDashboard) {
      final notice = auth.accountNotice;
      if (notice != null && !_accountNoticeShowing) {
        _accountNoticeShowing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _showAccountNotice(auth, notice));
      }
      return ('dashboard', const DashboardScreen());
    }

    if (isIncompleteStudent) {
      return (
        'studentRegister',
        StudentRegisterScreen(
          onBack: () => setState(() => _authScreen = _AuthScreen.chooseType),
          onGoToLogin: () => setState(() => _authScreen = _AuthScreen.login),
        ),
      );
    }

    // Signed in, but no UMSQuest profile (a new Google account on the
    // sign-in screen, or a registration that stopped half way).
    if (currentUser != null && auth.needsAccountSetup) {
      return (
        'accountSetup',
        AccountTypeScreen(
          setupEmail: currentUser.email ?? '',
          busy: _finishingSetup,
          onSelectStudent: () => _setupAsStudent(auth, currentUser.email ?? ''),
          onSelectVisitor: () => _setupAsVisitor(auth),
          onGoToLogin: () async {
            await auth.logout();
            if (mounted) setState(() => _authScreen = _AuthScreen.login);
          },
        ),
      );
    }

    if (isIncompleteExternal || showVisitorVerifyPrompt) {
      return (
        'visitorRegister',
        VisitorRegisterScreen(
          onBack: () => setState(() => _authScreen = _AuthScreen.chooseType),
          onGoToLogin: () => setState(() => _authScreen = _AuthScreen.login),
        ),
      );
    }

    switch (_authScreen) {
      case _AuthScreen.login:
        return (
          'login',
          LoginScreen(
            onGoToRegister: () => setState(() => _authScreen = _AuthScreen.chooseType),
            onForgotPassword: () => setState(() => _authScreen = _AuthScreen.forgotPassword),
          ),
        );
      case _AuthScreen.forgotPassword:
        return ('forgotPassword', ForgotPasswordScreen(onBack: () => setState(() => _authScreen = _AuthScreen.login)));
      case _AuthScreen.studentRegister:
        return (
          'studentRegister',
          StudentRegisterScreen(
            onBack: () => setState(() => _authScreen = _AuthScreen.chooseType),
            onGoToLogin: () => setState(() => _authScreen = _AuthScreen.login),
          ),
        );
      case _AuthScreen.visitorRegister:
        return (
          'visitorRegister',
          VisitorRegisterScreen(
            onBack: () => setState(() => _authScreen = _AuthScreen.chooseType),
            onGoToLogin: () => setState(() => _authScreen = _AuthScreen.login),
          ),
        );
      case _AuthScreen.chooseType:
        return (
          'chooseType',
          AccountTypeScreen(
            onSelectStudent: () => setState(() => _authScreen = _AuthScreen.studentRegister),
            onSelectVisitor: () => setState(() => _authScreen = _AuthScreen.visitorRegister),
            onGoToLogin: () => setState(() => _authScreen = _AuthScreen.login),
            onPlayAsGuest: () => _playAsGuest(auth),
            busy: _startingGuest,
          ),
        );
    }
  }
}
