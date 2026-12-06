import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../models/campus_badge.dart';
import '../models/campus_quest.dart';
import '../models/quest_progress.dart';
import '../models/quest_quiz.dart';
import '../models/user_badge.dart';
import '../models/user_profile.dart';
import '../models/user_stats.dart';
import '../platform/temp_photo_io.dart' if (dart.library.js_interop) '../platform/temp_photo_web.dart';
import '../services/auth_service.dart';
import '../widgets/guest_save_sheet.dart';
import '../services/badges_service.dart';
import '../services/notifications_service.dart';
import '../services/quest_progress_service.dart';
import '../services/memory_album_service.dart';
import '../services/quests_service.dart';
import '../services/rewards_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_layout.dart';
import '../widgets/game_button.dart';
import '../widgets/reward_moment.dart';
import '../widgets/badge_artwork.dart';
import '../widgets/campus_theme.dart';
import '../widgets/preparing_photo.dart';
import '../map/open_campus_map.dart';
import 'feedback_screen.dart';
import 'leaderboard_screen.dart';
import 'profile_screen.dart';
import 'quiz_screen.dart';
import 'rewards_screen.dart';

/// The full quest detail screen: cover photo header with difficulty/repeat
/// pills, three stat cards (XP/Points/Time), description, the admin's
/// instructions and photo requirements, the quest's rules, badge unlock,
/// quest-mode indicator, and (for exploration quests) the checkpoint list.
///
/// How each quest type completes:
///   - GPS: "Start Challenge" checks the player's real location against the
///     quest's position, within the radius set in the admin portal.
///   - Photo: the same location check, then the camera. The photo only
///     proves one was taken just now and is discarded immediately (never
///     uploaded or kept).
///   - Exploration: tap each checkpoint while there. The quest completes
///     once enough are visited (all, or "any N"), optionally in order and
///     within a time limit.
///   - Quiz: "Start Quiz" (after a location check when the admin requires
///     it) opens QuizScreen. Passing with the admin's score completes it;
///     max attempts limits the tries per day/week (or in total).
///
/// Every completion is saved with a snapshot of the quest's rewards (see
/// QuestProgressService), so later edits never change what was earned.
class QuestDetailScreen extends StatefulWidget {
  const QuestDetailScreen({super.key, required this.quest});

  final CampusQuest quest;

  @override
  State<QuestDetailScreen> createState() => _QuestDetailScreenState();
}

class _QuestDetailScreenState extends State<QuestDetailScreen> {
  final QuestProgressService _progressService = QuestProgressService();
  final QuestsService _questsService = QuestsService();
  final RewardsService _rewardsService = RewardsService();
  final MemoryAlbumService _albumService = MemoryAlbumService();
  final NotificationsService _notificationsService = NotificationsService();

  // A local mutable copy so checkpoint/quest completion can update what's
  // displayed immediately, without needing widget.quest (final) to change.
  late CampusQuest _quest;

  QuestProgress? _progress;
  Uint8List? _cover;

  /// Rewards this player has claimed (null until loaded), for reward-only
  /// quests; the name of the reward that unlocks this one.
  Set<String>? _claimedRewardIds;
  String? _lockRewardName;

  /// Memory Album size (0 = no album), to offer saving challenge photos.
  int _albumCapacity = 0;

  /// Badges earned by completing this quest, and which ones this player has.
  List<CampusBadge> _questBadges = [];
  Set<String> _earnedBadgeIds = {};
  bool _isCompleting = false;
  String? _checkingInCheckpointId;

  @override
  void initState() {
    super.initState();
    _quest = widget.quest;
    _loadProgress();
    _loadCover();
    _loadBadges();
  }

  Future<void> _loadProgress() async {
    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null) return;

