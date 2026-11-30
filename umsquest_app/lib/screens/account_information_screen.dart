import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';

String _formatLongDate(DateTime dt) {
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
}

/// A read-only view of the account's own details -- deliberately separate
/// from EditProfileScreen: this is "here's what your account IS" (name,
/// email, account type, student ID/faculty, when it was created), not
/// "change how you present yourself" (display name, bio, photo). Nothing
/// here is editable.
class AccountInformationScreen extends StatelessWidget {
  const AccountInformationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final profile = context.watch<AuthService>().userProfile;
    final isStudent = profile?.userType == UserType.student;

    final createdAtValue = profile?.createdAt;
    final createdAt = createdAtValue is Timestamp ? createdAtValue.toDate() : null;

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
                      child: Text('Account Information', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _SectionLabel('PERSONAL INFORMATION', colors: colors),
                const SizedBox(height: 8),
                _InfoCard(colors: colors, rows: [
                  _InfoRowData('Full Name', profile?.displayName ?? '—'),
                  _InfoRowData('Email Address', profile?.email ?? '—'),
                  _InfoRowData('Account Type', isStudent ? 'UMS Student' : 'External User'),
                ]),
                const SizedBox(height: 20),
                _SectionLabel('ACCOUNT DETAILS', colors: colors),
                const SizedBox(height: 8),
                _InfoCard(colors: colors, rows: [
                  if (isStudent) _InfoRowData('Student ID', profile?.studentId ?? '—'),
                  if (isStudent) _InfoRowData('Faculty', profile?.faculty ?? '—'),
                  _InfoRowData('Account Created', createdAt != null ? _formatLongDate(createdAt) : 'Not available'),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {required this.colors});
  final String text;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(text, style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w800, fontSize: 11.5, letterSpacing: 0.4)),
    );
  }
}

class _InfoRowData {
  final String label;
  final String value;
  const _InfoRowData(this.label, this.value);
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.colors, required this.rows});
  final AppColors colors;
  final List<_InfoRowData> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 130,
                    child: Text(rows[i].label, style: TextStyle(color: colors.textSecondary, fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                  Expanded(
                    child: Text(
                      rows[i].value,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: colors.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
            if (i != rows.length - 1) Divider(height: 1, color: colors.divider, indent: 14, endIndent: 14),
          ],
        ],
      ),
    );
  }
}
