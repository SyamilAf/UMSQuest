import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';
import '../widgets/user_avatar.dart';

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
      _showMessage('Could not set that photo: $error');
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
      _showMessage(error.toString().replaceFirst('Exception: ', ''));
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
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd]),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 12, top: 4),
                      child: Text('Edit Profile', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          UserAvatar(
                            photoBase64: _photoBase64,
                            initial: initial,
                            backgroundColor: isStudent ? AppColors.brandGreen : const Color(0xFF245BE8),
                            radius: 48,
                          ),
                          Positioned(
                            bottom: -2,
                            right: -2,
                            child: InkWell(
                              onTap: _isPickingPhoto ? null : _pickPhoto,
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(color: colors.cardBackground, shape: BoxShape.circle),
                                child: _isPickingPhoto
                                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                    : Icon(Icons.camera_alt, color: AppColors.brandGreen, size: 18),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(AppLayout.pagePadding(context, regular: 20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Display Name', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.textPrimary)),
                const SizedBox(height: 6),
                TextField(
                  controller: _nameController,
                  onChanged: (_) => setState(() {}),
                  maxLength: 40,
                  style: TextStyle(color: colors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Your name or in-game handle',
                    hintStyle: TextStyle(color: colors.textMuted),
                    filled: true,
                    fillColor: colors.inputFill,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 18),
                Text('Bio', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.textPrimary)),
                const SizedBox(height: 6),
                TextField(
                  controller: _bioController,
                  maxLength: 150,
                  maxLines: 4,
                  style: TextStyle(color: colors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Tell other explorers a bit about yourself...',
                    hintStyle: TextStyle(color: colors.textMuted),
                    filled: true,
                    fillColor: colors.inputFill,
                    contentPadding: const EdgeInsets.all(14),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your name and photo also appear on the public leaderboard. Your bio only shows on your own profile.',
                  style: TextStyle(color: colors.textSecondary, fontSize: 12, fontStyle: FontStyle.italic),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandGreen,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: _isSaving
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Save Changes', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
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
