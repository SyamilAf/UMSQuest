import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';

/// Change Password, as a real two-stage flow:
///   1. Verify the CURRENT password for real (Firebase has no separate
///      "check this password" call -- re-authenticating with it IS the
///      verification; see AuthService.reauthenticateWithPassword). Only
///      advances to stage 2 once this genuinely succeeds.
///   2. Enter and confirm a new password, then actually update it (see
///      AuthService.updatePassword).
///
/// Includes a "Forgot your current password?" link, reusing the exact
/// same reset-email flow as the auth-side ForgotPasswordScreen -- since
/// we already know this user's email (they're signed in), it skips
/// straight to sending the link rather than asking them to type it again.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isVerified = false;
  bool _isSubmitting = false;
  bool _isSendingReset = false;
  String _error = '';
  bool _resetLinkSent = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _verifyCurrentPassword() async {
    setState(() => _error = '');

    if (_currentPasswordController.text.isEmpty) {
      setState(() => _error = 'Please enter your current password.');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await context.read<AuthService>().reauthenticateWithPassword(_currentPasswordController.text);
      if (mounted) setState(() => _isVerified = true);
    } catch (error) {
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _submitNewPassword() async {
    setState(() => _error = '');

    if (_newPasswordController.text.length < 6) {
      setState(() => _error = 'New password must be at least 6 characters.');
      return;
    }
    if (_newPasswordController.text != _confirmPasswordController.text) {
      setState(() => _error = 'New password and confirm password do not match.');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await context.read<AuthService>().updatePassword(_newPasswordController.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password updated successfully.')),
        );
        Navigator.of(context).pop();
      }
    } catch (error) {
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _sendResetLink() async {
    final email = context.read<AuthService>().userProfile?.email;
    if (email == null || email.isEmpty) {
      setState(() => _error = 'Could not find your email address.');
      return;
    }

    setState(() {
      _error = '';
      _isSendingReset = true;
    });
    try {
      await context.read<AuthService>().resetPassword(email);
      if (mounted) setState(() => _resetLinkSent = true);
    } catch (error) {
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isSendingReset = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd]),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 12, top: 4),
                      child: Text('Change Password', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _resetLinkSent ? _buildResetSentView(colors) : _buildFormView(colors),
          ),
        ],
      ),
    );
  }

  Widget _buildResetSentView(AppColors colors) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: colors.successBackground, borderRadius: BorderRadius.circular(999)),
              child: Icon(Icons.mail_outline, color: AppColors.brandGreen, size: 30),
            ),
            const SizedBox(height: 18),
            Text('Reset link sent', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: colors.textPrimary), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              'Check your email for a password reset link. Follow the instructions there to create a new password.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textSecondary, fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandGreen,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Back to Settings', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormView(AppColors colors) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppLayout.pagePadding(context, regular: 20),
        20,
        AppLayout.pagePadding(context, regular: 20),
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (!_isVerified) ...[
          Text('Current Password', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.textPrimary)),
          const SizedBox(height: 6),
          _PasswordField(colors: colors, controller: _currentPasswordController, hint: 'Enter your current password'),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _isSendingReset ? null : _sendResetLink,
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0)),
              child: _isSendingReset
                  ? const SizedBox(height: 14, width: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text('Forgot your current password?', style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          ),
          const SizedBox(height: 16),
          if (_error.isNotEmpty) _ErrorText(_error),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : _verifyCurrentPassword,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandGreen,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: _isSubmitting
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Continue', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          ),
        ] else ...[
          Text('New Password', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.textPrimary)),
          const SizedBox(height: 6),
          _PasswordField(colors: colors, controller: _newPasswordController, hint: 'Create a strong password'),
          const SizedBox(height: 16),
          Text('Confirm New Password', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.textPrimary)),
          const SizedBox(height: 6),
          _PasswordField(colors: colors, controller: _confirmPasswordController, hint: 'Repeat your new password'),
          const SizedBox(height: 16),
          if (_error.isNotEmpty) _ErrorText(_error),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : _submitNewPassword,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandGreen,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: _isSubmitting
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Update Password', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.center,
            child: TextButton(
              onPressed: () => setState(() {
                _isVerified = false;
                _error = '';
              }),
              child: Text('Back', style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          ),
        ],
      ],
    );
  }
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({required this.colors, required this.controller, required this.hint});
  final AppColors colors;
  final TextEditingController controller;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: true,
      style: TextStyle(color: colors.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: colors.textMuted),
        filled: true,
        fillColor: colors.inputFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Text(message, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 13)),
    );
  }
}
