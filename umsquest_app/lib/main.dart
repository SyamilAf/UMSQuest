import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';

import 'config/google_signin_config.dart';
import 'firebase_options.dart';
import 'map/map_sdk_setup_io.dart' if (dart.library.js_interop) 'map/map_sdk_setup_web.dart';
import 'platform/web_app_setup_io.dart' if (dart.library.js_interop) 'platform/web_app_setup_web.dart';
import 'screens/app_root.dart';
import 'services/auth_service.dart';
import 'services/language_service.dart';
import 'services/theme_service.dart';
import 'theme/app_colors.dart';
import 'widgets/app_layout.dart';
import 'widgets/maintenance_gate.dart';
import 'widgets/web_phone_frame.dart';
import 'screens/app_tabs.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The Android app is portrait only. (Browsers ignore this; the web build
  // shows its centred phone frame in landscape instead.)
  if (!kIsWeb) {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }
  // Web: clean URLs and edge-to-edge on iPhones. Nothing on Android/iOS.
  setUpWebApp();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Mapbox mobile SDK on Android/iOS; nothing on the web.
  setUpMapSdk();

  // The player's content language (English or Bahasa Melayu), before the
  // first screen shows.
  final language = LanguageService();
  await language.restore();

  // The web build signs in with Firebase Auth's popup instead, so
  // google_sign_in is only set up on Android/iOS.
  if (!kIsWeb) {
    try {
      // Must be called exactly once before any other GoogleSignIn method.
      // Wrapped in try/catch so a transient issue here (e.g. offline at
      // launch) doesn't crash the whole app -- Google Sign-In just won't
      // work until it's retried, everything else still functions normally.
      await GoogleSignIn.instance.initialize(serverClientId: GoogleSignInConfig.serverClientId);
    } catch (error) {
      debugPrint('Google Sign-In initialization failed: $error');
    }
  }

  runApp(UMSQuestApp(language: language));
}

class UMSQuestApp extends StatelessWidget {
  const UMSQuestApp({super.key, required this.language});

  final LanguageService language;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthService()),
        ChangeNotifierProvider(create: (_) => ThemeService()),
        ChangeNotifierProvider.value(value: language),
      ],
      child: Consumer2<ThemeService, LanguageService>(
        builder: (context, themeService, language, _) {
          return MaterialApp(
            title: 'UMSQuest',
            debugShowCheckedModeBanner: false,
            // Flutter's own texts (Copy/Paste, Back, date pickers) follow
            // the language picked in Settings; the app's texts use tr().
            locale: Locale(language.code),
            supportedLocales: const [Locale('en'), Locale('ms')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: ThemeData(
              colorSchemeSeed: AppColors.brandGreen,
              brightness: Brightness.light,
              scaffoldBackgroundColor: const Color(0xFFF1FAF5),
              useMaterial3: true,
            ),
            darkTheme: ThemeData(
              colorSchemeSeed: AppColors.brandGreen,
              brightness: Brightness.dark,
              scaffoldBackgroundColor: const Color(0xFF10201A),
              useMaterial3: true,
            ),
            themeMode: themeService.isDarkMode ? ThemeMode.dark : ThemeMode.light,
            home: const AppRoot(),
            // Lets the dashboard refresh when it shows again (app_tabs.dart).
            navigatorObservers: [appRouteObserver],
            // Maintenance mode (set by an admin) covers every screen,
            // including sign-in and anything pushed on top of AppRoot.
            builder: (context, child) {
              // Follow the system text size up to 1.3x: larger accessibility
              // sizes are shown at 1.3x so layouts don't break.
              final app = MediaQuery.withClampedTextScaling(
                maxScaleFactor: AppLayout.maxTextScale,
                child: MaintenanceGate(child: child ?? const SizedBox.shrink()),
              );
              // Web only: the iPhone's notch/home-bar insets for SafeArea,
              // and a phone-width frame on wide screens. Android/iOS use
              // `app` as it is.
              return kIsWeb ? WebSafeAreaInsets(child: WebPhoneFrame(child: app)) : app;
            },
          );
        },
      ),
    );
  }
}
