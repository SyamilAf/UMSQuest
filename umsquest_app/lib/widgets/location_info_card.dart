import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../models/location_photo.dart';
import '../screens/location_gallery_screen.dart';
import '../services/locations_service.dart';
import '../theme/app_colors.dart';

/// The information card shown when a building/landmark marker is tapped.
/// Everything on it comes from the admin portal's Location Management:
/// cover photo (+ photo gallery), category, opening hours, address, short +
/// full description, tags, and the quests that take place at this location.
///
/// Photos: the cover is the big image; a strip of up to 4 more photos sits
/// under it ("+N" on the last one when there are more). Tapping any of them
/// opens the full-screen LocationGalleryScreen.
class LocationInfoCard extends StatefulWidget {
  const LocationInfoCard({
    super.key,
    required this.location,
    this.quests = const [],
    this.locationsService,
    this.onQuestTap,
    this.onNavigate,
  });

  final CampusLocation location;

  /// Quests at this location (already filtered for this player by the map).
  final List<CampusQuest> quests;

  /// Shared with the map screen so full-size photos are cached once.
  final LocationsService? locationsService;
  final ValueChanged<CampusQuest>? onQuestTap;

  /// Starts walking navigation to this place (the map closes the card first).
  final VoidCallback? onNavigate;

  @override
  State<LocationInfoCard> createState() => _LocationInfoCardState();
}

class _LocationInfoCardState extends State<LocationInfoCard> {
  Uint8List? _thumb;
  Uint8List? _fullImage;
  List<LocationPhoto> _gallery = const [];
  bool _showFullDescription = false;
  LocationsService? _ownService;

  LocationsService get _service => widget.locationsService ?? (_ownService ??= LocationsService());

  @override
  void initState() {
    super.initState();
    _thumb = widget.location.coverThumbBytes;
    if (widget.location.hasCoverImage) _loadFullImage();
    if (widget.location.galleryCount > 0) _loadGallery();
  }

  Future<void> _loadFullImage() async {
    try {
      final bytes = await _service.fetchCoverImage(widget.location.id);
      if (mounted && bytes != null) setState(() => _fullImage = bytes);
    } catch (_) {
      // The thumbnail (if any) stays on screen; nothing else to do.
    }
  }

  Future<void> _loadGallery() async {
    try {
      final photos = await _service.fetchGalleryPhotos(widget.location.id);
      if (mounted) setState(() => _gallery = photos);
    } catch (_) {
      // The card still works with just the cover.
    }
  }

  bool get _hasCover => _thumb != null || _fullImage != null;

  /// Cover first, then the gallery -- the order the admin set.
  List<GalleryPhotoItem> get _viewerPhotos => [
        if (_hasCover)
          GalleryPhotoItem(
            key: 'cover',
            thumb: _thumb ?? _fullImage,
            loadFull: _fullImage != null
                ? () async => _fullImage
                : (widget.location.hasCoverImage ? () => _service.fetchCoverImage(widget.location.id) : null),
          ),
        for (final photo in _gallery)
          GalleryPhotoItem(
            key: photo.id,
            thumb: photo.thumbBytes,
            loadFull: () => _service.fetchGalleryImage(photo.id),
            caption: photo.caption,
          ),
      ];

