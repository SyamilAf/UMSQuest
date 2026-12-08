import 'package:package_info_plus/package_info_plus.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';
import '../models/localized_text.dart';

/// The installed app's version for Settings > About: the version and build
/// from the app itself (pubspec's `version:` when it was built; on Android
/// the release APK's, which a Shorebird patch doesn't change), and the
/// Shorebird patch it is running, if any.
class AppVersionInfo {
  const AppVersionInfo({required this.version, required this.build, this.patch});

  /// '1.0.0'
  final String version;

  /// '1'
  final String build;

  /// The Shorebird patch running now; null without one (the web, debug
  /// builds, or a release with no patch installed yet).
  final int? patch;

  /// 'Version 1.0.0 (1) · patch 4' ('Versi 1.0.0 (1) · tampalan 4').
  String get label {
    final buf = StringBuffer(tr('Version $version', 'Versi $version'));
    if (build.isNotEmpty && build != version) buf.write(' ($build)');
    if (patch != null) buf.write(tr(' · patch $patch', ' · tampalan $patch'));
    return buf.toString();
  }
}

class AppVersionService {
  AppVersionService._();

  static Future<AppVersionInfo>? _cached;

  /// Read once per app run (a new patch only runs after a restart). A
  /// failed read isn't kept, so the next screen tries again.
  static Future<AppVersionInfo> load() {
    return _cached ??= _read().catchError((Object error) {
      _cached = null;
      throw error;
    });
  }

  static Future<AppVersionInfo> _read() async {
    final info = await PackageInfo.fromPlatform();
    int? patch;
    try {
      final updater = ShorebirdUpdater();
      if (updater.isAvailable) patch = (await updater.readCurrentPatch())?.number;
    } catch (_) {
      // No patch number this time; the version still shows.
    }
    return AppVersionInfo(version: info.version, build: info.buildNumber, patch: patch);
  }
}
