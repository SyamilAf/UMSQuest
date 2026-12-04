import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../services/memory_album_service.dart';
import '../theme/app_colors.dart';
import '../widgets/preparing_photo.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Asks for an optional caption. Returns null if cancelled.
Future<String?> askForCaption(BuildContext context, {String initial = '', String title = 'Add a caption'}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 120,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Optional'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(controller.text), child: const Text('Save')),
      ],
    ),
  );
}

/// The Memory Album reward: a grid of the player's saved photos, newest
/// first. Photos come from photo challenges (offered right after one is
/// completed) or are added here from the camera or gallery.
class MemoryAlbumScreen extends StatefulWidget {
  const MemoryAlbumScreen({super.key});

  @override
  State<MemoryAlbumScreen> createState() => _MemoryAlbumScreenState();
}

class _MemoryAlbumScreenState extends State<MemoryAlbumScreen> {
  final MemoryAlbumService _albumService = MemoryAlbumService();

  bool _loading = true;
  bool _adding = false;
  String? _error;
  int _capacity = 0;
  List<MemoryPhoto> _photos = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([_albumService.capacityFor(userId), _albumService.fetchPhotos(userId)]);
      if (!mounted) return;
      setState(() {
        _capacity = results[0] as int;
        _photos = results[1] as List<MemoryPhoto>;
      });
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not load your album: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addPhoto() async {
    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null || _adding) return;
    if (_photos.length >= _capacity) {
      _showMessage('Your album is full. Delete a photo to make room.');
      return;
    }

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    XFile? file;
    try {
      file = await ImagePicker().pickImage(source: source, maxWidth: albumPickEdge, maxHeight: albumPickEdge, imageQuality: 90);
    } catch (error) {
      _showMessage('Could not open ${source == ImageSource.camera ? 'the camera' : 'your gallery'}: $error');
      return;
    }
    if (file == null || !mounted) return;

    final caption = await askForCaption(context);
    if (caption == null || !mounted) return;

