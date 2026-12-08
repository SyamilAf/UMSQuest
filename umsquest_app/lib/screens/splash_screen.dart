import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/app_layout.dart';
import '../widgets/campus_scene.dart';
import '../models/localized_text.dart';

/// The game-style loading screen shown when the app starts: the animated
/// campus, the UMSQuest badge and a "Loading your adventure" progress ring
/// with rotating tips.
///
/// It stays up for a short minimum time and until [ready] is true (sign-in
/// has been restored), then calls [onFinished] once.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.ready, required this.onFinished});

  final bool ready;
  final VoidCallback onFinished;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  static List<String> get _tips => [
        tr('Tip: GPS quests unlock when you are near the place.', 'Tip: Misi GPS dibuka apabila anda berada berhampiran tempatnya.'),
        tr('Tip: Complete daily quests to keep earning points.', 'Tip: Selesaikan misi harian untuk terus mengumpul mata.'),
        tr('Tip: Spend your points on rewards like avatar frames.', 'Tip: Tebus ganjaran seperti bingkai avatar dengan mata anda.'),
        tr('Tip: Climb the leaderboard in seasonal events.', 'Tip: Naikkan kedudukan anda dalam acara bermusim.'),
        tr('Tip: Badges unlock as you explore more of campus.', 'Tip: Lencana dibuka apabila anda meneroka lebih banyak kawasan kampus.'),
      ];

  late final AnimationController _progress;
  late final AnimationController _intro;
  Timer? _tipTimer;
  int _tip = 0;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _tip = math.Random().nextInt(_tips.length);
    _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
    _progress = AnimationController(vsync: this, duration: const Duration(milliseconds: 2500))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _maybeFinish();
      })
      ..forward();
    _tipTimer = Timer.periodic(const Duration(milliseconds: 1600), (_) {
      if (mounted) setState(() => _tip = (_tip + 1) % _tips.length);
    });
  }

  @override
  void didUpdateWidget(covariant SplashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready && !oldWidget.ready) _maybeFinish();
  }

  void _maybeFinish() {
    if (_finished || !widget.ready || !_progress.isCompleted) return;
    _finished = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _tipTimer?.cancel();
    _progress.dispose();
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pop = CurvedAnimation(parent: _intro, curve: Curves.easeOutBack);
    final fade = CurvedAnimation(parent: _intro, curve: Curves.easeOut);
    // Short screens (iPhone SE 1st gen, phones in landscape): smaller gaps.
    final gap = AppLayout.isShort(context) ? 12.0 : 28.0;

    return Scaffold(
      backgroundColor: const Color(0xFF8FD3EA),
      // expand: fill the whole screen. Without it the Stack took the width
      // of its widest text (about 370 px), so on phones wider than that the
      // campus scene stopped short, leaving a sky-blue strip on the right.
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: CampusScene(horizon: 0.55, zoom: 1.22)),
          SafeArea(
            // Fills the screen like before; only scrolls when the screen is
            // too short for everything (e.g. a phone in landscape).
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        SizedBox(height: gap),
                        ScaleTransition(scale: pop, child: const UmsQuestLogo(size: 80)),
                        FadeTransition(
                          opacity: fade,
                          child: Column(
                            children: [
                              const FittedBox(child: UmsQuestWordmark(fontSize: 46)),
                              const SizedBox(height: 6),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 24),
                                child: Text(
                                  tr('Explore UMS. Earn Rewards. Be Part of the Journey.', 'Terokai UMS. Raih Ganjaran. Jadilah Sebahagian daripada Perjalanan.'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Color(0xFF0F5A43),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    shadows: [Shadow(color: Color(0xCCFFFFFF), blurRadius: 6)],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        SizedBox(height: gap),
                        FadeTransition(opacity: fade, child: _loadingCard()),
                        SizedBox(height: gap),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _loadingCard() {
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, _) {
        // Hold just short of full until sign-in is ready.
        final eased = Curves.easeInOut.transform(_progress.value);
        final shown = widget.ready ? eased : math.min(eased, 0.92);
        // Room for a two-line tip at the user's text size, so the tips
        // don't overflow at larger text sizes.
        final tipHeight = MediaQuery.textScalerOf(context).scale(12) * 1.35 * 2 + 2;
        return Container(
          // 270 wide, or less on a very narrow screen.
          width: math.min(270, MediaQuery.sizeOf(context).width - 32),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [BoxShadow(color: const Color(0xFF0B3D2C).withValues(alpha: 0.18), blurRadius: 24, offset: const Offset(0, 8))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 54,
                height: 54,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: shown,
                        strokeWidth: 5,
                        strokeCap: StrokeCap.round,
                        backgroundColor: const Color(0xFFD9EFE4),
                        color: const Color(0xFF16946A),
                      ),
                    ),
                    Text(
                      '${(shown * 100).round()}%',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Color(0xFF0F5A43)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                tr('Loading your adventure...', 'Memuatkan pengembaraan anda...'),
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: Color(0xFF10231D)),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: tipHeight,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  child: Text(
                    _tips[_tip],
                    key: ValueKey(_tip),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, height: 1.35, color: Color(0xFF4B5F58)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