  void _openGallery(int index) {
    final photos = _viewerPhotos;
    if (photos.isEmpty) return;
    LocationGalleryScreen.open(context, title: widget.location.name, photos: photos, initialIndex: index);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final location = widget.location;
    final category = location.categoryInfo;
    final photos = _viewerPhotos;
    final morePhotos = photos.length > 1 ? photos.sublist(1) : const <GalleryPhotoItem>[];

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: Container(
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: colors.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                if (photos.isNotEmpty) ...[
                  GestureDetector(
                    onTap: () => _openGallery(0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (_hasCover) ...[
                              if (_thumb != null) Image.memory(_thumb!, fit: BoxFit.cover, gaplessPlayback: true),
                              // The sharp full-size photo fades in over the thumbnail.
                              AnimatedOpacity(
                                opacity: _fullImage != null ? 1 : 0,
                                duration: const Duration(milliseconds: 300),
                                child: _fullImage != null
                                    ? Image.memory(_fullImage!, fit: BoxFit.cover, gaplessPlayback: true)
                                    : const SizedBox.shrink(),
                              ),
                            ] else if (photos.first.thumb != null)
                              // No cover set: the first gallery photo takes its place.
                              Image.memory(photos.first.thumb!, fit: BoxFit.cover, gaplessPlayback: true),
                            if (photos.length > 1)
                              Positioned(
                                right: 10,
                                bottom: 10,
                                child: _PhotoCountBadge(count: photos.length),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (morePhotos.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _PhotoStrip(
                      photos: morePhotos,
                      colors: colors,
                      onTap: (i) => _openGallery(i + 1),
                    ),
                  ],
                  const SizedBox(height: 14),
                ],

                Row(
                  children: [
                    Icon(category.icon, size: 15, color: AppColors.brandGreen),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        category.label,
                        style: TextStyle(
                          color: AppColors.brandGreen,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  location.name,
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: colors.textPrimary),
                ),

                if (location.openingHours.isNotEmpty || location.address.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  if (location.openingHours.isNotEmpty)
                    _MetaRow(icon: Icons.schedule, text: location.openingHours, colors: colors),
                  if (location.address.isNotEmpty)
                    _MetaRow(icon: Icons.place_outlined, text: location.address, colors: colors),
                ],

                if (location.description.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    location.description,
                    style: TextStyle(fontSize: 14, height: 1.45, color: colors.textPrimary),
                  ),
                ],

                if (location.fullDescription.isNotEmpty) ...[
                  if (_showFullDescription) ...[
                    const SizedBox(height: 8),
                    Text(
                      location.fullDescription,
                      style: TextStyle(fontSize: 13.5, height: 1.5, color: colors.textSecondary),
                    ),
                  ],
                  TextButton(
                    onPressed: () => setState(() => _showFullDescription = !_showFullDescription),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 36),
                      foregroundColor: AppColors.brandGreen,
                    ),
                    child: Text(
                      _showFullDescription ? 'Show less' : 'Read more',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],

                if (location.tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: location.tags.map((tag) => _TagChip(tag: tag, colors: colors)).toList(),
                  ),
                ],

                if (widget.quests.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text(
                    'Quests here',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: colors.textPrimary),
                  ),
                  const SizedBox(height: 8),
                  ...widget.quests.map(
                    (quest) => _QuestRow(
                      quest: quest,
                      colors: colors,
                      onTap: widget.onQuestTap == null ? null : () => widget.onQuestTap!(quest),
                    ),
                  ),
                ],

                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: widget.onNavigate ?? () => Navigator.of(context).pop(),
                    icon: Icon(widget.onNavigate != null ? Icons.navigation_rounded : Icons.close_rounded, color: Colors.white, size: 20),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandGreen,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    label: Text(
                      widget.onNavigate != null ? 'Navigate' : 'Close',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.icon, required this.text, required this.colors});

  final IconData icon;
  final String text;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: colors.textSecondary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 13, color: colors.textSecondary, height: 1.3)),
          ),
        ],
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.tag, required this.colors});

  final String tag;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final isEco = tag.toLowerCase() == 'ecocampus';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.cardBackgroundSubtle,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isEco) ...[
            const Icon(Icons.eco, size: 13, color: AppColors.brandGreenBright),
            const SizedBox(width: 4),
          ],
          Text(
            tag,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.brandGreen),
          ),
        ],
      ),
    );
  }
}

class _QuestRow extends StatelessWidget {
  const _QuestRow({required this.quest, required this.colors, this.onTap});

  final CampusQuest quest;
  final AppColors colors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final completed = quest.state == 'completed';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.cardBackgroundSubtle,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(
                  completed ? Icons.check_circle : Icons.flag,
                  size: 18,
                  color: completed ? AppColors.brandGreenBright : AppColors.brandGreen,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    quest.name,
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: colors.textPrimary),
                  ),
                ),
                Text(
                  completed ? 'Done' : '+${quest.points}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: completed ? colors.textSecondary : const Color(0xFFD97706),
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 18, color: colors.textMuted),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoCountBadge extends StatelessWidget {
  const _PhotoCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.photo_library_outlined, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            '$count',
            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

/// Up to 4 square previews under the cover; the 4th shows "+N" when there
/// are more photos than fit.
class _PhotoStrip extends StatelessWidget {
  const _PhotoStrip({required this.photos, required this.colors, required this.onTap});

  final List<GalleryPhotoItem> photos;
  final AppColors colors;
  final ValueChanged<int> onTap;

  static const int _visible = 4;

  @override
  Widget build(BuildContext context) {
    final extra = photos.length - _visible;
    return Row(
      children: [
        for (var i = 0; i < _visible; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: i < photos.length
                ? GestureDetector(
                    onTap: () => onTap(i),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (photos[i].thumb != null)
                              Image.memory(photos[i].thumb!, fit: BoxFit.cover, gaplessPlayback: true)
                            else
                              Container(color: colors.cardBackgroundSubtle),
                            if (i == _visible - 1 && extra > 0)
                              Container(
                                color: Colors.black.withValues(alpha: 0.5),
                                alignment: Alignment.center,
                                child: Text(
                                  '+$extra',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  )
                // Keeps the squares the same size when there are fewer than 4.
                : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }
}
