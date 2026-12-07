import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';
import '../widgets/user_avatar.dart';
import '../widgets/game_button.dart';
import '../widgets/game_pressable.dart';
import '../widgets/game_header.dart';
import '../utils/friendly_error.dart';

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

  Future<void> _pickPhoto() async {
    final colors = AppColors.of(context);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: colors.cardBorder, borderRadius: BorderRadius.circular(2))),
            ListTile(
              leading: Icon(Icons.photo_camera_outlined, color: AppColors.brandGreen),
              title: const Text('Take Photo'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: Icon(Icons.photo_library_outlined, color: AppColors.brandGreen),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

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
      final bytes = await photo.readAsBytes();
      setState(() => _photoBase64 = base64Encode(bytes));
    } catch (error) {
      _showMessage('Could not set that photo. ${friendlyError(error)}');
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showMessage('Please enter a display name.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await context.read<AuthService>().updateProfile(
            displayName: name,
            bio: _bioController.text.trim(),
            photoBase64: _photoBase64,
          );
      if (mounted) {
        _showMessage('Profile updated.');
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
    final initial = _nameController.text.isNotEmpty ? _nameController.text[0].toUpperCase() : '?';

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      // Header and form scroll together, so with the keyboard open on a
      // short screen the header moves away instead of squeezing the fields.
      body: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        children: [
          GameHeader(
            title: 'Edit Profile',
            onBack: () => Navigator.of(context).pop(),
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
            padding: EdgeInsets.all(AppLayout.pagePadding(context, regular: 20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _FieldLabel('Display Name'),
                const SizedBox(height: 8),
                TextField(
                  controller: _nameController,
                  onChanged: (_) => setState(() {}),
                  maxLength: 40,
                  textCapitalization: TextCapitalization.words,
                  style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w700, fontSize: 15),
                  decoration: _fieldDecoration(colors, hint: 'Your name or in-game handle').copyWith(counterText: ''),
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
                  decoration: _fieldDecoration(colors, hint: 'Tell other explorers a bit about yourself...').copyWith(
                    counterStyle: TextStyle(color: colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(Icons.info_outline_rounded, size: 16, color: colors.textSecondary),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Your name and photo also appear on the public leaderboard. Your bio only shows on your own profile.',
                        style: TextStyle(color: colors.textSecondary, fontSize: 12.5, height: 1.35),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                GameButton(
                  label: 'Save Changes',
                  icon: Icons.check_rounded,
                  loading: _isSaving,
                  onPressed: _isSaving ? null : _save,
                ),
              ],
            ),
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

/// The profile fields: the input colour on a clear 1.5px border that turns
/// the theme colour (2px) while typing.
InputDecoration _fieldDecoration(AppColors colors, {required String hint}) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w500),
    filled: true,
    fillColor: colors.inputFill,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    enabledBorder: border(colors.cardBorder, 1.5),
    border: border(colors.cardBorder, 1.5),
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
      semanticLabel: 'Change profile photo',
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
                : const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 21),
          ),
        ),
      ),
    );
  }
}