    final picked = file;
    setState(() => _adding = true);
    try {
      final photo = await runPreparingPhoto(
        context,
        () async => _albumService.addPhoto(
          userId: userId,
          source: await picked.readAsBytes(),
          capacity: _capacity,
          caption: caption,
        ),
      );
      if (mounted) setState(() => _photos = [photo, ..._photos]);
      _showMessage('Added to your album.');
    } on StateError catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Could not add the photo: $error');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _openViewer(int index) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => _PhotoViewerScreen(photos: _photos, initialIndex: index)),
    );
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final full = _capacity > 0 && _photos.length >= _capacity;

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 16, 18),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Memory Album', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                          if (!_loading)
                            Text(
                              '${_photos.length} of $_capacity photos',
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13),
                            ),
                        ],
                      ),
                    ),
                    if (_capacity > 0)
                      IconButton(
                        tooltip: 'Add a photo',
                        onPressed: _adding || full ? null : _addPhoto,
                        icon: _adding
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Icon(Icons.add_a_photo_outlined, color: full ? Colors.white38 : Colors.white),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (!_loading && _capacity > 0)
            ClipRRect(
              child: LinearProgressIndicator(
                value: (_photos.length / _capacity).clamp(0, 1).toDouble(),
                minHeight: 4,
                backgroundColor: colors.progressTrack,
                valueColor: AlwaysStoppedAnimation(full ? const Color(0xFFF59E0B) : AppColors.brandGreen),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: colors.errorText)),
                        ),
                      )
                    : _capacity == 0
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                'Claim a Memory Album reward to start keeping your quest photos.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600),
                              ),
                            ),
                          )
                        : _photos.isEmpty
                            // Scrolls on short screens (landscape, large text).
                            ? Center(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(32),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.photo_album_outlined, size: 56, color: colors.iconMuted),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Your album is empty',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'After you finish a photo challenge, you can save the photo here. You can also add your own.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: colors.textSecondary, height: 1.4),
                                      ),
                                      const SizedBox(height: 16),
                                      ElevatedButton.icon(
                                        onPressed: _adding ? null : _addPhoto,
                                        icon: const Icon(Icons.add_a_photo_outlined, color: Colors.white, size: 18),
                                        label: const Text('Add a photo', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.brandGreen,
                                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: _load,
                                child: GridView.builder(
                                  padding: const EdgeInsets.all(12),
                                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 3,
                                    mainAxisSpacing: 6,
                                    crossAxisSpacing: 6,
                                  ),
                                  itemCount: _photos.length,
                                  itemBuilder: (context, index) {
                                    final photo = _photos[index];
                                    final bytes = photo.thumbBytes;
                                    return InkWell(
                                      onTap: () => _openViewer(index),
                                      borderRadius: BorderRadius.circular(12),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            bytes != null
                                                ? Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true)
                                                : Container(color: colors.progressTrack),
                                            if (photo.questName != null)
                                              Positioned(
                                                left: 4,
                                                bottom: 4,
                                                child: Container(
                                                  padding: const EdgeInsets.all(3),
                                                  decoration: BoxDecoration(
                                                    color: Colors.black.withValues(alpha: 0.45),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: const Icon(Icons.flag, size: 11, color: Colors.white),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen photos with their quest, place, date and caption. Returns
/// true when something changed (caption edited or photo deleted).
class _PhotoViewerScreen extends StatefulWidget {
  const _PhotoViewerScreen({required this.photos, required this.initialIndex});
  final List<MemoryPhoto> photos;
  final int initialIndex;

  @override
  State<_PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<_PhotoViewerScreen> {
  final MemoryAlbumService _albumService = MemoryAlbumService();
  late final PageController _controller = PageController(initialPage: widget.initialIndex);
  late List<MemoryPhoto> _photos = [...widget.photos];
  late int _index = widget.initialIndex;
  bool _changed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _editCaption() async {
    final photo = _photos[_index];
    final caption = await askForCaption(context, initial: photo.caption, title: 'Caption');
    if (caption == null || !mounted) return;
    try {
      await _albumService.updateCaption(photo, caption);
      setState(() {
        _changed = true;
        _photos[_index] = MemoryPhoto(
          id: photo.id,
          userId: photo.userId,
          questId: photo.questId,
          questName: photo.questName,
          locationName: photo.locationName,
          caption: caption.trim(),
          takenAt: photo.takenAt,
          thumb: photo.thumb,
        );
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save the caption: $error')));
    }
  }

  Future<void> _delete() async {
    final photo = _photos[_index];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Delete this photo?'),
        content: const Text('It will be removed from your album for good.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _albumService.deletePhoto(photo);
      _changed = true;
      if (_photos.length == 1) {
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _photos = [..._photos]..removeAt(_index);
        if (_index >= _photos.length) _index = _photos.length - 1;
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not delete the photo: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photos[_index];
    final details = [
      if (photo.questName != null) photo.questName!,
      if (photo.locationName != null && photo.locationName!.isNotEmpty) photo.locationName!,
      _shortDate(photo.takenAt),
    ].join(' · ');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop(_changed)),
          title: Text('${_index + 1} / ${_photos.length}', style: const TextStyle(fontSize: 15)),
          actions: [
            IconButton(tooltip: 'Caption', icon: const Icon(Icons.edit_outlined), onPressed: _editCaption),
            IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _photos.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final p = _photos[i];
                  return FutureBuilder(
                    future: _albumService.fetchImage(p),
                    builder: (context, snapshot) {
                      final bytes = snapshot.data ?? p.thumbBytes;
                      if (bytes == null) {
                        return const Center(child: CircularProgressIndicator(color: Colors.white));
                      }
                      return InteractiveViewer(
                        maxScale: 4,
                        child: Center(child: Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true)),
                      );
                    },
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (photo.caption.isNotEmpty) ...[
                        Text(photo.caption, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                      ],
                      Text(details, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12.5)),
                    ],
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
