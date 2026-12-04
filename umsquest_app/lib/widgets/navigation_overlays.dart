import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'app_layout.dart';
import 'user_avatar.dart';

/// On-map panels for navigation mode: the "Head to ..." banner, the
/// distance card, the "nearby" place card, the "Location Discovered!"
/// celebration and the "You · Near ..." chip.

const _deepGreen = Color(0xFF0F5A43);
const _green = Color(0xFF127C58);
const _gold = Color(0xFFF2B705);

/// An extra choice in the navigation banner's menu.
class NavigationBannerAction {
  const NavigationBannerAction({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// Top banner. [arrowDegrees] turns the arrow towards the next part of the
/// route, relative to the way the map is facing.
class NavigationBanner extends StatelessWidget {
  const NavigationBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onClose,
    this.arrowDegrees = 0,
    this.nearby = false,
    this.loading = false,
    this.menuActions = const [],
    this.modeIcon,
  });

  final String title;
  final String subtitle;

  /// The travel mode's icon, before the subtitle.
  final IconData? modeIcon;
  final VoidCallback onClose;
  final double arrowDegrees;
  final bool nearby;
  final bool loading;

  /// Extra choices in a menu next to the close button. With none (the
  /// default), there is no menu button.
  final List<NavigationBannerAction> menuActions;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [_deepGreen, _green]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: nearby ? const Color(0xFFFFD45C) : Colors.white.withValues(alpha: 0.25), width: nearby ? 2 : 1),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: nearby ? const Color(0xFFFFD45C) : Colors.white.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: loading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                  )
                : nearby
                    ? const Icon(Icons.flag_rounded, color: _deepGreen, size: 24)
                    : AnimatedRotation(
                        turns: arrowDegrees / 360,
                        duration: const Duration(milliseconds: 400),
                        child: const Icon(Icons.navigation_rounded, color: Colors.white, size: 26),
                      ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    if (modeIcon != null) ...[
                      Icon(modeIcon, size: 15, color: Colors.white.withValues(alpha: 0.85)),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (menuActions.isNotEmpty)
            PopupMenuButton<int>(
              tooltip: 'More options',
              icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
              onSelected: (index) => menuActions[index].onTap(),
              itemBuilder: (context) => [
                for (var i = 0; i < menuActions.length; i++)
                  PopupMenuItem<int>(
                    value: i,
                    child: Row(
                      children: [
                        Icon(menuActions[i].icon, size: 20, color: _green),
                        const SizedBox(width: 12),
                        Text(menuActions[i].label),
                      ],
                    ),
                  ),
              ],
            ),
          IconButton(
            tooltip: 'End navigation',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Bottom-left card: distance and travel time left.
class NavDistanceCard extends StatelessWidget {
  const NavDistanceCard({
    super.key,
    required this.distance,
    required this.time,
    this.straightLine = false,
    this.icon = Icons.directions_walk_rounded,
  });

  final String distance;
  final String time;
  final bool straightLine;

  /// The travel mode's icon.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: _green, size: 28),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  distance,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF10231D)),
                ),
                Text(
                  straightLine ? '~$time · direct line' : '~$time',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF4B5F58)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom card shown when the player is close to the destination.
class NearbyPlaceCard extends StatelessWidget {
  const NearbyPlaceCard({
    super.key,
    required this.name,
    required this.category,
    required this.icon,
    required this.distance,
    required this.description,
    required this.buttonLabel,
    required this.onPressed,
    this.thumb,
  });

  final String name;
  final String category;
  final IconData icon;
  final String distance;
  final String description;
  final String buttonLabel;
  final VoidCallback onPressed;
  final Uint8List? thumb;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 20, offset: const Offset(0, 6))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  // A little smaller on narrow phones to leave room for the text.
                  width: AppLayout.isCompact(context) ? 72 : 92,
                  height: AppLayout.isCompact(context) ? 72 : 92,
                  child: thumb != null
                      ? Image.memory(thumb!, fit: BoxFit.cover, gaplessPlayback: true)
                      : Container(
                          color: const Color(0xFFE3F6ED),
                          child: Icon(icon, color: _green, size: 40),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5, color: Color(0xFF10231D))),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(icon, size: 15, color: _green),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            category,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _green),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Icon(Icons.star_rounded, size: 15, color: _gold),
                        const SizedBox(width: 3),
                        Text(distance, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF4B5F58))),
                      ],
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, height: 1.35, color: Color(0xFF4B5F58)),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(buttonLabel, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Driving, close to the place: park, then walk the last part.
class ParkAndWalkCard extends StatelessWidget {
  const ParkAndWalkCard({
    super.key,
    required this.name,
    required this.distance,
    required this.onWalk,
  });

  final String name;
  final String distance;
  final VoidCallback onWalk;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 20, offset: const Offset(0, 6))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: const Color(0xFFE3F6ED), borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.local_parking_rounded, color: _green, size: 30),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'You’re close. Park and walk the rest of the way',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, height: 1.3, color: Color(0xFF10231D)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$name is $distance away',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF4B5F58)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onWalk,
              icon: const Icon(Icons.directions_walk_rounded, color: Colors.white, size: 20),
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              label: const Text(
                'Walk the rest of the way',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom-left chip outside navigation: the player's avatar and the place
/// they're nearest to.
class PlayerPlaceChip extends StatelessWidget {
  const PlayerPlaceChip({
    super.key,
    required this.photoBase64,
    required this.initial,
    required this.avatarColor,
    required this.place,
  });

  final String? photoBase64;
  final String initial;
  final Color avatarColor;
  final String place;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 5, 16, 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(color: _green, shape: BoxShape.circle),
            child: UserAvatar(photoBase64: photoBase64, initial: initial, backgroundColor: avatarColor, radius: 18),
          ),
          const SizedBox(width: 10),
          // Flexible so the chip shrinks on narrow phones instead of
          // running under the My-location button.
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('You', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF10231D))),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: Text(
                    place,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF4B5F58)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen celebration when the player reaches the destination.
