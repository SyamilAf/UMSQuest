import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/feedback_submission.dart';
import '../services/auth_service.dart';
import '../services/feedback_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';
import '../widgets/game_header.dart';
import 'feedback_screen.dart';
import '../utils/app_dates.dart';
import '../utils/friendly_error.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

String _date(DateTime? d) => d == null ? tr('Just now', 'Baru sahaja') : AppDates.dayMonthYear(d);

String _dateTime(DateTime? d) {
  if (d == null) return '';
  final clock = AppDates.clock(d.hour, d.minute);
  return '${_date(d)}, ${AppLanguage.isMalay ? clock : clock.toLowerCase()}';
}

(Color, Color) _statusColors(AppColors colors, String status) {
  switch (status) {
    case 'Reviewed':
      return (colors.infoBackground, colors.infoText);
    case 'In Progress':
      return (colors.warningBackground, colors.warningText);
    case 'Resolved':
      return (colors.successBackground, colors.successText);
    default:
      return (colors.cardBackgroundSubtle, colors.textSecondary);
  }
}

/// The status (an English key) as shown.
String _statusLabel(String status) => switch (status) {
      'Reviewed' => tr('Reviewed', 'Disemak'),
      'In Progress' => tr('In Progress', 'Dalam Tindakan'),
      'Resolved' => tr('Resolved', 'Selesai'),
      _ => tr('Sent', 'Dihantar'),
    };

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _statusColors(AppColors.of(context), status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(_statusLabel(status), style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w800)),
    );
  }
}

/// The player's own feedback: what they sent, where it is (Sent → Reviewed
/// → In Progress → Resolved) and any reply from the UMSQuest team.
class MyFeedbackScreen extends StatefulWidget {
  const MyFeedbackScreen({super.key, this.openId});

  /// Opens this feedback's details straight away (from a notification).
  final String? openId;

  @override
  State<MyFeedbackScreen> createState() => _MyFeedbackScreenState();
}

class _MyFeedbackScreenState extends State<MyFeedbackScreen> {
  final FeedbackService _service = FeedbackService();

  bool _loading = true;
  String? _error;
  List<FeedbackItem> _items = [];
  bool _openedFromLink = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final userId = context.read<AuthService>().currentUser?.uid;
      final items = userId == null ? <FeedbackItem>[] : await _service.fetchMyFeedback(userId);
      if (!mounted) return;
      setState(() => _items = items);
      final openId = widget.openId;
      if (openId != null && !_openedFromLink) {
        _openedFromLink = true;
        for (final item in items) {
          if (item.id == openId) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _showDetails(item);
            });
            break;
          }
        }
      }
    } catch (error) {
      if (mounted) setState(() => _error = tr('Could not load your feedback. ${friendlyError(error)}', 'Maklum balas anda tidak dapat dimuatkan. ${friendlyError(error)}'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _newFeedback() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FeedbackScreen()));
    if (mounted) _load();
  }

  void _showDetails(FeedbackItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FeedbackDetailSheet(item: item),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: tr('My Feedback', 'Maklum Balas Saya'),
            onBack: () => Navigator.of(context).pop(),
            subtitle: _loading
                ? tr('Your messages to the UMSQuest team', 'Mesej anda kepada pasukan UMSQuest')
                : tr('${_items.length} ${_items.length == 1 ? 'message' : 'messages'} sent', '${_items.length} mesej dihantar'),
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
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: _items.isEmpty
                            ? ListView(
                                padding: const EdgeInsets.all(32),
                                children: [
                                  const SizedBox(height: 40),
                                  AppIcon(Icons.forum_outlined, size: 48, color: colors.iconMuted),
                                  const SizedBox(height: 12),
                                  Text(
                                    tr('You haven\'t sent any feedback yet.', 'Anda belum menghantar sebarang maklum balas.'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 16),
                                  Center(
                                    child: ElevatedButton(
                                      onPressed: _newFeedback,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.brandGreen,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                      ),
                                      child: Text(tr('Send feedback', 'Hantar maklum balas'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                                    ),
                                  ),
                                ],
                              )
                            : ListView.separated(
                                padding: EdgeInsets.fromLTRB(
                                  AppLayout.pagePadding(context),
                                  16,
                                  AppLayout.pagePadding(context),
                                  16 + MediaQuery.paddingOf(context).bottom,
                                ),
                                itemCount: _items.length,
                                separatorBuilder: (context, index) => const SizedBox(height: 12),
                                itemBuilder: (context, index) => _FeedbackCard(item: _items[index], onTap: () => _showDetails(_items[index])),
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({required this.item, required this.onTap});

  final FeedbackItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final type = feedbackTypeFor(item.type);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.cardBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.cardBorder),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(12)),
              child: AppIcon(type.icon, color: AppColors.brandGreen, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: colors.textPrimary)),
                  const SizedBox(height: 3),
                  Text('${type.label} · ${_date(item.createdAt)}', style: TextStyle(color: colors.textSecondary, fontSize: 12)),
                  if (item.replies.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        AppIcon(Icons.reply, size: 15, color: AppColors.brandGreen),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            item.replies.length == 1
                                ? tr('The team replied', 'Pasukan telah membalas')
                                : tr('The team replied ${item.replies.length} times', 'Pasukan telah membalas ${item.replies.length} kali'),
                            style: TextStyle(color: AppColors.brandGreen, fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            _StatusChip(status: item.status),
          ],
        ),
      ),
    );
  }
}

