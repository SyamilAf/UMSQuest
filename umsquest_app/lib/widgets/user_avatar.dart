import 'dart:convert';

import 'package:flutter/material.dart';

/// Shows the user's real profile photo (decoded from the base64 string
/// stored on their profile/leaderboard entry) if one is set, falling back
/// to a colored circle with their initial letter otherwise. One shared
/// widget so Profile, Settings, Dashboard, and the Leaderboard all render
/// avatars identically rather than duplicating this fallback logic.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.photoBase64,
    required this.initial,
    required this.backgroundColor,
    this.radius = 20,
  });

  final String? photoBase64;
  final String initial;
  final Color backgroundColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (photoBase64 != null && photoBase64!.isNotEmpty) {
      try {
        final bytes = base64Decode(photoBase64!);
        return CircleAvatar(radius: radius, backgroundImage: MemoryImage(bytes));
      } catch (_) {
        // Corrupted/unreadable data -- fall through to the initial-letter
        // avatar rather than crashing the screen over a display detail.
      }
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      child: Text(
        initial,
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: radius * 0.75),
      ),
    );
  }
}
