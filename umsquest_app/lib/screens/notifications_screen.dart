import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_location.dart' show decodeBase64Image;
import '../models/leaderboard_event.dart';
import '../models/notification_item.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/broadcasts_service.dart';
import '../services/leaderboard_events_service.dart';
import '../services/notifications_service.dart';
import '../services/quests_service.dart';
import '../theme/app_colors.dart';
import 'badge_history_screen.dart';
import '../map/open_campus_map.dart';
import 'event_leaderboard_screen.dart';
import 'feedback_screen.dart';
import 'leaderboard_screen.dart';
import 'my_feedback_screen.dart';
import 'profile_screen.dart';
import 'quest_detail_screen.dart';
import 'quest_history_screen.dart' show formatHistoryTimestamp;
import 'quests_screen.dart';
import 'rewards_screen.dart';

class _CategoryStyle {
  final IconData icon;
  final Color color;
  final String label;
  const _CategoryStyle(this.icon, this.color, this.label);
}

const _categoryStyles = {
  'quest_completed': _CategoryStyle(Icons.celebration, Color(0xFF22C55E), 'Quest completed'),
  'streak_updated': _CategoryStyle(Icons.local_fire_department, Color(0xFFEA580C), 'Streak'),
  'system_update': _CategoryStyle(Icons.build_circle_outlined, Color(0xFF2563EB), 'Maintenance'),
  'quest_available': _CategoryStyle(Icons.track_changes, Color(0xFF14A06E), 'New quest'),
  'badge_unlocked': _CategoryStyle(Icons.emoji_events, Color(0xFFCA8A04), 'Badge'),
  'student_features_unlocked': _CategoryStyle(Icons.school, Color(0xFF6D28D9), 'Student'),
  'location_added': _CategoryStyle(Icons.map, Color(0xFF0891B2), 'New location'),
  'reward_available': _CategoryStyle(Icons.card_giftcard, Color(0xFFDB2777), 'New reward'),
  'reward_claimed': _CategoryStyle(Icons.card_giftcard, Color(0xFFDB2777), 'Reward'),
  'milestone_reached': _CategoryStyle(Icons.stars, Color(0xFFF2A93B), 'Level up'),
  'special_event': _CategoryStyle(Icons.celebration_outlined, Color(0xFFE11D48), 'Event'),
  'announcement': _CategoryStyle(Icons.campaign, Color(0xFF475569), 'Announcement'),
  'feedback_update': _CategoryStyle(Icons.forum, Color(0xFF2563EB), 'Feedback'),
};

_CategoryStyle _styleFor(String category) =>
    _categoryStyles[category] ?? const _CategoryStyle(Icons.notifications, Color(0xFF94A49E), 'Notification');

/// Default button text for an announcement's action.
String _buttonFor(String? target) {
  switch (target) {
    case 'quest_detail':
      return 'View quest';
    case 'location_detail':
      return 'View on map';
    case 'reward_detail':
      return 'View reward';
    case 'leaderboard_event':
      return 'View leaderboard';
    case 'quests_tab':
      return 'Browse quests';
    case 'map':
      return 'Open map';
    case 'rewards':
      return 'See rewards';
    case 'leaderboard':
      return 'Open leaderboard';
    case 'badges':
    case 'badge_detail':
      return 'See badges';
    case 'feedback':
      return 'Send feedback';
    case 'feedback_detail':
      return 'View my feedback';
    default:
      return 'Open';
  }
}

