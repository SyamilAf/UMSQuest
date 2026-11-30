/// Config for Google Sign-In.
///
/// serverClientId is the "Web client ID" Firebase auto-creates when Google
/// Sign-In is enabled (Authentication > Sign-in method > Google > Web SDK
/// configuration). It's needed even though this is an Android app -- it's
/// what lets the ID token Google issues be verified by Firebase.
class GoogleSignInConfig {
  GoogleSignInConfig._();

  static const String serverClientId = '1062832865735-5dke2vgp1kskse4b2gh7t28r7gf0ki4r.apps.googleusercontent.com';
}
