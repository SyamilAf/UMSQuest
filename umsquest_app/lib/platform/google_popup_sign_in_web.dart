import 'package:firebase_auth/firebase_auth.dart';

/// Web: Google sign-in through Firebase Auth's popup (google_sign_in isn't
/// used on the web). Returns null when the visitor closes the popup.
Future<UserCredential?> signInWithGooglePopup(FirebaseAuth auth) async {
  try {
    return await auth.signInWithPopup(GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}));
  } on FirebaseAuthException catch (error) {
    switch (error.code) {
      case 'popup-closed-by-user':
      case 'cancelled-popup-request':
        return null;
      case 'popup-blocked':
        throw FirebaseAuthException(
          code: error.code,
          message: 'Your browser blocked the Google sign-in window. Allow pop-ups for this site, then try again.',
        );
      default:
        rethrow;
    }
  }
}
