import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';
import '../widgets/user_avatar.dart';
import '../widgets/profile_banner.dart';
import '../widgets/game_nav_tile.dart' show GameIconTile;
import '../widgets/parchment_card.dart';
import '../widgets/campus_artwork.dart' show CampusContours;
import '../widgets/game_button.dart';
import '../widgets/game_pressable.dart';
import '../widgets/game_header.dart';
import '../utils/friendly_error.dart';
import '../widgets/app_icon.dart';
import '../utils/photo_metadata.dart';
import '../models/localized_text.dart';

/// Lets the user change their display name, bio, and profile photo.
/// Changes here appear on this screen's own Profile, and (name + photo
/// only -- see LeaderboardEntry) on the leaderboard too, since both read
/// from the same underlying profile fields.
///
/// The photo is stored as a small, compressed base64 string directly on
/// the user's Firestore document -- not Firebase Storage -- same
/// reasoning as the photo-mode quest decision: avoids needing the paid
/// Blaze plan. image_picker's own resize/compression options keep it
/// comfortably small.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;

  String? _photoBase64;
  bool _isSaving = false;
  bool _isPickingPhoto = false;

  /// The banner: untouched until the player picks or removes one; then
  /// [_bannerBytes] is the new picture (null: removed), saved with the
  /// rest on "Save Changes".
  bool _bannerChanged = false;
  Uint8List? _bannerBytes;
  bool _isPickingBanner = false;

  @override
  void initState() {
    super.initState();
    final profile = context.read<AuthService>().userProfile;
    _nameController = TextEditingController(text: profile?.displayName ?? '');
    _bioController = TextEditingController(text: profile?.bio ?? '');
    _photoBase64 = profile?.photoBase64;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Where the new picture comes from, or [_Source.remove] when
  /// [canRemove] and the player takes the current one away.
  Future<_Source?> _chooseSource(String title, {bool canRemove = false}) {
    final colors = AppColors.of(context);
    Widget option(BuildContext sheetContext, IconData icon, String label, _Source value, {bool danger = false}) => ListTile(
          minTileHeight: 56,
          leading: AppIcon(icon, color: danger ? colors.errorText : colors.accentText),
          title: Text(label, style: TextStyle(fontWeight: FontWeight.w800, color: danger ? colors.errorText : colors.textPrimary)),
          onTap: () => Navigator.of(sheetContext).pop(value),
        );
    return showModalBottomSheet<_Source>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Center(
              child: Container(width: 40, height: 4, decoration: BoxDecoration(color: colors.cardBorder, borderRadius: BorderRadius.circular(2))),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: colors.textPrimary)),
            ),
            option(sheetContext, Icons.photo_camera_outlined, tr('Take Photo', 'Ambil Foto'), _Source.camera),
            option(sheetContext, Icons.photo_library_outlined, tr('Choose from Gallery', 'Pilih dari Galeri'), _Source.gallery),
            if (canRemove) option(sheetContext, Icons.delete_outline_rounded, tr('Remove banner', 'Buang sepanduk'), _Source.remove, danger: true),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickPhoto() async {
    final choice = await _chooseSource(tr('Profile photo', 'Foto profil'));
    final source = switch (choice) {
      _Source.camera => ImageSource.camera,
      _Source.gallery => ImageSource.gallery,
      _ => null,
    };
    if (source == null) return;

    setState(() => _isPickingPhoto = true);
    try {
      // Deliberately small: keeps the base64 string comfortably within a
      // Firestore field (tens of KB), and this is a small avatar, not a
      // full-resolution photo people will zoom into.
      final photo = await ImagePicker().pickImage(
        source: source,
        maxWidth: 400,
        maxHeight: 400,
        imageQuality: 70,
      );
      if (photo == null) return; // Cancelled.

      // XFile works on Android, iOS and the web alike.
      // Without the hidden metadata (GPS above all): the photo is shown to
      // other players.
      final bytes = stripPhotoMetadata(await photo.readAsBytes());
      setState(() => _photoBase64 = base64Encode(bytes));
    } catch (error) {
      _showMessage(tr('Could not set that photo. ${friendlyError(error)}', 'Foto itu tidak dapat ditetapkan. ${friendlyError(error)}'));
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  /// Whether the header shows a banner right now (saved, or just picked).
  bool _hasBanner(int? savedVersion) => _bannerChanged ? _bannerBytes != null : savedVersion != null;

  Future<void> _pickBanner() async {
    final auth = context.read<AuthService>();
    if (auth.isGuest) {
      _showMessage(tr('Save your progress first to add a banner.', 'Simpan kemajuan anda dahulu untuk menambah sepanduk.'));
      return;
    }
    final choice = await _chooseSource(tr('Profile banner', 'Sepanduk profil'), canRemove: _hasBanner(auth.userProfile?.bannerVersion));
    if (choice == null || !mounted) return;
    if (choice == _Source.remove) {
      setState(() {
        _bannerChanged = true;
        _bannerBytes = null;
      });
      return;
    }

    setState(() => _isPickingBanner = true);
    try {
      // Wide enough to fill a phone's header sharply, small enough to stay
      // well under the banner's size cap (ProfileBannerService).
      final picture = await ImagePicker().pickImage(
        source: choice == _Source.camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 65,
      );
      if (picture == null) return; // Cancelled.
      final bytes = stripPhotoMetadata(await picture.readAsBytes());
      if (!mounted) return;
      setState(() {
        _bannerChanged = true;
        _bannerBytes = bytes;
      });
    } catch (error) {
      _showMessage(tr('Could not set that banner. ${friendlyError(error)}', 'Sepanduk itu tidak dapat ditetapkan. ${friendlyError(error)}'));
    } finally {
      if (mounted) setState(() => _isPickingBanner = false);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showMessage(tr('Please enter a display name.', 'Sila masukkan nama paparan.'));
      return;
    }

    setState(() => _isSaving = true);
    try {
      final auth = context.read<AuthService>();
      await auth.updateProfile(
        displayName: name,
        bio: _bioController.text.trim(),
        photoBase64: _photoBase64,
      );
      if (_bannerChanged) {
        await auth.setProfileBanner(_bannerBytes);
        _bannerChanged = false;
      }
      if (mounted) {
        _showMessage(tr('Profile updated.', 'Profil dikemas kini.'));
        Navigator.of(context).pop();
      }
    } catch (error) {
      _showMessage(friendlyError(error));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final profile = context.watch<AuthService>().userProfile;
    final isStudent = profile?.userType == UserType.student;
    final userId = context.watch<AuthService>().currentUser?.uid;
    final initial = _nameController.text.isNotEmpty ? _nameController.text[0].toUpperCase() : '?';

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      // Header and form scroll together, so with the keyboard open on a
      // short screen the header moves away instead of squeezing the fields.
      body: Stack(
        children: [
          // The trail-map lines of the game board, faint, behind the form.
          Positioned.fill(child: CampusContours(seed: 63, color: AppColors.brandGreen.withValues(alpha: 0.06))),
          ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        children: [
          GameHeader(
            title: tr('Edit Profile', 'Sunting Profil'),
            onBack: () => Navigator.of(context).pop(),
            background: _bannerChanged
                ? (_bannerBytes == null ? null : ProfileBanner(bytes: _bannerBytes))
                : (profile?.bannerVersion == null || userId == null ? null : ProfileBanner(userId: userId, version: profile!.bannerVersion)),
            trailing: GameHeaderTextButton(
              label: _isPickingBanner ? tr('Loading…', 'Memuatkan…') : tr('Banner', 'Sepanduk'),
              icon: Icons.wallpaper_rounded,
              onPressed: _isPickingBanner ? null : _pickBanner,
            ),
            bottom: Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // The same ring and warm glow as the Profile header.
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 2),
                      boxShadow: [BoxShadow(color: AppColors.treasureGold.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 4))],
                    ),
                    child: UserAvatar(
                      photoBase64: _photoBase64,
                      initial: initial,
                      backgroundColor: AppColors.avatarFill(isStudent: isStudent),
                      radius: 48,
                    ),
                  ),
                  Positioned(
                    bottom: -8,
                    right: -10,
                    child: _PhotoButton(busy: _isPickingPhoto, onTap: _pickPhoto),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context, regular: 20), 22, AppLayout.pagePadding(context, regular: 20), 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ParchmentCard(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          GameIconTile(icon: Icons.person_rounded, tone: AppColors.brandGreen, size: 36),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                tr('Explorer Details', 'Butiran Penjelajah'),
                                style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w900, fontSize: 17, letterSpacing: -0.2),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _FieldLabel(tr('Display Name', 'Nama Paparan')),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _nameController,
                        onChanged: (_) => setState(() {}),
                        maxLength: 40,
                        textCapitalization: TextCapitalization.words,
                        style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w700, fontSize: 15),
                        decoration: _fieldDecoration(colors, hint: tr('Your name or in-game handle', 'Nama anda atau nama dalam permainan')).copyWith(counterText: ''),
                      ),
                      const SizedBox(height: 18),
                      _FieldLabel('Bio'),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _bioController,
                        maxLength: 150,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        style: TextStyle(color: colors.textPrimary, fontSize: 14.5, height: 1.4),
                        decoration: _fieldDecoration(colors, hint: tr('Tell other explorers a bit about yourself...', 'Ceritakan sedikit tentang diri anda kepada penjelajah lain...')).copyWith(
                          counterStyle: TextStyle(color: colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: AppIcon(Icons.info_outline_rounded, size: 16, color: colors.textSecondary),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              tr('Your name, photo and banner also appear on the public leaderboard. Your bio only shows on your own profile.', 'Nama, foto dan sepanduk anda juga dipaparkan dalam carta kedudukan awam. Bio anda hanya dipaparkan pada profil anda sendiri.'),
                              style: TextStyle(color: colors.textSecondary, fontSize: 12.5, height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                GameButton(
                  label: tr('Save Changes', 'Simpan Perubahan'),
                  icon: Icons.check_rounded,
                  loading: _isSaving,
                  onPressed: _isSaving ? null : _save,
                ),
              ],
            ),
          ),
        ],
      ),
        ],
      ),
    );
  }
}