class _FeedbackDetailSheet extends StatelessWidget {
  const _FeedbackDetailSheet({required this.item});

  final FeedbackItem item;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final type = feedbackTypeFor(item.type);
    final current = feedbackStatuses.indexOf(item.status);

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, controller) => Container(
        decoration: BoxDecoration(
          color: colors.scaffoldBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(color: colors.divider, borderRadius: BorderRadius.circular(999)),
              ),
            ),
            Row(
              children: [
                AppIcon(type.icon, color: AppColors.brandGreen, size: 18),
                const SizedBox(width: 6),
                Expanded(child: Text(type.label, style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w700))),
                const SizedBox(width: 8),
                _StatusChip(status: item.status),
              ],
            ),
            const SizedBox(height: 10),
            Text(item.title, style: TextStyle(color: colors.textPrimary, fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(tr('Sent ${_dateTime(item.createdAt)}', 'Dihantar ${_dateTime(item.createdAt)}'), style: TextStyle(color: colors.textMuted, fontSize: 12)),
            const SizedBox(height: 18),

            // Progress: Sent → Reviewed → In Progress → Resolved
            Row(
              children: [
                for (var i = 0; i < feedbackStatuses.length; i++) ...[
                  Expanded(
                    child: Column(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: i <= current ? AppColors.brandGreen : colors.progressTrack,
                            shape: BoxShape.circle,
                          ),
                          child: i < current
                              ? const AppIcon(Icons.check, size: 15, color: Colors.white)
                              : Text(
                                  '${i + 1}',
                                  style: TextStyle(
                                    color: i == current ? Colors.white : colors.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _statusLabel(feedbackStatuses[i]),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: i == current ? FontWeight.w800 : FontWeight.w600,
                            color: i <= current ? colors.textPrimary : colors.textMuted,
                          ),
                        ),
                        if (i <= current && item.reachedAt(feedbackStatuses[i]) != null)
                          Text(_date(item.reachedAt(feedbackStatuses[i])), style: TextStyle(fontSize: 10, color: colors.textMuted)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 20),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.cardBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.message, style: TextStyle(color: colors.textPrimary, fontSize: 14, height: 1.45)),
                  if (item.rating != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: List.generate(
                        5,
                        (i) => AppIcon(i < item.rating! ? Icons.star : Icons.star_border, size: 18, color: i < item.rating! ? AppColors.brandGold : colors.iconMuted),
                      ),
                    ),
                  ],
                  if (item.relatedQuestName != null || item.relatedLocationName != null) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (item.relatedQuestName != null) _RelatedPill(icon: Icons.flag_outlined, label: item.relatedQuestName!),
                        if (item.relatedLocationName != null) _RelatedPill(icon: Icons.place_outlined, label: item.relatedLocationName!),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),
            Text(tr('Replies from the UMSQuest team', 'Balasan daripada pasukan UMSQuest'), style: TextStyle(color: colors.textPrimary, fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (item.replies.isEmpty)
              Text(
                item.status == 'Resolved'
                    ? tr('This was resolved without a written reply.', 'Perkara ini telah diselesaikan tanpa balasan bertulis.')
                    : tr('No reply yet. We\'ll let you know when there is one.', 'Belum ada balasan. Kami akan memaklumkan anda apabila ada.'),
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
              )
            else
              for (final r in item.replies)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.successBackground,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(4),
                      topRight: Radius.circular(14),
                      bottomLeft: Radius.circular(14),
                      bottomRight: Radius.circular(14),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.text, style: TextStyle(color: colors.textPrimary, fontSize: 13.5, height: 1.4)),
                      const SizedBox(height: 4),
                      Text(_dateTime(r.at), style: TextStyle(color: colors.textMuted, fontSize: 11)),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _RelatedPill extends StatelessWidget {
  const _RelatedPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 14, color: colors.textSecondary),
          const SizedBox(width: 4),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w700))),
        ],
      ),
    );
  }
}
