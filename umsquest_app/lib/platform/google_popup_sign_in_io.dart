import 'package:firebase_auth/firebase_auth.dart';

/// Android/iOS never use the popup: they sign in with google_sign_in.
Future<UserCredential?> signInWithGooglePopup(FirebaseAuth auth) {
  throw UnsupportedError('Google popup sign-in is only used on the web.');
}

/// Android/iOS link with the credential google_sign_in already returned.
Future<void> linkGoogleWithPopup(User user) {
  throw UnsupportedError('Google popup linking is only used on the web.');
}
