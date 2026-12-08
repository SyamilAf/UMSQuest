import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../config/ums_faculties.dart';
import '../services/auth_service.dart';
import '../utils/app_dates.dart';
import '../theme/app_colors.dart';
import '../widgets/game_header.dart';
import '../models/localized_text.dart';

String _formatLongDate(DateTime dt) => AppDates.dayMonthYearLong(dt);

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
          GameHeader(
            title: tr('Account Information', 'Maklumat Akaun'),
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _SectionLabel(tr('PERSONAL INFORMATION', 'MAKLUMAT PERIBADI'), colors: colors),
                const SizedBox(height: 8),
                _InfoCard(colors: colors, rows: [
                  _InfoRowData(tr('Full Name', 'Nama Penuh'), profile?.displayName ?? '—'),
                  _InfoRowData(tr('Email Address', 'Alamat E-mel'), profile?.email ?? '—'),
                  _InfoRowData(tr('Account Type', 'Jenis Akaun'), isStudent ? tr('UMS Student', 'Pelajar UMS') : tr('External User', 'Pengguna Luar')),
                ]),
                const SizedBox(height: 20),
                _SectionLabel(tr('ACCOUNT DETAILS', 'BUTIRAN AKAUN'), colors: colors),
                const SizedBox(height: 8),
                _InfoCard(colors: colors, rows: [
                  if (isStudent) _InfoRowData(tr('Student ID', 'No. Matrik'), profile?.studentId ?? '—'),
                  if (isStudent) _InfoRowData(tr('Faculty', 'Fakulti'), profile?.faculty != null ? facultyName(profile!.faculty!) : '—'),
                  _InfoRowData(tr('Account Created', 'Akaun Dibuat'), createdAt != null ? _formatLongDate(createdAt) : tr('Not available', 'Tiada maklumat')),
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