    try {
      final results = await Future.wait<Object?>([
        _progressService.getProgress(userId, widget.quest.id),
        _rewardsService.getClaimedRewardIds(userId),
      ]);
      final progress = results[0] as QuestProgress?;
      final claimed = results[1] as Set<String>;

      final lockId = widget.quest.requiresRewardId;
      String? lockName;
      if (lockId != null && !claimed.contains(lockId)) {
        lockName = (await _rewardsService.fetchReward(lockId))?.name;
      }

      var albumCapacity = 0;
      if (widget.quest.mode == 'photo') {
        try {
          albumCapacity = await _albumService.capacityFor(userId);
        } catch (_) {
          // No album offer this time.
        }
      }

      if (!mounted) return;
      setState(() {
        _claimedRewardIds = claimed;
        _lockRewardName = lockName;
        _albumCapacity = albumCapacity;
        _applyProgress(progress);
      });
    } catch (_) {
      // Non-fatal: the quest shows the state it was opened with until this
      // resolves; the completion flow re-checks for real when attempted.
    }
  }

  Future<void> _loadCover() async {
    if (!widget.quest.hasCoverImage) return;
    try {
      final bytes = await _questsService.fetchCoverImage(widget.quest.id);
      if (mounted && bytes != null) setState(() => _cover = bytes);
    } catch (_) {
      // The small cover (or the theme gradient) stays.
    }
  }

  bool get _isStudent => context.read<AuthService>().userProfile?.userType == UserType.student;

  Future<void> _loadBadges() async {
    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null) return;
    final isStudent = _isStudent;
    try {
      final service = BadgesService();
      final results = await Future.wait<Object>([service.fetchAllBadges(), service.getUserBadges(userId)]);
      final earned = (results[1] as List<UserBadge>).map((b) => b.badgeId).toSet();
      final badges = (results[0] as List<CampusBadge>)
          .where((b) => b.criteriaType == 'specificQuest' && b.criteriaQuestId == widget.quest.id)
          .where((b) => earned.contains(b.id) || (b.isAvailable && !b.isSecret && (!b.isStudentOnly || isStudent)))
          .toList();
      if (!mounted) return;
      setState(() {
        _questBadges = badges;
        _earnedBadgeIds = earned;
      });
    } catch (_) {
      // The badge card just doesn't show.
    }
  }

  /// After a new completion, the celebration scaled to what was won: the
  /// compact "Quest complete!" card (skipped when the quiz's result screen
  /// already showed it), then a full-screen level-up if this quest's XP
  /// crossed into a new level, then one full-screen moment per new badge.
  Future<void> _celebrateCompletion(String userId, CampusQuest quest, {String? message, bool showCard = true}) async {
    // Read the new totals while the card is showing.
    final stats = _statsAfterCompletion(userId);
    if (showCard && mounted) {
      await showQuestCompleteMoment(context, questName: quest.name, xp: quest.xpReward, points: quest.points, message: message);
    }
    final after = await stats;
    if (!mounted) return;
    if (after != null && quest.xpReward > 0) {
      final before = UserStats(totalXp: math.max(0, after.totalXp - quest.xpReward));
      if (after.level > before.level) await showLevelUpMoment(context, level: after.level);
    }
    if (mounted) await _awardBadges(userId);
  }

  Future<UserStats?> _statsAfterCompletion(String userId) async {
    try {
      return await _progressService.computeUserStats(userId);
    } catch (_) {
      return null; // No level-up moment; the dashboard still notices it.
    }
  }

  /// Awards any badges now earned and celebrates each.
  Future<void> _awardBadges(String userId) async {
    try {
      final newly = await BadgesService().checkAndAwardBadges(userId, isStudent: _isStudent);
      if (newly.isEmpty || !mounted) return;
      setState(() => _earnedBadgeIds = {..._earnedBadgeIds, ...newly.map((b) => b.id)});
      await showBadgesUnlocked(context, newly);
    } catch (_) {
      // They'll be awarded next time the Badges tab opens.
    }
  }

  void _applyProgress(QuestProgress? progress) {
    _progress = progress;
    // Until the claimed rewards load, keep the lock state the quest came with.
    final lockId = _quest.requiresRewardId;
    final claimed = _claimedRewardIds ?? {if (lockId != null && _quest.state != 'locked') lockId};
    _quest = applyUserProgress([_quest], {if (progress != null) _quest.id: progress}, claimedRewardIds: claimed).first;
  }

  /// A reward-only quest this player hasn't unlocked yet.
  bool get _rewardLocked {
    final lockId = _quest.requiresRewardId;
    if (lockId == null) return false;
    final claimed = _claimedRewardIds;
    return claimed == null ? (_quest.state == 'locked' && !_quest.isScheduled()) : !claimed.contains(lockId);
  }

  Future<void> _openRewards() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RewardsScreen(initialTab: 'rewards')));
    if (mounted) _loadProgress();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Best-effort -- a notification failing to send should never block or
  /// undo a quest that was genuinely just completed.
  Future<void> _notifyQuestCompleted(String userId, CampusQuest quest) async {
    try {
      await _notificationsService.notifyQuestCompleted(
        userId: userId,
        questName: quest.name,
        points: quest.points,
      );
    } catch (_) {
      // Not critical.
    }
  }

  Future<bool> _ensureLocationPermission() async {
    if (kIsWeb) {
      // Browsers: geolocator shows the site's own location prompt.
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.unableToDetermine) {
        permission = await Geolocator.requestPermission();
      }
      return permission == LocationPermission.whileInUse || permission == LocationPermission.always;
    }

    var status = await Permission.locationWhenInUse.status;
    if (status.isDenied) {
      status = await Permission.locationWhenInUse.request();
    }
    if (status.isPermanentlyDenied || status.isDenied) return false;
    return Geolocator.isLocationServiceEnabled();
  }

  /// True when the player is within the quest's check-in radius of a place;
  /// otherwise explains why not.
  Future<bool> _isNear(double latitude, double longitude, String placeName, String action) async {
    final granted = await _ensureLocationPermission();
    if (!granted) {
      _showMessage(
        kIsWeb
            ? 'Location is needed to $action. Allow location for this site in your browser settings, then try again.'
            : 'Location permission is needed to $action.',
      );
      return false;
    }

    final position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
    final distanceMeters = Geolocator.distanceBetween(position.latitude, position.longitude, latitude, longitude);
    final radius = _quest.gpsRadiusMeters;

    if (distanceMeters > radius) {
      _showMessage(
        'You need to be within ${radius.round()}m of $placeName to $action. '
        'You are currently ${distanceMeters.round()}m away.',
      );
      return false;
    }
    return true;
  }

  String get _doneLabel {
    if (hasReachedMaxCompletions(_quest, _progress)) return 'Completed';
    switch (_quest.frequency) {
      case 'daily':
        return 'Done today';
      case 'weekly':
        return 'Done this week';
      default:
        return 'Completed';
    }
  }

  String get _doneMessage {
    if (hasReachedMaxCompletions(_quest, _progress) && _quest.repeats) {
      return 'You\'ve completed this quest the maximum number of times.';
    }
    switch (_quest.frequency) {
      case 'daily':
        return 'Completed today. Come back tomorrow!';
      case 'weekly':
        return 'Completed this week. It opens again on Monday.';
      default:
        return 'You\'ve completed this quest.';
    }
  }

  /// Why the quest can't be played right now, or null when it can.
  String? _blockedReason() {
    final quest = _quest;
    final now = DateTime.now();
    if (!quest.isPublished) return 'This quest is no longer available.';
    if (quest.hasEnded(now)) return 'This quest has ended.';
    if (quest.isScheduled(now)) return 'This quest opens on ${formatQuestDate(quest.startAt!)}.';
    if (_rewardLocked) {
      return 'Claim the "${_lockRewardName ?? 'Challenge Access'}" reward in Rewards to unlock this quest.';
    }
    if (!QuestsService.supportedModes.contains(quest.mode)) {
      return 'This quest type isn\'t available in this version of the app yet.';
    }
    if (isCompletedThisRound(quest, _progress, now)) return _doneMessage;
    if (quest.isQuiz) {
      if ((quest.quiz?.playableQuestions ?? const []).isEmpty) return 'This quiz has no questions yet.';
      if (quizAttemptsLeft(quest, _progress, now) == 0) {
        switch (quest.frequency) {
          case 'daily':
            return 'No tries left today. Come back tomorrow!';
          case 'weekly':
            return 'No tries left this week. It opens again on Monday.';
          default:
            return 'You\'ve used all your tries for this quiz.';
        }
      }
    }
    return null;
  }

  /// Saves a completion and updates the screen. The service ignores a
  /// second completion in the same round, so points can't be earned twice.
  /// Returns true when this was a new completion.
  Future<bool> _recordCompletion(String userId, CampusQuest quest, String successMessage) async {
    final before = _progress?.completionCount ?? 0;
    final progress = await _progressService.markQuestCompleted(userId, quest);
    final isNew = progress.completionCount > before;
    if (isNew) await _notifyQuestCompleted(userId, quest);

    if (!mounted) return isNew;
    setState(() {
      _applyProgress(progress);
      _isCompleting = false;
    });
    if (!isNew) {
      _showMessage(_doneMessage);
      return false;
    }
    await _celebrateCompletion(userId, quest, message: successMessage);
    if (mounted) await maybePromptGuestSave(context, questsCompleted: 1);
    return isNew;
  }

  /// After a photo challenge, players with a Memory Album can keep the
  /// photo (otherwise it's discarded as before).
  Future<void> _offerAlbumSave(String userId, CampusQuest quest, XFile photo) async {
    // Read once, from the XFile, so this works on Android, iOS and the web.
    final bytes = await photo.readAsBytes();
    if (!mounted) return;
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Save to your Memory Album?'),
        content: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(bytes, height: 220, fit: BoxFit.cover),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Save')),
        ],
      ),
    );
    if (save != true || !mounted) return;

    try {
      await runPreparingPhoto(
        context,
        () => _albumService.addPhoto(
          userId: userId,
          source: bytes,
          capacity: _albumCapacity,
          questId: quest.id,
          questName: quest.name,
          locationName: quest.locationName,
        ),
      );
      _showMessage('Saved to your Memory Album.');
    } on StateError catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Could not save the photo: $error');
    }
  }

  Future<void> _startChallenge() async {
    final quest = _quest;

    final blocked = _blockedReason();
    if (blocked != null) {
      _showMessage(blocked);
      return;
    }

    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null) {
      _showMessage('You need to be signed in to complete a quest.');
      return;
    }

    if (quest.mode == 'photo') {
      await _completePhotoQuest(quest, userId);
      return;
    }

    if (quest.isQuiz) {
      await _startQuiz(userId);
      return;
    }

    if (quest.mode != 'gps') return;

    setState(() => _isCompleting = true);

    try {
      if (!await _isNear(quest.latitude, quest.longitude, quest.locationName, 'check in')) return;
      await _recordCompletion(userId, quest, 'Checked in!');
    } catch (error) {
      _showMessage('Could not complete check-in: $error');
    } finally {
      if (mounted) setState(() => _isCompleting = false);
    }
  }

  Future<void> _checkInCheckpoint(QuestCheckpoint checkpoint) async {
    if (checkpoint.isCompleted || _checkingInCheckpointId != null) return;

    final blocked = _blockedReason();
    if (blocked != null) {
      _showMessage(blocked);
      return;
    }

    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null) {
      _showMessage('You need to be signed in to complete a quest.');
      return;
    }

    setState(() => _checkingInCheckpointId = checkpoint.id);

    try {
      if (!await _isNear(checkpoint.latitude, checkpoint.longitude, checkpoint.name, 'check in')) return;

      final before = _progress?.completionCount ?? 0;
      final updatedProgress = await _progressService.markCheckpointCompleted(userId, _quest, checkpoint.id);
      final finished = updatedProgress.completionCount > before;

      // Only notify once, at the moment the quest completes -- not on every
      // individual checkpoint check-in.
      if (finished) {
        await _notifyQuestCompleted(userId, _quest);
      }

      if (!mounted) return;
      setState(() => _applyProgress(updatedProgress));

      final done = currentCheckpointIds(_quest, updatedProgress).length;
      if (finished) {
        setState(() => _checkingInCheckpointId = null);
        await _celebrateCompletion(userId, _quest, message: 'Checked in at ${checkpoint.name}!');
        if (mounted) await maybePromptGuestSave(context, questsCompleted: 1);
      } else {
        _showMessage('Checked in at ${checkpoint.name}! $done of ${_quest.requiredCheckpointCount} done.');
      }
    } on StateError catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Could not check in: $error');
    } finally {
      if (mounted) setState(() => _checkingInCheckpointId = null);
    }
  }

  Future<XFile?> _pickChallengePhoto() =>
      ImagePicker().pickImage(source: ImageSource.camera, maxWidth: albumPickEdge, maxHeight: albumPickEdge, imageQuality: 85);

  /// Web only: after the location check, the player taps "Open camera" so
  /// the browser gets a fresh tap to open the camera from. The picker is
  /// started inside that tap.
  Future<XFile?> _askToOpenCameraOnWeb(CampusQuest quest) async {
    if (!mounted) return null;
    final pending = await showDialog<Future<XFile?>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Take the challenge photo'),
        content: Text(
          quest.locationName.isEmpty
              ? "You're at the right spot. Open your camera to take the photo."
              : "You're at ${quest.locationName}. Open your camera to take the photo.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(_pickChallengePhoto()),
            child: const Text('Open camera'),
          ),
        ],
      ),
    );
    return pending == null ? null : await pending;
  }

  Future<void> _completePhotoQuest(CampusQuest quest, String userId) async {
    setState(() => _isCompleting = true);
    XFile? taken;

    try {
      // A photo challenge is taken at the quest's place.
      if (quest.hasMapPosition &&
          !await _isNear(quest.latitude, quest.longitude, quest.locationName, 'take the challenge photo')) {
        return;
      }

      XFile? photo;
      try {
        // Camera specifically (not gallery) -- a photo challenge should
        // prove you're there right now, not let you submit an old photo.
        // Browsers only open the camera straight from a tap, and the
        // location check above takes too long for the original tap to
        // count, so on the web the player taps "Open camera" first.
        photo = kIsWeb && quest.hasMapPosition
            ? await _askToOpenCameraOnWeb(quest)
            : await _pickChallengePhoto();
      } catch (error) {
        _showMessage('Could not open the camera: $error');
        return;
      }

      if (photo == null) return; // Player cancelled -- nothing to report.
      taken = photo;

      // The photo confirms a challenge photo was taken just now. It's only
      // kept if the player chooses to save it to their Memory Album.
      final isNew = await _recordCompletion(userId, quest, 'Photo captured!');
      if (isNew && _albumCapacity > 0 && mounted) await _offerAlbumSave(userId, quest, photo);
    } catch (error) {
      _showMessage('Could not complete this quest: $error');
    } finally {
      // Discard the temporary photo -- it was only ever needed for this
      // moment of verification, never persisted anywhere.
      if (taken != null) await deleteTemporaryPhoto(taken);
      if (mounted) setState(() => _isCompleting = false);
    }
  }

  /// Location check (when required), uses up one try, then opens the quiz.
  /// "Try again" on the result screen comes back here for the next try.
  Future<void> _startQuiz(String userId) async {
    final quest = _quest;
    setState(() => _isCompleting = true);

    QuestProgress? started;
    try {
      if (quest.quizNeedsLocation &&
          !await _isNear(quest.latitude, quest.longitude, quest.locationName, 'answer this quiz')) {
        return;
      }
      started = await _progressService.startQuizAttempt(userId, quest);
      if (mounted) setState(() => _applyProgress(started));
    } on StateError catch (error) {
      _showMessage(error.message);
      return;
    } catch (error) {
      _showMessage('Could not start the quiz: $error');
      return;
    } finally {
      if (mounted) setState(() => _isCompleting = false);
    }

    // Every path that fails to start returns above, so a try was started.
    final attempt = started;
    if (!mounted) return;
    final questions = [...?quest.quiz?.playableQuestions];
    if (quest.quiz?.shuffleQuestions ?? false) questions.shuffle(math.Random());

    final outcome = await Navigator.of(context).push<QuizOutcome>(
      MaterialPageRoute(
        builder: (_) => QuizScreen(
          quest: quest,
          questions: questions,
          startedAt: attempt.quizAttempts.isNotEmpty ? attempt.quizAttempts.last.startedAt : DateTime.now(),
        ),
      ),
    );

    if (!mounted) return;
    final saved = outcome?.progress;
    if (saved != null) {
      final passedNow = saved.completionCount > attempt.completionCount;
      setState(() => _applyProgress(saved));
      // The quiz's result screen was the "quest complete" moment.
      if (passedNow) await _celebrateCompletion(userId, quest, showCard: false);
    } else {
      // Left half-way: the used try is already saved, so reload it.
      await _loadProgress();
    }
    if (outcome?.retry == true && mounted && _blockedReason() == null) {
      await _startQuiz(userId);
    }
  }

  void _handleNavTap(String label) {
    switch (label) {
      case 'Home':
        Navigator.of(context).popUntil((route) => route.isFirst);
        break;
      case 'Map':
        openCampusMap(context);
        break;
      case 'Quests':
        Navigator.of(context).pop();
        break;
      case 'Ranks':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LeaderboardScreen()));
        break;
      case 'Profile':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
        break;
      default:
        break;
    }
  }

  /// The quest's rules as short facts, from what the admin set.
  List<_RuleRow> _ruleRows() {
    final quest = _quest;
    final now = DateTime.now();
    final completions = _progress?.completionCount ?? 0;
    final rows = <_RuleRow>[];

    switch (quest.frequency) {
      case 'daily':
        rows.add(const _RuleRow(Icons.repeat, 'Repeats every day'));
        break;
      case 'weekly':
        rows.add(const _RuleRow(Icons.repeat, 'Repeats every week (from Monday)'));
        break;
      default:
        rows.add(const _RuleRow(Icons.looks_one_outlined, 'One-time quest'));
    }

    if (quest.repeats && !quest.isQuiz) {
      final max = quest.maxAttempts;
      if (max != null) {
        final left = (max - completions).clamp(0, max).toInt();
        rows.add(_RuleRow(Icons.flag_outlined, 'Up to $max completions · $left left'));
      } else if (completions > 0) {
        rows.add(_RuleRow(Icons.flag_outlined, 'Completed $completions ${completions == 1 ? 'time' : 'times'}'));
      }
    }

    if (quest.startAt != null && quest.isScheduled(now)) {
      rows.add(_RuleRow(Icons.event_outlined, 'Opens ${formatQuestDate(quest.startAt!)}'));
    }
    if (quest.endAt != null) {
      rows.add(_RuleRow(Icons.event_busy_outlined, 'Available until ${formatQuestDate(quest.endAt!)}'));
    }

    if (quest.isQuiz) {
      final quiz = quest.quiz ?? const QuestQuiz();
      final count = quiz.playableQuestions.length;
      rows.add(_RuleRow(Icons.quiz_outlined, '$count ${count == 1 ? 'question' : 'questions'} · pass with ${quiz.passingScore}%'));

      final max = quest.maxAttempts;
      if (max != null) {
        final per = quest.frequency == 'daily' ? ' a day' : (quest.frequency == 'weekly' ? ' a week' : '');
        final left = quizAttemptsLeft(quest, _progress, now) ?? max;
        rows.add(_RuleRow(Icons.flag_outlined, '$max ${max == 1 ? 'try' : 'tries'}$per · $left left'));
      }
      if (quest.timeLimitMinutes != null) {
        rows.add(_RuleRow(Icons.timer_outlined, '${quest.timeLimitMinutes} min to answer all the questions'));
      }
      rows.add(quest.quizNeedsLocation
          ? _RuleRow(
              Icons.my_location,
              'Answer within ${quest.gpsRadiusMeters.round()}m of ${quest.locationName.isEmpty ? 'the location' : quest.locationName}',
            )
          : const _RuleRow(Icons.public, 'Answer from anywhere'));

      final best = _progress?.bestQuizScore;
      if (best != null) rows.add(_RuleRow(Icons.emoji_events_outlined, 'Your best score: $best%'));
    }

    if (quest.mode == 'gps' || quest.mode == 'photo' || quest.mode == 'explore') {
      rows.add(_RuleRow(
        Icons.my_location,
        quest.mode == 'explore'
            ? 'Check in within ${quest.gpsRadiusMeters.round()}m of each checkpoint'
            : 'Be within ${quest.gpsRadiusMeters.round()}m of ${quest.locationName.isEmpty ? 'the location' : quest.locationName}',
      ));
    }

    if (quest.mode == 'explore' && quest.timeLimitMinutes != null) {
      rows.add(_RuleRow(Icons.timer_outlined, 'Finish within ${quest.timeLimitMinutes} min of your first check-in'));
    }

    return rows;
  }

  /// Time-limit status for an exploration round in progress, or null.
  _RuleRow? _timeLimitStatus() {
    final quest = _quest;
    final progress = _progress;
    final limit = quest.timeLimitMinutes;
    if (quest.mode != 'explore' || limit == null || progress == null || progress.startedAt == null) return null;

    final now = DateTime.now();
    if (isCompletedThisRound(quest, progress, now)) return null;
    final sameRound = progress.checkpointPeriod == questPeriodKey(quest.frequency, now);
    if (!sameRound || progress.completedCheckpointIds.isEmpty) return null;

    if (isTimeLimitExpired(quest, progress, now)) {
      return const _RuleRow(Icons.timer_off_outlined, 'Time ran out. Check in at a checkpoint to start again.');
    }
    final deadline = progress.startedAt!.add(Duration(minutes: limit));
    return _RuleRow(Icons.timer_outlined, 'Finish by ${formatQuestTime(deadline)}');
  }

  /// Opens the feedback form about this quest.
  void _reportProblem() {
    final quest = _quest;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => FeedbackScreen(
        initialType: 'quest',
        questId: quest.id,
        questName: quest.name,
        locationId: quest.locationId,
        locationName: quest.locationName,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final quest = _quest;
    final style = campusThemeStyle(quest.theme);
    final isCompleted = quest.state == 'completed';
    final blocked = _blockedReason();
    final hasEverCompleted = (_progress?.completionCount ?? 0) > 0;
    final isExplore = quest.mode == 'explore' && quest.checkpoints.isNotEmpty;
    final requiredCount = quest.requiredCheckpointCount;
    final allRequired = requiredCount >= quest.checkpoints.length;
    final nextCheckpointId = quest.orderedCheckpoints && quest.checkpoints.isNotEmpty
        ? quest.checkpoints.firstWhere((c) => !c.isCompleted, orElse: () => quest.checkpoints.first).id
        : null;
    final timeStatus = _timeLimitStatus();

    final rewardLocked = _rewardLocked;
    String buttonLabel;
    if (rewardLocked) {
      buttonLabel = 'Unlock in Rewards';
    } else if (isCompleted) {
      buttonLabel = _doneLabel;
    } else if (quest.isScheduled()) {
      buttonLabel = 'Opens ${formatQuestDate(quest.startAt!)}';
    } else if (quest.isQuiz && quizAttemptsLeft(quest, _progress) == 0) {
      buttonLabel = 'No tries left';
    } else if (blocked != null) {
      buttonLabel = 'Not available';
    } else if (quest.isQuiz) {
      buttonLabel = quizAttemptsThisRound(quest, _progress).isEmpty ? 'Start Quiz' : 'Try Again';
    } else {
      buttonLabel = 'Start Challenge';
    }

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _QuestHeader(colors: colors, quest: quest, style: style, cover: _cover ?? quest.coverThumbBytes),
                  Padding(
                    padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context, regular: 20), 18, AppLayout.pagePadding(context, regular: 20), 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _StatCard(
                                icon: Icons.bolt,
                                label: 'XP Reward',
                                value: '+${quest.xpReward} XP',
                                background: colors.xpBackground,
                                foreground: colors.xpText,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _StatCard(
                                icon: Icons.star,
                                label: 'Points',
                                value: '+${quest.points}',
                                background: colors.pointsBackground,
                                foreground: colors.pointsText,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _StatCard(
                                icon: Icons.access_time,
                                label: 'Est. Time',
                                value: '${quest.estimatedMinutes} min',
                                background: colors.timeBackground,
                                foreground: colors.timeText,
                              ),
                            ),
                          ],
                        ),

                        if (quest.description.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          Text('About this Quest', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
                          const SizedBox(height: 10),
                          _TextCard(colors: colors, text: quest.description),
                        ],

                        if (quest.instructions.trim().isNotEmpty) ...[
                          const SizedBox(height: 20),
                          Text('How to Complete', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
                          const SizedBox(height: 10),
                          _TextCard(colors: colors, text: quest.instructions.trim()),
                        ],

                        if (quest.mode == 'photo' && quest.photoRequirements.trim().isNotEmpty) ...[
                          const SizedBox(height: 20),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: colors.warningBackground,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.photo_camera_outlined, size: 20, color: colors.warningText),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Your photo should show',
                                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.warningText),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        quest.photoRequirements.trim(),
                                        style: TextStyle(fontSize: 13.5, height: 1.4, color: colors.textPrimary),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),
                        Text('Quest Rules', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
                          child: Column(
                            children: _ruleRows()
                                .map((row) => Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      child: Row(
                                        children: [
                                          Icon(row.icon, size: 18, color: AppColors.brandGreen),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              row.text,
                                              style: TextStyle(fontSize: 13.5, color: colors.textPrimary, fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ))
                                .toList(),
                          ),
                        ),

                        if (_questBadges.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          ..._questBadges.map((badge) {
                            final earned = _earnedBadgeIds.contains(badge.id);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: InkWell(
                                onTap: () => showBadgeDetailSheet(
                                  context,
                                  badge: badge,
                                  earned: earned,
                                  requirement: 'Complete "${quest.name}"',
                                ),
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
                                  child: Row(
                                    children: [
                                      BadgeArtwork(badge: badge, earned: earned, size: 50),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(badge.name, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                                            const SizedBox(height: 2),
                                            Text(
                                              earned ? 'Unlocked · ${rarityLabel(badge.rarity)}' : 'Complete this quest to unlock',
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: earned ? colors.successText : colors.textSecondary,
                                                fontWeight: earned ? FontWeight.w800 : FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(Icons.chevron_right, color: colors.iconMuted),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                        ] else if (quest.badgeName != null) ...[
                          const SizedBox(height: 20),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
                            child: Row(
                              children: [
                                Stack(
                                  children: [
                                    Container(
                                      width: 46,
                                      height: 46,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFEDD5),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Icon(Icons.military_tech, color: Color(0xFFEA580C), size: 24),
                                    ),
                                    if (!hasEverCompleted)
                                      Positioned(
                                        right: -2,
                                        bottom: -2,
                                        child: Container(
                                          padding: const EdgeInsets.all(3),
                                          decoration: BoxDecoration(color: colors.cardBackground, shape: BoxShape.circle),
                                          child: Icon(Icons.lock, size: 13, color: colors.textSecondary),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(quest.badgeName!, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                                      const SizedBox(height: 2),
                                      Text(
                                        hasEverCompleted ? 'Unlocked' : 'Complete this quest to unlock',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: hasEverCompleted ? colors.successText : colors.textSecondary,
                                          fontWeight: hasEverCompleted ? FontWeight.w800 : FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),
                        Text('Quest Mode', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
                        const SizedBox(height: 10),
                        _ModePills(colors: colors, activeMode: quest.mode),

                        if (isExplore) ...[
                          const SizedBox(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  allRequired ? 'Visit All Checkpoints' : 'Visit Any $requiredCount of ${quest.checkpoints.length}',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${quest.completedCheckpointCount.clamp(0, requiredCount).toInt()}/$requiredCount done',
                                style: TextStyle(color: colors.successText, fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            quest.orderedCheckpoints
                                ? 'Visit them in order. Tap the next checkpoint when you\'re there to check in.'
                                : 'Tap a checkpoint when you\'re physically there to check in.',
                            style: TextStyle(fontSize: 12, color: colors.textSecondary, fontStyle: FontStyle.italic),
                          ),
                          if (timeStatus != null) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(timeStatus.icon, size: 15, color: colors.warningText),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    timeStatus.text,
                                    style: TextStyle(fontSize: 12.5, color: colors.warningText, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 10),
                          ...quest.checkpoints.asMap().entries.map((entry) {
                            final index = entry.key;
                            final checkpoint = entry.value;
                            final isCheckingInThis = _checkingInCheckpointId == checkpoint.id;
                            final waitingTurn = nextCheckpointId != null && !checkpoint.isCompleted && checkpoint.id != nextCheckpointId;
                            final canTap = !checkpoint.isCompleted &&
                                !waitingTurn &&
                                !isCompleted &&
                                blocked == null &&
                                _checkingInCheckpointId == null;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: InkWell(
                                onTap: canTap ? () => _checkInCheckpoint(checkpoint) : null,
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: checkpoint.isCompleted ? colors.successBackground : colors.cardBackground,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: checkpoint.isCompleted ? const Color(0xFFBEEBD1) : colors.cardBorder,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      if (isCheckingInThis)
                                        const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(strokeWidth: 2),
                                        )
                                      else
                                        Icon(
                                          checkpoint.isCompleted ? Icons.check_circle : Icons.radio_button_unchecked,
                                          color: checkpoint.isCompleted ? AppColors.brandGreenBright : colors.iconMuted,
                                          size: 20,
                                        ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          quest.orderedCheckpoints ? '${index + 1}. ${checkpoint.name}' : checkpoint.name,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                            color: checkpoint.isCompleted
                                                ? colors.successText
                                                : (waitingTurn ? colors.textSecondary : colors.textPrimary),
                                          ),
                                        ),
                                      ),
                                      if (!checkpoint.isCompleted && !isCheckingInThis)
                                        Icon(
                                          waitingTurn ? Icons.lock_outline : Icons.location_searching,
                                          size: 16,
                                          color: colors.iconMuted,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                        const SizedBox(height: 18),
                        Center(
                          child: TextButton.icon(
                            onPressed: _reportProblem,
                            icon: Icon(Icons.flag_outlined, size: 18, color: colors.textSecondary),
                            label: Text(
                              'Report a problem with this quest',
                              style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w700, fontSize: 13),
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

          // GPS and photo quests complete via the button. Exploration quests
          // complete by tapping checkpoints above, so a status line replaces
          // the button for those.
          SafeArea(
            top: false,
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context, regular: 20), 12, AppLayout.pagePadding(context, regular: 20), 12),
              child: isExplore && !rewardLocked
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                      decoration: BoxDecoration(
                        color: isCompleted ? colors.successBackground : colors.cardBackgroundSubtle,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: Text(
                          blocked ?? 'Check in at the checkpoints above to finish this quest.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: isCompleted ? colors.successText : colors.textSecondary,
                          ),
                        ),
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (blocked != null && !isCompleted && !quest.isScheduled()) ...[
                          Text(
                            blocked,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12.5, color: colors.textSecondary, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                        ],
                        GameButton(
                          label: buttonLabel,
                          onPressed: rewardLocked ? _openRewards : (blocked != null || _isCompleting ? null : _startChallenge),
                          loading: _isCompleting,
                          completed: isCompleted && !rewardLocked,
                        ),
                      ],
                    ),
            ),
          ),

          AppBottomNav(activeLabel: 'Quests', onTap: _handleNavTap),
        ],
      ),
    );
  }
}

class _RuleRow {
  const _RuleRow(this.icon, this.text);
  final IconData icon;
  final String text;
}

class _TextCard extends StatelessWidget {
  const _TextCard({required this.colors, required this.text});
  final AppColors colors;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
      child: Text(text, style: TextStyle(fontSize: 14, height: 1.4, color: colors.textPrimary)),
    );
  }
}

class _QuestHeader extends StatelessWidget {
  const _QuestHeader({required this.colors, required this.quest, required this.style, this.cover});
  final AppColors colors;
  final CampusQuest quest;
  final CampusThemeStyle style;
  final Uint8List? cover;

  @override
  Widget build(BuildContext context) {
    final photo = cover;
    // At least 230 px tall, as designed. It grows only when it must (under
    // a notch, or when large text makes the chips and title taller), so the
    // title never runs up under the back button.
    final topInset = MediaQuery.paddingOf(context).top;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 230),
      child: Stack(
        alignment: Alignment.bottomLeft,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: style.gradient),
              ),
            ),
          ),
          if (photo != null)
            Positioned.fill(child: Image.memory(photo, fit: BoxFit.cover, gaplessPlayback: true))
          else
            Positioned(
              right: -20,
              bottom: -20,
              child: Icon(style.icon, size: 140, color: Colors.white.withValues(alpha: 0.14)),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: 130,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: 0.6)],
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: 16,
            child: SafeArea(
              child: FloatingActionButton(
                heroTag: 'umsquest_quest_detail_back',
                mini: true,
                backgroundColor: colors.cardBackground,
                foregroundColor: AppColors.brandGreen,
                onPressed: () => Navigator.of(context).pop(),
                child: const Icon(Icons.arrow_back),
              ),
            ),
          ),
          // Not positioned, so it sets the header's height: room for the
          // back button (16 + 40 + 12) above, then the chips and title.
          SizedBox(
            width: double.infinity,
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, topInset + 16 + 40 + 12, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: difficultyBackground(quest.difficulty),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.local_fire_department, size: 13, color: difficultyForeground(quest.difficulty)),
                            const SizedBox(width: 4),
                            Text(
                              difficultyLabel(quest.difficulty),
                              style: TextStyle(color: difficultyForeground(quest.difficulty), fontWeight: FontWeight.w800, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          frequencyLabel(quest.frequency),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5),
                        ),
                      ),
                      if (quest.isStudentOnly)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: AppColors.studentFill, borderRadius: BorderRadius.circular(999)),
                          child: const Text(
                            'Student',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    quest.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                  if (quest.locationName.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.location_on, size: 14, color: Colors.white.withValues(alpha: 0.85)),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            quest.locationName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(height: 8),
          // Three cards share one row: on 320 px phones with large text the
          // label and value shrink slightly instead of wrapping.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(label, maxLines: 1, style: TextStyle(fontSize: 11, color: foreground.withValues(alpha: 0.85), fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, maxLines: 1, style: TextStyle(fontSize: 15, color: foreground, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

/// The four quest-mode pills: one row when they fit at full size, otherwise
/// two rows of two, so every label keeps the same size on narrow phones.
class _ModePills extends StatelessWidget {
  const _ModePills({required this.colors, required this.activeMode});
  final AppColors colors;
  final String activeMode;

  static const _modes = ['gps', 'photo', 'explore', 'quiz'];

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(_ModePill.labelStyle);
    final textScaler = MediaQuery.textScalerOf(context);
    var widestLabel = 0.0;
    for (final mode in _modes) {
      final painter = TextPainter(
        text: TextSpan(text: questModeLabel(mode), style: style),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      widestLabel = math.max(widestLabel, painter.width);
      painter.dispose();
    }
    // Icon 15 + gap 5 + side padding 12 + border 3, plus a little slack.
    final pillNeeds = widestLabel + 15 + 5 + 12 + 3 + 2;

    return LayoutBuilder(
      builder: (context, constraints) {
        final pills = [
          for (final mode in _modes) _ModePill(colors: colors, mode: mode, active: activeMode == mode),
        ];
        if ((constraints.maxWidth - 3 * 8) / 4 >= pillNeeds) {
          return Row(
            children: [pills[0], const SizedBox(width: 8), pills[1], const SizedBox(width: 8), pills[2], const SizedBox(width: 8), pills[3]],
          );
        }
        return Column(
          children: [
            Row(children: [pills[0], const SizedBox(width: 8), pills[1]]),
            const SizedBox(height: 8),
            Row(children: [pills[2], const SizedBox(width: 8), pills[3]]),
          ],
        );
      },
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({required this.colors, required this.mode, required this.active});
  final AppColors colors;
  final String mode;
  final bool active;

  static const labelStyle = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: active ? colors.successBackground : colors.cardBackground,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? AppColors.brandGreen : colors.cardBorder, width: active ? 1.5 : 1),
        ),
        // Safety net only: _ModePills already uses two rows when one row
        // would be too narrow.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(questModeIcon(mode), size: 15, color: active ? AppColors.brandGreen : colors.iconMuted),
              const SizedBox(width: 5),
              Text(
                questModeLabel(mode),
                maxLines: 1,
                style: labelStyle.copyWith(color: active ? AppColors.brandGreen : colors.iconMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
