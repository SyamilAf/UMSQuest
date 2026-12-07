import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/profile_banner_service.dart';
import '../theme/app_colors.dart';
import '../theme/game_motion.dart';

/// A player's profile banner behind a header (DESIGN.md, "Profile
/// banner"): their picture, cover-fitted,
/// under a scrim of the theme's deep colour (62%, deeper at the bottom) so
/// white text on it keeps about 4.5:1 even on a white picture. It fades in
/// when it arrives (or just appears with reduce motion); until then, or
/// without a banner, nothing is drawn and the header's own gradient shows.
///
/// Give [bytes] for a picture already in hand (Edit Profile's preview), or
/// [userId] and [version] to load the saved one (ProfileBannerService).
class ProfileBanner extends StatefulWidget {
  const ProfileBanner({super.key, this.bytes, this.userId, this.version});

  final Uint8List? bytes;
  final String? userId;
  final int? version;

  @override
  State<ProfileBanner> createState() => _ProfileBannerState();
}

class _ProfileBannerState extends State<ProfileBanner> {
  Uint8List? _loaded;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ProfileBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId || oldWidget.version != widget.version) _load();
  }

  Future<void> _load() async {
    final userId = widget.userId;
    final version = widget.version;
    if (widget.bytes != null || userId == null || version == null) return;
    final service = ProfileBannerService.instance;
    final cached = service.cached(userId, version);
    if (cached != null) {
      setState(() => _loaded = cached);
      return;
    }
    final bytes = await service.fetch(userId, version);
    if (mounted && widget.userId == userId && widget.version == version) setState(() => _loaded = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = widget.bytes ?? _loaded;
    // The theme's deep colour, darkened well past it so even a light App
    // Theme keeps white text readable over a white picture.
    final scrim = Color.lerp(AppColors.headerGradientEnd, Colors.black, 0.6)!;
    return AnimatedOpacity(
      opacity: bytes == null ? 0 : 1,
      duration: GameMotion.of(context, GameMotion.state),
      child: bytes == null
          ? const SizedBox.expand()
          : Stack(
              fit: StackFit.expand,
              children: [
                // Saved banners are at most 1000 px, so they're decoded
                // as they are.
                Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [scrim.withValues(alpha: 0.62), scrim.withValues(alpha: 0.62), scrim.withValues(alpha: 0.82)],
                      stops: const [0, 0.55, 1],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
