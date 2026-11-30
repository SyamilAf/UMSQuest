import 'package:flutter/material.dart';

import 'account_type_screen.dart';
import 'forgot_password_screen.dart';
import 'login_screen.dart';
import 'student_register_screen.dart';
import 'visitor_register_screen.dart';

enum _AuthScreen { login, chooseType, studentRegister, visitorRegister, forgotPassword }

/// TEMPORARY for Stage C -- mirrors App.tsx's local `authScreen` state so
/// the 5 auth screens can be navigated between and tested. Does NOT yet
/// check sign-in state or registration status to auto-route to the
/// dashboard or resume an in-progress registration -- that's Stage D,
/// which will wrap (and likely replace) this widget entirely.
class AuthFlowScreen extends StatefulWidget {
  const AuthFlowScreen({super.key});

  @override
  State<AuthFlowScreen> createState() => _AuthFlowScreenState();
}

class _AuthFlowScreenState extends State<AuthFlowScreen> {
  _AuthScreen _screen = _AuthScreen.chooseType;

  @override
  Widget build(BuildContext context) {
    switch (_screen) {
      case _AuthScreen.login:
        return LoginScreen(
          onGoToRegister: () => setState(() => _screen = _AuthScreen.chooseType),
          onForgotPassword: () => setState(() => _screen = _AuthScreen.forgotPassword),
        );
      case _AuthScreen.forgotPassword:
        return ForgotPasswordScreen(onBack: () => setState(() => _screen = _AuthScreen.login));
      case _AuthScreen.studentRegister:
        return StudentRegisterScreen(
          onBack: () => setState(() => _screen = _AuthScreen.chooseType),
          onGoToLogin: () => setState(() => _screen = _AuthScreen.login),
        );
      case _AuthScreen.visitorRegister:
        return VisitorRegisterScreen(
          onBack: () => setState(() => _screen = _AuthScreen.chooseType),
          onGoToLogin: () => setState(() => _screen = _AuthScreen.login),
        );
      case _AuthScreen.chooseType:
        return AccountTypeScreen(
          onSelectStudent: () => setState(() => _screen = _AuthScreen.studentRegister),
          onSelectVisitor: () => setState(() => _screen = _AuthScreen.visitorRegister),
          onGoToLogin: () => setState(() => _screen = _AuthScreen.login),
        );
    }
  }
}
