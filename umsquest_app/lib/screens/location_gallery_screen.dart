import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

/// One photo in the viewer: the small thumbnail is shown straight away, and
/// the full-size image (loadFull) replaces it as soon as it has downloaded.
class GalleryPhotoItem {
  final String key;
  final Uint8List? thumb;
  final Future<Uint8List?> Function()? loadFull;
  final String caption;

  const GalleryPhotoItem({
    required this.key,
    this.thumb,
    this.loadFull,
    this.caption = '',
  });
}

/// Full-screen photo viewer for a location: the cover photo first, then the
/// gallery. Swipe between photos, pinch to zoom, tap a thumbnail to jump.
class LocationGalleryScreen extends StatefulWidget {
  const LocationGalleryScreen({
    super.key,
    required this.title,
    required this.photos,
    this.initialIndex = 0,
  });

  final String title;
  final List<GalleryPhotoItem> photos;
  final int initialIndex;

  /// Opens the viewer with a quick fade, on top of whatever is showing
  /// (including the location card's bottom sheet, which stays underneath).
  static Future<void> open(
    BuildContext context, {
    required String title,
    required List<GalleryPhotoItem> photos,
    int initialIndex = 0,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, __, ___) => LocationGalleryScreen(
          title: title,
          photos: photos,
          initialIndex: initialIndex,
        ),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  State<LocationGalleryScreen> createState() => _LocationGalleryScreenState();
}

class _LocationGalleryScreenState extends State<LocationGalleryScreen> {
  late final PageController _pageController;
  final ScrollController _stripController = ScrollController();
  final Map<String, Uint8List?> _full = {};
  final Set<String> _loading = {};
  late int _index;
  bool _zoomed = false;

  static const double _stripItem = 56;
  static const double _stripGap = 8;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.photos.length - 1).toInt();
    _pageController = PageController(initialPage: _index);
    _loadAround(_index);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollStripTo(_index, animate: false));
  }

  @override
  void dispose() {
    _pageController.dispose();
    _stripController.dispose();
    super.dispose();
  }

  /// Loads the current photo and the next one, so swiping feels instant.
  void _loadAround(int index) {
    for (final i in [index, index + 1]) {
      if (i < 0 || i >= widget.photos.length) continue;
      final photo = widget.photos[i];
      if (photo.loadFull == null || _full.containsKey(photo.key) || _loading.contains(photo.key)) continue;
      _loading.add(photo.key);
      photo.loadFull!().then((bytes) {
        if (mounted) setState(() => _full[photo.key] = bytes);
      }).catchError((_) {
        if (mounted) setState(() => _full[photo.key] = null);
      });
    }
  }

  void _scrollStripTo(int index, {bool animate = true}) {
    if (!_stripController.hasClients) return;
    final viewport = _stripController.position.viewportDimension;
    final target = (index * (_stripItem + _stripGap)) - (viewport - _stripItem) / 2;
    final offset = target.clamp(0.0, _stripController.position.maxScrollExtent);
    if (animate) {
      _stripController.animateTo(offset, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    } else {
      _stripController.jumpTo(offset);
    }
  }

  void _onPageChanged(int index) {
    setState(() {
      _index = index;
      _zoomed = false;
    });
    _loadAround(index);
    _scrollStripTo(index);
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    final current = photos[_index];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            PageView.builder(
              controller: _pageController,
              // While zoomed in, a horizontal drag pans the photo instead of
              // switching to the next one.
              physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
              itemCount: photos.length,
              onPageChanged: _onPageChanged,
              itemBuilder: (_, i) {
                final photo = photos[i];
                return _ZoomablePhoto(
                  key: ValueKey(photo.key),
                  bytes: _full[photo.key] ?? photo.thumb,
                  isSharp: _full[photo.key] != null,
                  onZoomChanged: (zoomed) {
                    if (i == _index && zoomed != _zoomed) setState(() => _zoomed = zoomed);
                  },
                );
              },
            ),

            // Top bar: close, location name, counter.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x99000000), Color(0x00000000)],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 16, 12),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const AppIcon(Icons.close, color: Colors.white),
                          style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.14)),
                          tooltip: tr('Close', 'Tutup'),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          '${_index + 1} / ${photos.length}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Bottom: caption + thumbnail strip.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xB3000000), Color(0x00000000)],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 28, bottom: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (current.caption.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                            child: Text(
                              current.caption,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        if (photos.length > 1)
                          SizedBox(
                            height: _stripItem,
                            child: ListView.separated(
                              controller: _stripController,
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: photos.length,
                              separatorBuilder: (_, __) => const SizedBox(width: _stripGap),
                              itemBuilder: (_, i) => _StripThumb(
                                bytes: photos[i].thumb ?? _full[photos[i].key],
                                selected: i == _index,
                                onTap: () => _pageController.animateToPage(
                                  i,
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeOutCubic,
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
          ],
        ),
      ),
    );
  }
}

/// A single photo with pinch-to-zoom (and double-tap to zoom in/out).
class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({super.key, required this.bytes, required this.isSharp, required this.onZoomChanged});

  final Uint8List? bytes;
  final bool isSharp;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> {
  final TransformationController _controller = TransformationController();
  TapDownDetails? _doubleTapDetails;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final zoomed = _controller.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _zoomed) {
        _zoomed = zoomed;
        widget.onZoomChanged(zoomed);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    if (_zoomed) {
      _controller.value = Matrix4.identity();
      return;
    }
    final position = _doubleTapDetails?.localPosition ?? Offset.zero;
    const scale = 2.5;
    // Zoom in around the tapped point (set directly so it works on every
    // Flutter version, whatever Matrix4 helpers it has).
    _controller.value = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, -position.dx * (scale - 1))
      ..setEntry(1, 3, -position.dy * (scale - 1));
  }

  @override
  Widget build(BuildContext context) {
    final bytes = widget.bytes;
    if (bytes == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.brandGreenBright));
    }
    return GestureDetector(
      onDoubleTapDown: (details) => _doubleTapDetails = details,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _controller,
        minScale: 1,
        maxScale: 4,
        child: SizedBox.expand(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Image.memory(
              bytes,
              key: ValueKey(widget.isSharp),
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}

class _StripThumb extends StatelessWidget {
  const _StripThumb({required this.bytes, required this.selected, required this.onTap});

  final Uint8List? bytes;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.brandGreenBright : Colors.transparent,
            width: 2,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Opacity(
            opacity: selected ? 1 : 0.55,
            child: bytes != null
                ? Image.memory(bytes!, fit: BoxFit.cover, gaplessPlayback: true)
                : Container(color: Colors.white12),
          ),
        ),
      ),
    );
  }
}
