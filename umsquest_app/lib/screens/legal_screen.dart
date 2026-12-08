import 'package:flutter/material.dart';

import '../models/app_status.dart';
import '../services/app_status_service.dart';
import '../utils/app_dates.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';
import '../widgets/game_card.dart';
import '../widgets/game_header.dart';
import '../widgets/app_icon.dart';
import '../widgets/legal_markdown.dart';
import '../models/localized_text.dart';

/// Terms of Service or Privacy Policy, as written by an admin in the admin
/// portal (Settings > About), shown with simple formatting (LegalMarkdown).
///
/// Level 3 (calm): "Last updated" over one flat card. One text per
/// document for now; per-language (English / Bahasa Melayu) texts come
/// later, with the rest of the app's translation.
class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key, required this.kind});

  final LegalKind kind;

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  late Future<LegalDocument> _future;

  String get _title => widget.kind == LegalKind.terms
      ? tr('Terms of Service', 'Terma Perkhidmatan')
      : tr('Privacy Policy', 'Dasar Privasi');

  @override
  void initState() {
    super.initState();
    _future = AppStatusService().fetchLegal(widget.kind);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: _title,
            onBack: () => Navigator.of(context).pop(),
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
                    text: tr(
                      'Couldn’t load the $_title. Check your connection and try again.',
                      '$_title tidak dapat dimuatkan. Semak sambungan anda dan cuba lagi.',
                    ),
                    onRetry: () => setState(() => _future = AppStatusService().fetchLegal(widget.kind)),
                  );
                }
                final doc = snapshot.data ?? const LegalDocument();
                if (doc.isEmpty) {
                  return _Message(colors: colors, icon: Icons.description_outlined, text: tr('The $_title hasn’t been published yet.', '$_title belum diterbitkan lagi.'));
                }
                final updated = doc.updatedAt;
                final pad = AppLayout.pagePadding(context, regular: 20);
                return ListView(
                  padding: EdgeInsets.fromLTRB(pad, 16, pad, 32 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    if (updated != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 12),
                        child: Text(
                          tr('Last updated ${AppDates.dayMonthYearLong(updated)}', 'Kemas kini terakhir ${AppDates.dayMonthYearLong(updated)}'),
                          style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    GameCard.calm(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                      child: LegalMarkdown(text: doc.text.trim()),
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
            AppIcon(icon, size: 44, color: colors.iconMuted),
            const SizedBox(height: 14),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: colors.textSecondary, fontSize: 14.5, height: 1.5)),
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              TextButton(onPressed: onRetry, child: Text(tr('Try again', 'Cuba lagi'))),
            ],
          ],
        ),
      ),
    );
  }
}
