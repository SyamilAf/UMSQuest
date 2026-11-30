import 'package:flutter/material.dart';

import '../models/campus_reward.dart';
import '../services/rewards_service.dart';
import 'user_avatar.dart';

/// A Profile Frame reward ready to draw: the frame PNG and how big the
/// photo sits inside it.
class FrameStyle {
  final RewardAsset asset;
  final double photoScale;
  const FrameStyle(this.asset, this.photoScale);
}

final Map<String, Future<FrameStyle?>> _frameCache = {};

/// Loads a frame once per session (shared by every avatar that wears it).
Future<FrameStyle?> loadFrameStyle(String rewardId, {CampusReward? reward}) {
  return _frameCache.putIfAbsent(rewardId, () async {
    final service = RewardsService();
    final definition = reward ?? await service.fetchReward(rewardId);
    if (definition == null || definition.rewardType != 'profile_frame') return null;
    final asset = await service.fetchAsset(rewardId);
    if (asset == null) return null;
    return FrameStyle(asset, definition.framePhotoScale);
  });
}

/// The player's avatar (UserAvatar) inside their equipped Profile Frame.
/// Takes the same space as a plain avatar of [radius]; with a frame, the
/// photo shrinks to fit inside it, exactly like the admin portal preview.
/// Without a frame (or while it loads) it's just the plain avatar.
class FramedAvatar extends StatelessWidget {
  const FramedAvatar({
    super.key,
    required this.frameId,
    required this.photoBase64,
    required this.initial,
    required this.backgroundColor,
    this.radius = 20,
  });

  final String? frameId;
  final String? photoBase64;
  final String initial;
  final Color backgroundColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final id = frameId;
    final plain = UserAvatar(photoBase64: photoBase64, initial: initial, backgroundColor: backgroundColor, radius: radius);
    if (id == null || id.isEmpty) return plain;

    return FutureBuilder<FrameStyle?>(
      future: loadFrameStyle(id),
      builder: (context, snapshot) {
        final frame = snapshot.data;
        if (frame == null) return plain;
        return framedAvatarStack(
          size: radius * 2,
          frame: frame,
          avatar: UserAvatar(
            photoBase64: photoBase64,
            initial: initial,
            backgroundColor: backgroundColor,
            radius: radius * frame.photoScale,
          ),
        );
      },
    );
  }
}

/// [avatar] centred under the frame image, in a [size] square.
Widget framedAvatarStack({required double size, required FrameStyle frame, required Widget avatar}) {
  return SizedBox(
    width: size,
    height: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        avatar,
        Positioned.fill(
          child: IgnorePointer(
            child: Image.memory(frame.asset.bytes, fit: BoxFit.contain, gaplessPlayback: true),
          ),
        ),
      ],
    ),
  );
}
