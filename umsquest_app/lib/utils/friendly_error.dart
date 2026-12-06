import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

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

  if (error is TimeoutException) return 'It took too long. Check your connection and try again.';
  if (error is FirebaseException) {
    switch (error.code) {
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return 'You seem to be offline. Check your connection and try again.';
      case 'permission-denied':
      case 'unauthenticated':
        return 'You don\'t have access to this right now. Try signing in again.';
      case 'not-found':
        return 'This isn\'t available any more.';
      case 'resource-exhausted':
        return 'Too many tries just now. Please wait a moment and try again.';
    }
  }
  final text = error.toString().toLowerCase();
  if (text.contains('socket') || text.contains('network') || text.contains('offline') || text.contains('failed host lookup')) {
    return 'You seem to be offline. Check your connection and try again.';
  }
  return 'Something went wrong. Please try again.';
}
