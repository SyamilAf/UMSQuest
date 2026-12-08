import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/about_info.dart';
import '../models/app_status.dart';
import '../services/app_status_service.dart';
import '../services/app_version_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_layout.dart';
import '../widgets/campus_scene.dart' show UmsQuestLogo;
import '../widgets/game_card.dart';
import '../widgets/game_header.dart';
import '../widgets/settings_rows.dart';
import '../platform/external_link_io.dart' if (dart.library.js_interop) '../platform/external_link_web.dart';
import 'feedback_screen.dart';
import '../models/localized_text.dart';

/// Settings > About UMSQuest (Level 3, calm): what the app is, its version
/// (with the Shorebird patch), credits, support, the map data credit and
/// the open-source licences.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  final Future<AppVersionInfo> _version = AppVersionService.load();
  final Future<AppGeneralInfo> _general = AppStatusService().fetchGeneral();

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Web: opens the player's email app. Android (no url_launcher): copies
  /// the address.
  void _contact(String email) {
    if (openExternalLink('mailto:$email?subject=${Uri.encodeComponent(tr('UMSQuest support', 'Sokongan UMSQuest'))}')) return;
    Clipboard.setData(ClipboardData(text: email));
    _showMessage(tr('Email address copied.', 'Alamat e-mel disalin.'));
  }

  Future<void> _openLicences() async {
    String? version;
    try {
      version = (await _version).label;
    } catch (_) {
      // The page works without it.
    }
    if (!mounted) return;
    showLicensePage(
      context: context,
      applicationName: 'UMSQuest',
      applicationVersion: version,
      applicationIcon: const Padding(padding: EdgeInsets.only(top: 8), child: UmsQuestLogo(size: 40)),
      applicationLegalese: AboutInfo.legalese,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final pad = AppLayout.pagePadding(context, regular: 20);
    final credits = [
      (Icons.person_rounded, AboutInfo.developer, tr('Developer', 'Pembangun')),
      (Icons.school_rounded, AboutInfo.supervisor, tr('Supervisor', 'Penyelia')),
      (Icons.account_balance_rounded, AboutInfo.faculty, tr('Faculty, Universiti Malaysia Sabah', 'Fakulti, Universiti Malaysia Sabah')),
    ].where((c) => AboutInfo.shows(c.$2)).toList();

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(title: tr('About UMSQuest', 'Perihal UMSQuest'), onBack: () => Navigator.of(context).pop()),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(pad, 20, pad, 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                GameCard.calm(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                  child: Column(
                    children: [
                      const ExcludeSemantics(child: UmsQuestLogo(size: 52)),
                      const SizedBox(height: 10),
                      Text('UMSQuest', style: TextStyle(color: colors.textPrimary, fontSize: 20, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 2),
                      FutureBuilder<AppVersionInfo>(
                        future: _version,
                        builder: (context, snapshot) => Text(
                          snapshot.data?.label ?? (snapshot.hasError ? tr('Version unavailable', 'Versi tidak tersedia') : ' '),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        AboutInfo.summary,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.textPrimary, fontSize: 14.5, height: 1.5),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        AboutInfo.projectLine,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.accentText, fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                if (credits.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  SettingsSectionLabel(tr('CREDITS', 'KREDIT'), colors: colors),
                  const SizedBox(height: 8),
                  SettingsCard(colors: colors, children: [
                    for (var i = 0; i < credits.length; i++) ...[
                      if (i > 0) SettingsRowDivider(colors: colors),
                      SettingsRow(colors: colors, icon: credits[i].$1, title: credits[i].$2, subtitle: credits[i].$3),
                    ],
                  ]),
                ],
                const SizedBox(height: 20),
                SettingsSectionLabel(tr('SUPPORT', 'SOKONGAN'), colors: colors),
                const SizedBox(height: 8),
                FutureBuilder<AppGeneralInfo>(
                  future: _general,
                  builder: (context, snapshot) {
                    final email = snapshot.data?.supportEmail ?? '';
                    return SettingsCard(colors: colors, children: [
                      if (email.isNotEmpty) ...[
                        SettingsRow(
                          colors: colors,
                          icon: Icons.mail_rounded,
                          title: email,
                          subtitle: kIsWeb ? tr('Support email', 'E-mel sokongan') : tr('Support email · tap to copy', 'E-mel sokongan · ketik untuk salin'),
                          semanticLabel: kIsWeb ? tr('Email support, $email', 'E-mel sokongan, $email') : tr('Copy the support email, $email', 'Salin e-mel sokongan, $email'),
                          onTap: () => _contact(email),
                          // Android copies the address; the web opens the email app (chevron).
                          trailing: kIsWeb ? null : AppIcon(Icons.content_copy_rounded, size: 18, color: colors.textSecondary),
                        ),
                        SettingsRowDivider(colors: colors),
                      ],
                      SettingsRow(
                        colors: colors,
                        icon: Icons.feedback_outlined,
                        title: tr('Send feedback', 'Hantar maklum balas'),
                        subtitle: tr('Report a problem or suggest an idea', 'Laporkan masalah atau cadangkan idea'),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FeedbackScreen())),
                      ),
                    ]);
                  },
                ),
                const SizedBox(height: 20),
                SettingsSectionLabel(tr('ACKNOWLEDGEMENTS', 'PENGHARGAAN'), colors: colors),
                const SizedBox(height: 8),
                SettingsCard(colors: colors, children: [
                  SettingsRow(colors: colors, icon: Icons.map_rounded, title: AboutInfo.mapAttribution, subtitle: tr('Maps and directions', 'Peta dan arah')),
                  SettingsRowDivider(colors: colors),
                  SettingsRow(
                    colors: colors,
                    icon: Icons.code_rounded,
                    title: tr('Open-source licences', 'Lesen sumber terbuka'),
                    subtitle: tr('The software UMSQuest is built with', 'Perisian yang digunakan untuk membina UMSQuest'),
                    onTap: _openLicences,
                  ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