class DiscoveryOverlay extends StatefulWidget {
  const DiscoveryOverlay({
    super.key,
    required this.name,
    required this.icon,
    required this.firstTime,
    required this.message,
    required this.onContinue,
    this.thumb,
    this.rewardText,
    this.primaryLabel,
    this.onPrimary,
    this.continueLabel = 'Continue',
  });

  final String name;
  final IconData icon;
  final bool firstTime;

  /// The outlined button under the primary one.
  final String continueLabel;
  final String message;
  final VoidCallback onContinue;
  final Uint8List? thumb;

  /// e.g. "Up to +120 XP waiting here" -- only real quest XP, never invented.
  final String? rewardText;
  final String? primaryLabel;
  final VoidCallback? onPrimary;

  @override
  State<DiscoveryOverlay> createState() => _DiscoveryOverlayState();
}

class _DiscoveryOverlayState extends State<DiscoveryOverlay> with TickerProviderStateMixin {
  late final AnimationController _confetti;
  late final AnimationController _pop;

  @override
  void initState() {
    super.initState();
    _confetti = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
    _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();
  }

  @override
  void dispose() {
    _confetti.dispose();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pop = CurvedAnimation(parent: _pop, curve: Curves.easeOutBack);
    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.35),
                  radius: 1.1,
                  colors: [const Color(0xFF1E7A57).withValues(alpha: 0.96), const Color(0xFF07291D).withValues(alpha: 0.97)],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _confetti,
                builder: (context, _) => CustomPaint(painter: _ConfettiPainter(_confetti.value)),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Short screens get a smaller medallion; whatever is still
                // too tall (landscape, large text) scrolls instead of overflowing.
                final medal = constraints.maxHeight < 620 ? 0.75 : 1.0;
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight - 12),
                    child: IntrinsicHeight(
                      child: Column(
                        children: [
                          const Spacer(flex: 2),
                          ScaleTransition(
                            scale: pop,
                            child: SizedBox(
                              width: 260 * medal,
                              height: 230 * medal,
                              child: FittedBox(
                                child: SizedBox(
                                  width: 260,
                                  height: 230,
                                  child: Stack(
                                    alignment: Alignment.topCenter,
                                    children: [
                                      // Gold medallion with the place's photo.
                                      Container(
                                        width: 190,
                                        height: 190,
                                        padding: const EdgeInsets.all(7),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: const LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [Color(0xFFFFE08A), Color(0xFFE2A400), Color(0xFFFFD45C)],
                                          ),
                                          boxShadow: [BoxShadow(color: const Color(0xFFFFD45C).withValues(alpha: 0.5), blurRadius: 40, spreadRadius: 4)],
                                        ),
                                        child: ClipOval(
                                          child: widget.thumb != null
                                              ? Image.memory(widget.thumb!, fit: BoxFit.cover)
                                              : Container(
                                                  color: const Color(0xFFE3F6ED),
                                                  child: Icon(widget.icon, color: _green, size: 80),
                                                ),
                                        ),
                                      ),
                                      // Ribbon banner across the bottom of the medallion.
                                      Positioned(
                                        top: 160,
                                        child: Container(
                                          constraints: const BoxConstraints(maxWidth: 260),
                                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                                          decoration: BoxDecoration(
                                            gradient: const LinearGradient(colors: [Color(0xFFE2A400), Color(0xFFFFD45C), Color(0xFFE2A400)]),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: const Color(0xFFFFF3C4), width: 1.5),
                                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))],
                                          ),
                                          // Stays inside the medallion's width with large text.
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              widget.firstTime ? 'Location Discovered!' : 'You’ve Arrived!',
                                              maxLines: 1,
                                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: _deepGreen, fontStyle: FontStyle.italic),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            widget.name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 24),
                          ),
                          if (widget.rewardText != null) ...[
                            const SizedBox(height: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, color: Color(0xFFFFD45C), size: 26),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    widget.rewardText!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Color(0xFFFFD45C), fontWeight: FontWeight.w900, fontSize: 17),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 18),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                            child: Text(
                              widget.message,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 14, height: 1.45, color: Color(0xFF30423C)),
                            ),
                          ),
                          const Spacer(flex: 3),
                          if (widget.primaryLabel != null && widget.onPrimary != null) ...[
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: widget.onPrimary,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _gold,
                                  padding: const EdgeInsets.symmetric(vertical: 15),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                ),
                                child: Text(widget.primaryLabel!, style: const TextStyle(color: _deepGreen, fontWeight: FontWeight.w900, fontSize: 16)),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton(
                              onPressed: widget.onContinue,
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Colors.white, width: 1.6),
                                padding: const EdgeInsets.symmetric(vertical: 15),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                              ),
                              child: Text(widget.continueLabel, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);

  final double t;

  static const _colors = [
    Color(0xFFFFD45C),
    Color(0xFF34D399),
    Color(0xFF60A5FA),
    Color(0xFFF472B6),
    Color(0xFFFFFFFF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7); // same pieces every frame; only time moves them
    for (var i = 0; i < 46; i++) {
      final x0 = random.nextDouble();
      final speed = 1 + random.nextInt(2); // whole laps per loop keeps it seamless
      final phase = random.nextDouble();
      final spin = (random.nextDouble() - 0.5) * 12;
      final w = 5 + random.nextDouble() * 6;
      final color = _colors[i % _colors.length];
      final y = ((t * speed + phase) % 1.0) * (size.height + 40) - 20;
      final x = x0 * size.width + math.sin((t * speed + phase) * math.pi * 4) * 16;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(spin * (t * speed + phase) * math.pi);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.5), const Radius.circular(1.5)),
        Paint()..color = color.withValues(alpha: 0.9),
      );
      canvas.restore();
    }
    // A few twinkling stars.
    for (var i = 0; i < 8; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height * 0.5;
      final v = (math.sin((t * 6 + i / 8) * math.pi * 2) + 1) / 2;
      final r = 4 + 6 * v;
      final star = Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x, y, x + r, y)
        ..quadraticBezierTo(x, y, x, y + r)
        ..quadraticBezierTo(x, y, x - r, y)
        ..quadraticBezierTo(x, y, x, y - r)
        ..close();
      canvas.drawPath(star, Paint()..color = const Color(0xFFFFE08A).withValues(alpha: 0.4 + 0.6 * v));
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => oldDelegate.t != t;
}
