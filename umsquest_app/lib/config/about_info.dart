import 'package:flutter/foundation.dart' show kReleaseMode;

import '../models/localized_text.dart';

/// The text of Settings > About UMSQuest. The support email is not here:
/// it comes from the admin portal (appConfig/general.supportEmail).
///
/// Fill in the [Credits] before a release. A value still in [BRACKETS] is
/// shown in debug builds (so it gets noticed) and hidden in release builds
/// and Shorebird patches (so players never see a placeholder).
class AboutInfo {
  AboutInfo._();

  static String get summary => tr(
        'UMSQuest turns the Universiti Malaysia Sabah campus into a game: explore real places, '
            'complete quests, and earn points, badges and rewards along the way.',
        'UMSQuest menjadikan kampus Universiti Malaysia Sabah sebuah permainan: terokai tempat sebenar, '
            'selesaikan misi, dan kumpul mata, lencana serta ganjaran sepanjang perjalanan.',
      );

  static String get projectLine => tr('Final Year Project, Universiti Malaysia Sabah', 'Projek Tahun Akhir, Universiti Malaysia Sabah');

  static const developer = 'SYAMIL AFEEF KHAIRY BIN KAMARULZAMAN';
  static const supervisor = 'SITI HASNAH BINTI TANALOL';
  static const faculty = 'FACULTY OF COMPUTING AND INFORMATICS, UNIVERSITI MALAYSIA SABAH';

  // Non-breaking spaces keep each © with its name when the line wraps.
  static String get mapAttribution => tr('Map data', 'Data peta') + _mapCredits;
  static const _mapCredits = ' © Mapbox © OpenStreetMap';

  /// Shown on the open-source licences page.
  static String get legalese => '© 2026 UMSQuest. $projectLine.';

  /// Whether a credit has been filled in (or this is a debug build).
  static bool shows(String value) => value.trim().isNotEmpty && (!kReleaseMode || !value.trim().startsWith('['));
}