/// The bell icon's destination: the player's own notifications (sent by
/// the app when something happens to them) merged with admin
/// announcements for their account type (Notification Management in the
/// admin portal). Pinned announcements stay at the top.
///
/// Tapping a notification marks it read. Personal notifications with a
/// destination go straight there; announcements open in a sheet with their
/// banner, full message and a button to their destination (if any). Ones
/// with nowhere to go simply show their information.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final NotificationsService _notificationsService = NotificationsService();
  final QuestsService _questsService = QuestsService();

  bool _isLoading = true;
  String? _error;
  List<NotificationItem> _notifications = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _isStudent => context.read<AuthService>().userProfile?.userType == UserType.student;

  Future<void> _load() async {
    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null) {
      setState(() => _isLoading = false);
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final items = await _notificationsService.fetchNotifications(userId, isStudent: _isStudent);
      if (mounted) setState(() => _notifications = items);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not load notifications: $error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markAllRead() async {
    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null) return;
    await _notificationsService.markAllAsRead(userId, isStudent: _isStudent);
    _load();
  }

  Future<void> _handleTap(NotificationItem item) async {
    if (!item.isRead) {
      try {
        await _notificationsService.markAsRead(item);
      } catch (_) {
        // Still open it; the read mark is retried next time.
      }
      if (!mounted) return;
      setState(() {
        final index = _notifications.indexWhere((n) => n.id == item.id && n.source == item.source);
        if (index != -1) _notifications[index] = item.copyWith(isRead: true);
      });
    }
    if (!mounted) return;

    if (item.isBroadcast) {
      final go = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _AnnouncementSheet(item: item),
      );
      if (go == true && mounted) await _openTarget(item.actionTarget, item.actionId);
      return;
    }

    if (item.isActionable) await _openTarget(item.actionTarget, item.actionId);
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _notAvailable(String what) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('This $what is no longer available.')));
  }

  /// Where each kind of notification leads.
  Future<void> _openTarget(String? target, String? id) async {
    switch (target) {
      case 'quest_detail':
        if (id == null) return _push(const QuestsScreen());
        final quests = await _questsService.fetchAllQuests();
        final matches = quests.where((q) => q.id == id);
        if (!mounted) return;
        if (matches.isEmpty) {
          _notAvailable('quest');
          return;
        }
        return _push(QuestDetailScreen(quest: matches.first));
      case 'quests_tab':
        return _push(const QuestsScreen());
      case 'location_detail':
        return openCampusMap(context, focusLocationId: id);
      case 'map':
        return openCampusMap(context);
      case 'reward_detail':
      case 'rewards':
        return _push(const RewardsScreen());
      case 'badges':
        return _push(const RewardsScreen(initialTab: 'badges'));
      case 'badge_detail':
        return _push(const BadgeHistoryScreen());
      case 'leaderboard_event':
        if (id == null) return _push(const LeaderboardScreen(openEvents: true));
        LeaderboardEvent? event;
        try {
          event = await LeaderboardEventsService().fetchEvent(id);
        } catch (_) {
          event = null;
        }
        if (!mounted) return;
        final found = event;
        if (found == null) return _push(const LeaderboardScreen(openEvents: true));
        return _push(EventLeaderboardScreen(event: found));
      case 'leaderboard':
        return _push(const LeaderboardScreen());
      case 'feedback':
        return _push(const FeedbackScreen());
      case 'feedback_detail':
        return _push(MyFeedbackScreen(openId: id));
      case 'student_hub':
        return _push(const ProfileScreen());
      default:
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final hasUnread = _notifications.any((n) => !n.isRead);
    final pinnedCount = _notifications.where((n) => n.pinned).length;

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd]),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 12, 20),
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
                    const SizedBox(width: 8),
                    // One line; shrinks a little on a narrow phone with large
                    // text instead of breaking the word.
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('Notifications', maxLines: 1, style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    if (hasUnread)
                      TextButton(
                        onPressed: _markAllRead,
                        child: const Text('Mark all read', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: colors.errorText)),
                        ),
                      )
                    : _notifications.isEmpty
                        ? Center(
                            child: Text('No notifications yet.', style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600)),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: _notifications.length,
                              itemBuilder: (context, index) {
                                final item = _notifications[index];
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (index == 0 && pinnedCount > 0) _SectionLabel(colors: colors, icon: Icons.push_pin, text: 'Pinned'),
                                    if (pinnedCount > 0 && index == pinnedCount) _SectionLabel(colors: colors, icon: Icons.notifications_none, text: 'Latest'),
                                    _NotificationRow(colors: colors, item: item, onTap: () => _handleTap(item)),
                                    const SizedBox(height: 10),
                                  ],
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.colors, required this.icon, required this.text});
  final AppColors colors;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
      child: Row(
        children: [
          Icon(icon, size: 14, color: colors.textSecondary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text.toUpperCase(), style: TextStyle(color: colors.textSecondary, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
          ),
        ],
      ),
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({required this.colors, required this.item, required this.onTap});
  final AppColors colors;
  final NotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(item.category);
    final thumb = item.hasImage ? decodeBase64Image(item.imageThumb) : null;
    final opens = item.isBroadcast ? item.actionTarget != null : item.isActionable;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: item.isRead ? colors.cardBackground : colors.successBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: item.isRead ? colors.cardBorder : const Color(0xFFBEEBD1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (thumb != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(aspectRatio: 2, child: Image.memory(thumb, fit: BoxFit.cover, gaplessPlayback: true)),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: style.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                  child: Icon(style.icon, color: style.color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(item.title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                          ),
                          if (!item.isRead)
                            Container(width: 8, height: 8, margin: const EdgeInsets.only(left: 6), decoration: const BoxDecoration(color: Color(0xFF22C55E), shape: BoxShape.circle)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.body,
                        maxLines: item.isBroadcast ? 2 : null,
                        overflow: item.isBroadcast ? TextOverflow.ellipsis : null,
                        style: TextStyle(color: colors.textSecondary, fontSize: 12.5, height: 1.35),
                      ),
                      const SizedBox(height: 6),
                      // Wrap: on a narrow phone with large text, "Tap to
                      // view" moves under the date instead of overflowing.
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        children: [
                          Text(formatHistoryTimestamp(item.createdAt), style: TextStyle(color: colors.textMuted, fontSize: 11)),
                          if (opens)
                            Text('Tap to view →', style: TextStyle(color: style.color, fontSize: 11, fontWeight: FontWeight.w700))
                          else if (item.isBroadcast)
                            Text('Tap to read', style: TextStyle(color: colors.textMuted, fontSize: 11, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// An announcement opened: banner, full message and its button. Pops with
/// true when the player taps the button.
class _AnnouncementSheet extends StatelessWidget {
  const _AnnouncementSheet({required this.item});
  final NotificationItem item;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = _styleFor(item.category);
    final hasAction = item.actionTarget != null;
    final label = (item.actionLabel?.trim().isNotEmpty ?? false) ? item.actionLabel!.trim() : _buttonFor(item.actionTarget);

    return DraggableScrollableSheet(
      initialChildSize: item.hasImage ? 0.78 : 0.6,
      minChildSize: 0.35,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, controller) => Container(
        decoration: BoxDecoration(
          color: colors.cardBackground,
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
            if (item.hasImage) ...[
              _Banner(id: item.id, thumb: item.imageThumb),
              const SizedBox(height: 16),
            ],
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: style.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(style.icon, size: 14, color: style.color),
                      const SizedBox(width: 4),
                      Text(style.label, style: TextStyle(color: style.color, fontSize: 11.5, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                if (item.pinned) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.push_pin, size: 14, color: colors.textMuted),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(item.title, style: TextStyle(color: colors.textPrimary, fontSize: 20, fontWeight: FontWeight.w800, height: 1.25)),
            const SizedBox(height: 4),
            Text(formatHistoryTimestamp(item.createdAt), style: TextStyle(color: colors.textMuted, fontSize: 12)),
            const SizedBox(height: 14),
            Text(item.body, style: TextStyle(color: colors.textPrimary, fontSize: 14.5, height: 1.5)),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: hasAction
                  ? ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.brandGreen,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    )
                  : OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text('Close', style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800)),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The full banner, with the thumbnail shown while it loads.
class _Banner extends StatelessWidget {
  const _Banner({required this.id, this.thumb});
  final String id;
  final String? thumb;

  @override
  Widget build(BuildContext context) {
    final small = decodeBase64Image(thumb);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: 2,
        child: FutureBuilder<Uint8List?>(
          future: BroadcastsService().fetchImage(id),
          builder: (context, snapshot) {
            final bytes = snapshot.data ?? small;
            if (bytes == null) return Container(color: AppColors.of(context).cardBackgroundSubtle);
            return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
          },
        ),
      ),
    );
  }
}
