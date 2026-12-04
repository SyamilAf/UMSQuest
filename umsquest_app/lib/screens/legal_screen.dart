import 'package:flutter/material.dart';

import '../models/app_status.dart';
import '../services/app_status_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';

/// Terms of Service or Privacy Policy, as written by an admin in the admin
/// portal (Settings > About).
class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key, required this.kind});

  final LegalKind kind;

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  late Future<LegalDocument> _future;

  String get _title => widget.kind == LegalKind.terms ? 'Terms of Service' : 'Privacy Policy';

  @override
  void initState() {
    super.initState();
    _future = AppStatusService().fetchLegal(widget.kind);
  }

  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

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
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text(_title, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<LegalDocument>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return Center(child: CircularProgressIndicator(color: AppColors.brandGreen));
                }
                if (snapshot.hasError) {
                  return _Message(
                    colors: colors,
                    icon: Icons.wifi_off_rounded,
                    text: 'Couldn’t load the $_title. Check your connection and try again.',
                    onRetry: () => setState(() => _future = AppStatusService().fetchLegal(widget.kind)),
                  );
                }
                final doc = snapshot.data ?? const LegalDocument();
                if (doc.isEmpty) {
                  return _Message(colors: colors, icon: Icons.description_outlined, text: 'The $_title hasn’t been published yet.');
                }
                final updated = doc.updatedAt;
                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    AppLayout.pagePadding(context, regular: 20),
                    20,
                    AppLayout.pagePadding(context, regular: 20),
                    32 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    if (updated != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          'Last updated ${updated.day} ${_months[updated.month - 1]} ${updated.year}',
                          style: TextStyle(color: colors.textMuted, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
                      child: SelectableText(
                        doc.text.trim(),
                        style: TextStyle(color: colors.textPrimary, fontSize: 14.5, height: 1.6),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.colors, required this.icon, required this.text, this.onRetry});

  final AppColors colors;
  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: colors.iconMuted),
            const SizedBox(height: 14),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: colors.textSecondary, fontSize: 14.5, height: 1.5)),
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              TextButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ],
        ),
      ),
    );
  }
}
