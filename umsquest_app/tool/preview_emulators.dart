// Debug-only layout preview: runs the app against LOCAL Firebase emulators
// (Auth 9099, Firestore 8080), so screens behind sign-in can be checked
// with sample data without touching the real project. Never used by the
// Android build or the hosted web app.
//
//   firebase emulators:start --only auth,firestore --project umsquest
//   flutter run -d chrome -t tool/preview_emulators.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:umsquest_app/firebase_options.dart';
import 'package:umsquest_app/main.dart';
import 'package:umsquest_app/services/language_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);
  FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8080);
  final language = LanguageService();
  await language.restore();
  runApp(UMSQuestApp(language: language));
}
