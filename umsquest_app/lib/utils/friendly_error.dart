import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../models/localized_text.dart';

/// What to tell a player when something fails, in plain words: never a raw
/// exception ("[cloud_firestore/unavailable] ..."). The raw error still
/// goes to the debug log for developers.
///
/// Messages the app wrote itself for players (`throw Exception('...')`,
/// `StateError('...')`) are passed through as they are.
String friendlyError(Object error) {
  debugPrint('friendlyError: $error');

  if (error is StateError) return error.message;
  // Exception('...') thrown by the app's own services carries a sentence
  // meant for the player.
  if (error is Exception && error.runtimeType.toString() == '_Exception') {
    final text = error.toString().replaceFirst('Exception: ', '').trim();
    if (text.isNotEmpty) return text;
  }

  if (error is TimeoutException) return tr('It took too long. Check your connection and try again.', 'Ia mengambil masa terlalu lama. Semak sambungan anda dan cuba lagi.');
  if (error is FirebaseException) {
    switch (error.code) {
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return tr('You seem to be offline. Check your connection and try again.', 'Anda nampaknya di luar talian. Semak sambungan anda dan cuba lagi.');
      case 'permission-denied':
      case 'unauthenticated':
        return tr('You don\'t have access to this right now. Try signing in again.', 'Anda tidak mempunyai akses kepada ini buat masa ini. Cuba log masuk semula.');
      case 'not-found':
        return tr('This isn\'t available any more.', 'Ini tidak lagi tersedia.');
      case 'resource-exhausted':
        return tr('Too many tries just now. Please wait a moment and try again.', 'Terlalu banyak cubaan sebentar tadi. Sila tunggu sebentar dan cuba lagi.');
    }
  }
  final text = error.toString().toLowerCase();
  if (text.contains('socket') || text.contains('network') || text.contains('offline') || text.contains('failed host lookup')) {
    return tr('You seem to be offline. Check your connection and try again.', 'Anda nampaknya di luar talian. Semak sambungan anda dan cuba lagi.');
  }
  return tr('Something went wrong. Please try again.', 'Berlaku masalah. Sila cuba lagi.');
}