/// A form label: Field Ink, 900 weight.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Text(text, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: colors.textPrimary));
  }
}

/// The profile fields, written on the parchment: a lighter sheet (white
/// in light mode, so the hint keeps 4.5:1) on a 1.5px brass border that
/// turns the theme colour (2px) while typing.
InputDecoration _fieldDecoration(AppColors colors, {required String hint}) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  final brass = colors.isDark ? colors.panelWarmBorder : Color.lerp(colors.panelWarmBorder, AppColors.treasureGoldDeep, 0.25)!;
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w500),
    filled: true,
    fillColor: colors.isDark ? colors.panelWarmInset : Color.lerp(colors.panelWarm, Colors.white, 0.75),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    enabledBorder: border(brass, 1.5),
    border: border(brass, 1.5),
    focusedBorder: border(colors.accentText, 2),
  );
}

/// The camera button on the avatar: a raised round button in the App
/// Theme's colour with a white rim, 44px drawn and 48px to tap; a spinner
/// while the photo is being prepared.
class _PhotoButton extends StatelessWidget {
  const _PhotoButton({required this.busy, required this.onTap});
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fill = AppColors.readableOn(AppColors.brandGreen, Colors.white, minContrast: 3);
    return GamePressable(
      onTap: busy ? null : onTap,
      semanticLabel: tr('Change profile photo', 'Tukar foto profil'),
      builder: (context, pressed) => SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color.lerp(fill, Colors.white, 0.2)!, fill],
              ),
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(color: Color.lerp(fill, Colors.black, 0.45)!, offset: Offset(0, pressed ? 1 : 3)),
                const BoxShadow(color: Color(0x40000000), offset: Offset(0, 4), blurRadius: 8),
              ],
            ),
            child: busy
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const AppIcon(Icons.photo_camera_rounded, color: Colors.white, size: 21),
          ),
        ),
      ),
    );
  }
}

enum _Source { camera, gallery, remove }
