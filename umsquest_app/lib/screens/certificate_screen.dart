import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:provider/provider.dart';

import '../models/campus_reward.dart';
import '../models/user_reward.dart';
import '../platform/certificate_saver_io.dart' if (dart.library.js_interop) '../platform/certificate_saver_web.dart';
import '../services/auth_service.dart';
import '../services/rewards_service.dart';
import '../theme/app_colors.dart';
import '../widgets/certificate_renderer.dart';

/// A claimed Certificate reward: the admin's design with this player's
/// name and claim date drawn on, viewable (pinch to zoom) and downloadable
/// to the phone's photos.
class CertificateScreen extends StatefulWidget {
  const CertificateScreen({super.key, required this.reward, required this.claim});

  final CampusReward reward;
  final UserReward claim;

  @override
  State<CertificateScreen> createState() => _CertificateScreenState();
}

class _CertificateScreenState extends State<CertificateScreen> {
  final RewardsService _rewardsService = RewardsService();

  Uint8List? _png;
  String? _error;
  bool _saving = false;
  late String _name;

  @override
  void initState() {
    super.initState();
    final profileName = context.read<AuthService>().userProfile?.displayName.trim() ?? '';
    _name = profileName.isNotEmpty ? profileName : 'Explorer';
    _prepare();
  }

  Future<void> _prepare() async {
    setState(() {
      _error = null;
      _png = null;
    });
    try {
      final asset = await _rewardsService.fetchAsset(widget.reward.id);
      if (asset == null) {
        if (mounted) setState(() => _error = 'This certificate isn\'t available right now. Please try again later.');
        return;
      }
      final png = await renderCertificate(
        design: asset.bytes,
        layout: widget.reward.certificateLayout,
        name: _name,
        claimedAt: widget.claim.claimedAt,
      );
      if (mounted) setState(() => _png = png);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not prepare your certificate: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Web: the browser downloads the certificate (on iPhone, the share sheet
  /// offers "Save Image"). Starts straight from the tap, with no `await`
  /// before it, so the browser allows it.
  Future<void> _downloadOnWeb(Uint8List png) async {
    setState(() => _saving = true);
    try {
      final safeName = widget.reward.name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      final message = await saveCertificateInBrowser(png, 'UMSQuest_$safeName.png');
      if (message != null) _showMessage(message);
    } catch (error) {
      _showMessage('Could not save the certificate: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _download() async {
    final png = _png;
    if (png == null || _saving) return;
    if (kIsWeb) return _downloadOnWeb(png);
    setState(() => _saving = true);
    try {
      if (!await Gal.hasAccess()) {
        final granted = await Gal.requestAccess();
        if (!granted) {
          _showMessage('Allow access to your photos to save the certificate.');
          return;
        }
      }
      final safeName = widget.reward.name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      await Gal.putImageBytes(png, name: 'UMSQuest_$safeName');
      _showMessage('Certificate saved to your photos.');
    } catch (error) {
      _showMessage('Could not save the certificate: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final png = _png;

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
                padding: const EdgeInsets.fromLTRB(8, 12, 20, 18),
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
                          Text(
                            widget.reward.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'Awarded to $_name · ${certificateDate(widget.claim.claimedAt)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.description_outlined, size: 40, color: colors.iconMuted),
                          const SizedBox(height: 12),
                          Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: colors.textSecondary)),
                          const SizedBox(height: 12),
                          TextButton(onPressed: _prepare, child: const Text('Try again')),
                        ],
                      ),
                    ),
                  )
                : png == null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 12),
                            Text('Preparing your certificate…', style: TextStyle(color: colors.textSecondary)),
                          ],
                        ),
                      )
                    : InteractiveViewer(
                        maxScale: 5,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Container(
                              decoration: BoxDecoration(
                                boxShadow: [BoxShadow(color: colors.shadow, blurRadius: 16, offset: const Offset(0, 6))],
                              ),
                              child: Image.memory(png, gaplessPlayback: true),
                            ),
                          ),
                        ),
                      ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: png == null || _saving ? null : _download,
                  icon: _saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.download, color: Colors.white),
                  label: const Text('Download', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brandGreen,
                    disabledBackgroundColor: colors.progressTrack,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
