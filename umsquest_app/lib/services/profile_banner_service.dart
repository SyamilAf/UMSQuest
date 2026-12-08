import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../models/localized_text.dart';

/// Profile banners: the picture a player puts behind their avatar on
/// Profile and in the leaderboard player popup (DESIGN.md, "Profile
/// banner").
///
/// Each banner is one document, `profileBanners/{userId}`:
/// `{bannerBase64, updatedAt}`, a compressed JPEG kept as base64 text (no
/// Firebase Storage, same as profile photos). It lives apart from
/// `leaderboardEntries` so loading the leaderboard never downloads
/// banners; the player's profile and entry carry only `bannerVersion`, so
/// a banner is read once per version and kept in memory after that.
///
/// Firestore rules (umsquest_admin/firestore.rules): any signed-in player
/// can read; only the player can write their own, never a guest, under
/// 400,000 characters.
class ProfileBannerService {
  ProfileBannerService._();
  static final ProfileBannerService instance = ProfileBannerService._();

  /// The rules' cap on the base64 text, kept a little under.
  static const maxBase64Length = 390000;

  CollectionReference<Map<String, dynamic>> get _collection => FirebaseFirestore.instance.collection('profileBanners');

  /// userId -> (version, picture). A null picture: that version had none,
  /// or it couldn't be read.
  final Map<String, (int, Uint8List?)> _cache = {};

  /// What's already in memory for [userId] at [version], without reading.
  Uint8List? cached(String userId, int version) {
    final hit = _cache[userId];
    return hit != null && hit.$1 == version ? hit.$2 : null;
  }

  /// The player's banner at [version], from memory or one read. Null when
  /// they have none or it can't be read (the header keeps its gradient).
  Future<Uint8List?> fetch(String userId, int version) async {
    final hit = _cache[userId];
    if (hit != null && hit.$1 == version) return hit.$2;
    Uint8List? bytes;
    try {
      final doc = await _collection.doc(userId).get();
      final text = doc.data()?['bannerBase64'];
      if (text is String && text.isNotEmpty) bytes = base64Decode(text);
    } catch (_) {
      // No banner this time; the next open tries again.
      return null;
    }
    _cache[userId] = (version, bytes);
    return bytes;
  }

  /// Saves [bytes] as the player's banner and returns its new version.
  Future<int> save(String userId, Uint8List bytes) async {
    final text = base64Encode(bytes);
    if (text.length > maxBase64Length) {
      throw Exception(tr('That picture is too big for a banner. Please choose a smaller one.', 'Gambar itu terlalu besar untuk sepanduk. Sila pilih gambar yang lebih kecil.'));
    }
    await _collection.doc(userId).set({'bannerBase64': text, 'updatedAt': FieldValue.serverTimestamp()});
    final version = DateTime.now().millisecondsSinceEpoch;
    _cache[userId] = (version, bytes);
    return version;
  }

  /// Puts a banner in memory without reading it (previews and tests).
  @visibleForTesting
  void seed(String userId, int version, Uint8List? bytes) => _cache[userId] = (version, bytes);

  /// The player's saved banner straight from the server, or null when
  /// they have none. Unlike [fetch], a failed read throws (the one-time
  /// photo clean-up must not mistake "offline" for "no banner").
  Future<Uint8List?> readStored(String userId) async {
    final doc = await _collection.doc(userId).get(const GetOptions(source: Source.server));
    final text = doc.data()?['bannerBase64'];
    return text is String && text.isNotEmpty ? base64Decode(text) : null;
  }

  /// Removes the player's banner.
  Future<void> remove(String userId) async {
    await _collection.doc(userId).delete();
    _cache.remove(userId);
  }
}
