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
import '../models/localized_text.dart';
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
import '../widgets/campus_artwork.dart';
import '../widgets/game_nav_tile.dart';
import '../widgets/game_pressable.dart';
import '../widgets/game_ribbon.dart';
import '../widgets/game_sparkle.dart';
import '../widgets/event_bits.dart' show formatCount;
import '../widgets/campus_theme.dart';
import '../widgets/preparing_photo.dart';
import 'feedback_screen.dart';
import 'quiz_screen.dart';
import 'rewards_screen.dart';
import '../utils/friendly_error.dart';
import 'app_tabs.dart';
import '../widgets/app_icon.dart';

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
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RewardsScreen(initialTab: 'rewards', navTab: 'Quests')));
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
        questName: quest.nameEn,
        questNameMs: msText(quest.ms, 'name'),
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
            ? tr('Location is needed to $action. Allow location for this site in your browser settings, then try again.',
                'Lokasi diperlukan untuk $action. Benarkan lokasi untuk laman ini dalam tetapan pelayar anda, kemudian cuba lagi.')
            : tr('Location permission is needed to $action.', 'Kebenaran lokasi diperlukan untuk $action.'),
      );
      return false;
    }

    final position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
    final distanceMeters = Geolocator.distanceBetween(position.latitude, position.longitude, latitude, longitude);
    final radius = _quest.gpsRadiusMeters;

    if (distanceMeters > radius) {
      _showMessage(
        tr('You need to be within ${radius.round()}m of $placeName to $action. '
        'You are currently ${distanceMeters.round()}m away.', 'Anda perlu berada dalam lingkungan ${radius.round()}m dari $placeName untuk $action. Anda kini ${distanceMeters.round()}m dari sana.'),
      );
      return false;
    }
    return true;
  }

  String get _doneLabel {
    if (hasReachedMaxCompletions(_quest, _progress)) return tr('Completed', 'Selesai');
    switch (_quest.frequency) {
      case 'daily':
        return tr('Done today', 'Selesai hari ini');
      case 'weekly':
        return tr('Done this week', 'Selesai minggu ini');
      default:
        return tr('Completed', 'Selesai');
    }
  }

  String get _doneMessage {
    if (hasReachedMaxCompletions(_quest, _progress) && _quest.repeats) {
      return tr('You\'ve completed this quest the maximum number of times.', 'Anda telah menyelesaikan misi ini sebanyak had maksimum.');
    }
    switch (_quest.frequency) {
      case 'daily':
        return tr('Completed today. Come back tomorrow!', 'Selesai hari ini. Datang lagi esok!');
      case 'weekly':
        return tr('Completed this week. It opens again on Monday.', 'Selesai minggu ini. Misi ini dibuka semula pada hari Isnin.');
      default:
        return tr('You\'ve completed this quest.', 'Anda telah menyelesaikan misi ini.');
    }
  }

  /// Why the quest can't be played right now, or null when it can.
  String? _blockedReason() {
    final quest = _quest;
    final now = DateTime.now();
    if (!quest.isPublished) return tr('This quest is no longer available.', 'Misi ini tidak lagi tersedia.');
    if (quest.hasEnded(now)) return tr('This quest has ended.', 'Misi ini telah tamat.');
    if (quest.isScheduled(now)) return tr('This quest opens on ${formatQuestDate(quest.startAt!)}.', 'Misi ini dibuka pada ${formatQuestDate(quest.startAt!)}.');
    if (_rewardLocked) {
      return tr(
        'Claim the "${_lockRewardName ?? 'Challenge Access'}" reward in Rewards to unlock this quest.',
        'Tuntut ganjaran "${_lockRewardName ?? 'Akses Cabaran'}" dalam Ganjaran untuk membuka misi ini.',
      );
    }
    if (!QuestsService.supportedModes.contains(quest.mode)) {
      return tr('This quest type isn\'t available in this version of the app yet.', 'Jenis misi ini belum tersedia dalam versi aplikasi ini.');
    }
    if (isCompletedThisRound(quest, _progress, now)) return _doneMessage;
    if (quest.isQuiz) {
      if ((quest.quiz?.playableQuestions ?? const []).isEmpty) return tr('This quiz has no questions yet.', 'Kuiz ini belum mempunyai soalan.');
      if (quizAttemptsLeft(quest, _progress, now) == 0) {
        switch (quest.frequency) {
          case 'daily':
            return tr('No tries left today. Come back tomorrow!', 'Tiada cubaan lagi hari ini. Datang lagi esok!');
          case 'weekly':
            return tr('No tries left this week. It opens again on Monday.', 'Tiada cubaan lagi minggu ini. Dibuka semula pada hari Isnin.');
          default:
            return tr('You\'ve used all your tries for this quiz.', 'Anda telah menggunakan semua cubaan untuk kuiz ini.');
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
        title: Text(tr('Save to your Memory Album?', 'Simpan ke Album Kenangan anda?')),
        content: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(bytes, height: 220, fit: BoxFit.cover),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(tr('Not now', 'Bukan sekarang'))),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: Text(tr('Save', 'Simpan'))),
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
          // Saved with the photo: the English, like every stored copy.
          questName: quest.nameEn,
          locationName: quest.locationNameEn,
        ),
      );
      _showMessage(tr('Saved to your Memory Album.', 'Disimpan ke Album Kenangan anda.'));
    } on StateError catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage(tr('Could not save the photo. ${friendlyError(error)}', 'Foto tidak dapat disimpan. ${friendlyError(error)}'));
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
      _showMessage(tr('You need to be signed in to complete a quest.', 'Anda perlu log masuk untuk menyelesaikan misi.'));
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
      if (!await _isNear(quest.latitude, quest.longitude, quest.locationName, tr('check in', 'daftar masuk'))) return;
      await _recordCompletion(userId, quest, tr('Checked in!', 'Berjaya daftar masuk!'));
    } catch (error) {
      _showMessage(tr('Could not complete check-in. ${friendlyError(error)}', 'Daftar masuk tidak dapat diselesaikan. ${friendlyError(error)}'));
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
      _showMessage(tr('You need to be signed in to complete a quest.', 'Anda perlu log masuk untuk menyelesaikan misi.'));
      return;
    }

    setState(() => _checkingInCheckpointId = checkpoint.id);

    try {
      if (!await _isNear(checkpoint.latitude, checkpoint.longitude, checkpoint.name, tr('check in', 'daftar masuk'))) return;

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
        await _celebrateCompletion(userId, _quest, message: tr('Checked in at ${checkpoint.name}!', 'Berjaya daftar masuk di ${checkpoint.name}!'));
        if (mounted) await maybePromptGuestSave(context, questsCompleted: 1);
      } else {
        _showMessage(tr('Checked in at ${checkpoint.name}! $done of ${_quest.requiredCheckpointCount} done.', 'Berjaya daftar masuk di ${checkpoint.name}! $done daripada ${_quest.requiredCheckpointCount} selesai.'));
      }
    } on StateError catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage(tr('Could not check in. ${friendlyError(error)}', 'Tidak dapat daftar masuk. ${friendlyError(error)}'));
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
        title: Text(tr('Take the challenge photo', 'Ambil foto cabaran')),
        content: Text(
          quest.locationName.isEmpty
              ? tr("You're at the right spot. Open your camera to take the photo.",
                  'Anda berada di tempat yang betul. Buka kamera anda untuk mengambil foto.')
              : tr("You're at ${quest.locationName}. Open your camera to take the photo.",
                  'Anda berada di ${quest.locationName}. Buka kamera anda untuk mengambil foto.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(tr('Cancel', 'Batal'))),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(_pickChallengePhoto()),
            child: Text(tr('Open camera', 'Buka kamera')),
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
          !await _isNear(quest.latitude, quest.longitude, quest.locationName, tr('take the challenge photo', 'mengambil foto cabaran'))) {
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
        _showMessage(tr('Could not open the camera. ${friendlyError(error)}', 'Kamera tidak dapat dibuka. ${friendlyError(error)}'));
        return;
      }

      if (photo == null) return; // Player cancelled -- nothing to report.
      taken = photo;

      // The photo confirms a challenge photo was taken just now. It's only
      // kept if the player chooses to save it to their Memory Album.
      final isNew = await _recordCompletion(userId, quest, tr('Photo captured!', 'Foto berjaya diambil!'));
      if (isNew && _albumCapacity > 0 && mounted) await _offerAlbumSave(userId, quest, photo);
    } catch (error) {
      _showMessage(tr('Could not complete this quest. ${friendlyError(error)}', 'Misi ini tidak dapat diselesaikan. ${friendlyError(error)}'));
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
          !await _isNear(quest.latitude, quest.longitude, quest.locationName, tr('answer this quiz', 'menjawab kuiz ini'))) {
        return;
      }
      started = await _progressService.startQuizAttempt(userId, quest);
      if (mounted) setState(() => _applyProgress(started));
    } on StateError catch (error) {
      _showMessage(error.message);
      return;
    } catch (error) {
      _showMessage(tr('Could not start the quiz. ${friendlyError(error)}', 'Kuiz tidak dapat dimulakan. ${friendlyError(error)}'));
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

  /// The bar shows Quests, but a quest can be opened from anywhere, so
  /// every tab (Quests included) goes through openTab.
  void _handleNavTap(String label) => openTab(context, label);

  /// The quest's rules as short facts, from what the admin set.
  List<_RuleRow> _ruleRows() {
    final quest = _quest;
    final now = DateTime.now();
    final completions = _progress?.completionCount ?? 0;
    final rows = <_RuleRow>[];

    switch (quest.frequency) {
      case 'daily':
        rows.add(_RuleRow(Icons.repeat, tr('Repeats every day', 'Berulang setiap hari')));
        break;
      case 'weekly':
        rows.add(_RuleRow(Icons.repeat, tr('Repeats every week (from Monday)', 'Berulang setiap minggu (bermula hari Isnin)')));
        break;
      default:
        rows.add(_RuleRow(Icons.looks_one_outlined, tr('One-time quest', 'Misi sekali sahaja')));
    }

    if (quest.repeats && !quest.isQuiz) {
      final max = quest.maxAttempts;
      if (max != null) {
        final left = (max - completions).clamp(0, max).toInt();
        rows.add(_RuleRow(Icons.flag_outlined, tr('Up to $max completions · $left left', 'Sehingga $max kali · tinggal $left')));
      } else if (completions > 0) {
        rows.add(_RuleRow(Icons.flag_outlined, tr('Completed $completions ${completions == 1 ? 'time' : 'times'}', 'Diselesaikan $completions kali')));
      }
    }

    if (quest.startAt != null && quest.isScheduled(now)) {
      rows.add(_RuleRow(Icons.event_outlined, tr('Opens ${formatQuestDate(quest.startAt!)}', 'Dibuka ${formatQuestDate(quest.startAt!)}')));
    }
    if (quest.endAt != null) {
      rows.add(_RuleRow(Icons.event_busy_outlined, tr('Available until ${formatQuestDate(quest.endAt!)}', 'Tersedia hingga ${formatQuestDate(quest.endAt!)}')));
    }

    if (quest.isQuiz) {
      final quiz = quest.quiz ?? const QuestQuiz();
      final count = quiz.playableQuestions.length;
      rows.add(_RuleRow(Icons.quiz_outlined, tr('$count ${count == 1 ? 'question' : 'questions'} · pass with ${quiz.passingScore}%', '$count soalan · lulus dengan ${quiz.passingScore}%')));

      final max = quest.maxAttempts;
      if (max != null) {
        final per = quest.frequency == 'daily' ? tr(' a day', ' sehari') : (quest.frequency == 'weekly' ? tr(' a week', ' seminggu') : '');
        final left = quizAttemptsLeft(quest, _progress, now) ?? max;
        rows.add(_RuleRow(Icons.flag_outlined, tr('$max ${max == 1 ? 'try' : 'tries'}$per · $left left', '$max cubaan$per · tinggal $left')));
      }
      if (quest.timeLimitMinutes != null) {
        rows.add(_RuleRow(Icons.timer_outlined, tr('${quest.timeLimitMinutes} min to answer all the questions', '${quest.timeLimitMinutes} minit untuk menjawab semua soalan')));
      }
      rows.add(quest.quizNeedsLocation
          ? _RuleRow(
              Icons.my_location,
              tr(
                'Answer within ${quest.gpsRadiusMeters.round()}m of ${quest.locationName.isEmpty ? 'the location' : quest.locationName}',
                'Jawab dalam lingkungan ${quest.gpsRadiusMeters.round()}m dari ${quest.locationName.isEmpty ? 'lokasi tersebut' : quest.locationName}',
              ),
            )
          : _RuleRow(Icons.public, tr('Answer from anywhere', 'Jawab dari mana-mana sahaja')));

      final best = _progress?.bestQuizScore;
      if (best != null) rows.add(_RuleRow(Icons.emoji_events_outlined, tr('Your best score: $best%', 'Markah terbaik anda: $best%')));
    }

    if (quest.mode == 'gps' || quest.mode == 'photo' || quest.mode == 'explore') {
      rows.add(_RuleRow(
        Icons.my_location,
        quest.mode == 'explore'
            ? tr('Check in within ${quest.gpsRadiusMeters.round()}m of each checkpoint', 'Daftar masuk dalam lingkungan ${quest.gpsRadiusMeters.round()}m dari setiap titik semak')
            : tr(
                'Be within ${quest.gpsRadiusMeters.round()}m of ${quest.locationName.isEmpty ? 'the location' : quest.locationName}',
                'Berada dalam lingkungan ${quest.gpsRadiusMeters.round()}m dari ${quest.locationName.isEmpty ? 'lokasi tersebut' : quest.locationName}',
              ),
      ));
    }

    if (quest.mode == 'explore' && quest.timeLimitMinutes != null) {
      rows.add(_RuleRow(Icons.timer_outlined, tr('Finish within ${quest.timeLimitMinutes} min of your first check-in', 'Selesaikan dalam masa ${quest.timeLimitMinutes} minit dari daftar masuk pertama anda')));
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
      return _RuleRow(Icons.timer_off_outlined, tr('Time ran out. Check in at a checkpoint to start again.', 'Masa telah tamat. Daftar masuk di mana-mana titik semak untuk bermula semula.'));
    }
    final deadline = progress.startedAt!.add(Duration(minutes: limit));
    return _RuleRow(Icons.timer_outlined, tr('Finish by ${formatQuestTime(deadline)}', 'Selesaikan sebelum ${formatQuestTime(deadline)}'));
  }

  /// Opens the feedback form about this quest.
  void _reportProblem() {
    final quest = _quest;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => FeedbackScreen(
        initialType: 'quest',
        questId: quest.id,
        // Sent to the admins with the feedback, so in English.
        questName: quest.nameEn,
        locationId: quest.locationId,
        locationName: quest.locationNameEn,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final quest = _quest;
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
      buttonLabel = tr('Unlock in Rewards', 'Buka dalam Ganjaran');
    } else if (isCompleted) {
      buttonLabel = _doneLabel;
    } else if (quest.isScheduled()) {
      buttonLabel = tr('Opens ${formatQuestDate(quest.startAt!)}', 'Dibuka ${formatQuestDate(quest.startAt!)}');
    } else if (quest.isQuiz && quizAttemptsLeft(quest, _progress) == 0) {
      buttonLabel = tr('No tries left', 'Tiada cubaan lagi');
    } else if (blocked != null) {
      buttonLabel = tr('Not available', 'Tidak tersedia');
    } else if (quest.isQuiz) {
      buttonLabel = quizAttemptsThisRound(quest, _progress).isEmpty ? tr('Start Quiz', 'Mula Kuiz') : tr('Try Again', 'Cuba Lagi');
    } else {
      buttonLabel = tr('Start Challenge', 'Mula Cabaran');
    }

    final pad = AppLayout.pagePadding(context, regular: 20);
    // The Start button is the screen's hero: gold, glowing, raised. Only
    // while it can be pressed; done and blocked states stay flat.
    final heroAction = rewardLocked || (!isCompleted && blocked == null);
    final board = _boardColors(colors);
    final doneCheckpoints = quest.completedCheckpointCount.clamp(0, requiredCount).toInt();

    return Scaffold(
      backgroundColor: board.last,
      body: Column(
        children: [
          Expanded(
            // The game board: the theme gradient with its contour lines,
            // with the parchment panels laid on it.
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: board),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CampusContours(seed: CampusArtwork.seedOf(quest.id) + 1, color: Colors.white.withValues(alpha: 0.05)),
                  ),
                  Column(
                    children: [
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    _QuestHeader(quest: quest, cover: _cover ?? quest.coverThumbBytes),
                                    Padding(
                                      padding: EdgeInsets.fromLTRB(pad, 6, pad, 12),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          _RewardBand(quest: quest),

                                          if (quest.description.isNotEmpty) ...[
                                            const SizedBox(height: 16),
                                            _DetailPanel(icon: Icons.menu_book_rounded, title: tr('About this Quest', 'Tentang Misi Ini'), child: _PanelText(quest.description)),
                                          ],

                                          if (quest.instructions.trim().isNotEmpty) ...[
                                            const SizedBox(height: 14),
                                            _DetailPanel(icon: Icons.checklist_rounded, title: tr('How to Complete', 'Cara Menyelesaikan'), child: _PanelText(quest.instructions.trim())),
                                          ],

                                          if (quest.mode == 'photo' && quest.photoRequirements.trim().isNotEmpty) ...[
                                            const SizedBox(height: 14),
                                            _DetailPanel(
                                              icon: Icons.photo_camera_rounded,
                                              title: tr('Your Photo Should Show', 'Foto Anda Perlu Menunjukkan'),
                                              child: _PanelText(quest.photoRequirements.trim()),
                                            ),
                                          ],

                                          const SizedBox(height: 14),
                                          _DetailPanel(
                                            icon: Icons.shield_rounded,
                                            title: tr('Quest Rules', 'Peraturan Misi'),
                                            child: Column(
                                              children: [
                                                for (final (i, row) in _ruleRows().indexed) ...[
                                                  if (i > 0) const SizedBox(height: 8),
                                                  _RulePill(icon: row.icon, text: row.text),
                                                ],
                                              ],
                                            ),
                                          ),

                                          if (_questBadges.isNotEmpty) ...[
                                            const SizedBox(height: 14),
                                            _DetailPanel(
                                              icon: Icons.military_tech_rounded,
                                              title: _questBadges.length == 1 ? tr('Quest Badge', 'Lencana Misi') : tr('Quest Badges', 'Lencana Misi'),
                                              child: Column(
                                                children: [
                                                  for (final (i, badge) in _questBadges.indexed) ...[
                                                    if (i > 0) const SizedBox(height: 10),
                                                    Builder(
                                                      builder: (context) {
                                                        final earned = _earnedBadgeIds.contains(badge.id);
                                                        return _PanelRow(
                                                          onTap: () => showBadgeDetailSheet(
                                                            context,
                                                            badge: badge,
                                                            earned: earned,
                                                            requirement: tr('Complete "${quest.name}"', 'Selesaikan "${quest.name}"'),
                                                          ),
                                                          leading: BadgeArtwork(badge: badge, earned: earned, size: 46),
                                                          title: badge.name,
                                                          subtitle: earned ? tr('Unlocked · ${rarityLabel(badge.rarity)}', 'Dibuka · ${rarityLabel(badge.rarity)}') : tr('Complete this quest to unlock', 'Selesaikan misi ini untuk membukanya'),
                                                          subtitleColor: earned ? colors.successText : null,
                                                          trailing: AppIcon(Icons.chevron_right_rounded, color: colors.textSecondary),
                                                        );
                                                      },
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ] else if (quest.badgeName != null) ...[
                                            const SizedBox(height: 14),
                                            _DetailPanel(
                                              icon: Icons.military_tech_rounded,
                                              title: tr('Quest Badge', 'Lencana Misi'),
                                              child: _PanelRow(
                                                leading: Container(
                                                  width: 46,
                                                  height: 46,
                                                  decoration: BoxDecoration(color: colors.warningBackground, borderRadius: BorderRadius.circular(14)),
                                                  child: AppIcon(hasEverCompleted ? Icons.military_tech : Icons.lock_rounded, color: colors.warningText, size: 24),
                                                ),
                                                title: quest.badgeName!,
                                                subtitle: hasEverCompleted ? tr('Unlocked', 'Dibuka') : tr('Complete this quest to unlock', 'Selesaikan misi ini untuk membukanya'),
                                                subtitleColor: hasEverCompleted ? colors.successText : null,
                                              ),
                                            ),
                                          ],

                                          const SizedBox(height: 14),
                                          _DetailPanel(
                                            icon: Icons.sports_esports_rounded,
                                            title: tr('Quest Mode', 'Mod Misi'),
                                            child: _ModePills(colors: colors, activeMode: quest.mode),
                                          ),

                                          if (isExplore) ...[
                                            const SizedBox(height: 14),
                                            _DetailPanel(
                                              icon: Icons.flag_rounded,
                                              title: allRequired ? tr('Visit All Checkpoints', 'Lawati Semua Titik Semak') : tr('Visit Any $requiredCount of ${quest.checkpoints.length}', 'Lawati Mana-mana $requiredCount daripada ${quest.checkpoints.length}'),
                                              trailing: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: colors.successBackground,
                                                  borderRadius: BorderRadius.circular(999),
                                                  border: Border.all(color: colors.successBorder),
                                                ),
                                                child: Text(
                                                  '$doneCheckpoints/$requiredCount',
                                                  semanticsLabel: tr('$doneCheckpoints of $requiredCount done', '$doneCheckpoints daripada $requiredCount selesai'),
                                                  style: TextStyle(color: colors.successText, fontWeight: FontWeight.w900, fontSize: 12.5),
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                                children: [
                                                  Text(
                                                    quest.orderedCheckpoints
                                                        ? tr('Visit them in order. Tap the next checkpoint when you\'re there to check in.', 'Lawati mengikut urutan. Ketik titik semak seterusnya apabila anda berada di sana untuk daftar masuk.')
                                                        : tr('Tap a checkpoint when you\'re physically there to check in.', 'Ketik titik semak apabila anda benar-benar berada di sana untuk daftar masuk.'),
                                                    style: TextStyle(fontSize: 12.5, height: 1.35, color: colors.textSecondary, fontWeight: FontWeight.w600),
                                                  ),
                                                  if (timeStatus != null) ...[
                                                    const SizedBox(height: 8),
                                                    Row(
                                                      children: [
                                                        AppIcon(timeStatus.icon, size: 15, color: colors.warningText),
                                                        const SizedBox(width: 6),
                                                        Expanded(
                                                          child: Text(
                                                            timeStatus.text,
                                                            style: TextStyle(fontSize: 12.5, color: colors.warningText, fontWeight: FontWeight.w800),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                  for (final (index, checkpoint) in quest.checkpoints.indexed) ...[
                                                    const SizedBox(height: 10),
                                                    Builder(
                                                      builder: (context) {
                                                        final isCheckingInThis = _checkingInCheckpointId == checkpoint.id;
                                                        final waitingTurn =
                                                            nextCheckpointId != null && !checkpoint.isCompleted && checkpoint.id != nextCheckpointId;
                                                        final canTap =
                                                            !checkpoint.isCompleted &&
                                                            !waitingTurn &&
                                                            !isCompleted &&
                                                            blocked == null &&
                                                            _checkingInCheckpointId == null;
                                                        return _PanelRow(
                                                          onTap: canTap ? () => _checkInCheckpoint(checkpoint) : null,
                                                          done: checkpoint.isCompleted,
                                                          leading: isCheckingInThis
                                                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                                                              : AppIcon(
                                                                  checkpoint.isCompleted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                                                  color: checkpoint.isCompleted ? colors.successText : colors.textSecondary,
                                                                  size: 22,
                                                                ),
                                                          title: quest.orderedCheckpoints ? '${index + 1}. ${checkpoint.name}' : checkpoint.name,
                                                          titleColor: checkpoint.isCompleted ? colors.successText : (waitingTurn ? colors.textSecondary : null),
                                                          trailing: checkpoint.isCompleted || isCheckingInThis
                                                              ? null
                                                              : AppIcon(
                                                                  waitingTurn ? Icons.lock_outline_rounded : Icons.location_searching_rounded,
                                                                  size: 18,
                                                                  color: colors.textSecondary,
                                                                ),
                                                        );
                                                      },
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 10),
                                          Center(
                                            child: TextButton.icon(
                                              onPressed: _reportProblem,
                                              icon: AppIcon(Icons.flag_outlined, size: 18, color: Colors.white.withValues(alpha: 0.88)),
                                              label: Text(
                                                tr('Report a problem with this quest', 'Laporkan masalah tentang misi ini'),
                                                style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontWeight: FontWeight.w700, fontSize: 13),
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
                            // The panels fade out above the Start button
                            // instead of stopping at a hard edge.
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: 20,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [board.last.withValues(alpha: 0), Color.lerp(board.first, board.last, 0.9)!],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // GPS and photo quests complete via the button. Exploration
                      // quests complete by tapping checkpoints above, so a status
                      // line replaces the button for those.
                      SafeArea(
                        top: false,
                        bottom: false,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(pad, 8, pad, 14),
                          child: isExplore && !rewardLocked
                              ? Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: isCompleted ? colors.successBackground : colors.panelWarm,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: isCompleted ? colors.successBorder : colors.panelWarmBorder),
                                  ),
                                  child: Text(
                                    blocked ?? tr('Check in at the checkpoints above to finish this quest.', 'Daftar masuk di titik semak di atas untuk menyelesaikan misi ini.'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontWeight: FontWeight.w800, color: isCompleted ? colors.successText : colors.textSecondary),
                                  ),
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (blocked != null && !isCompleted && !quest.isScheduled()) ...[
                                      Text(
                                        blocked,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.9), fontWeight: FontWeight.w700),
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                    if (heroAction)
                                      GameButton.hero(
                                        label: buttonLabel,
                                        icon: rewardLocked ? Icons.lock_open_rounded : (quest.isQuiz ? Icons.quiz_rounded : Icons.explore_rounded),
                                        onPressed: rewardLocked ? _openRewards : (_isCompleting ? null : _startChallenge),
                                        loading: _isCompleting,
                                        shine: true,
                                      )
                                    else
                                      GameButton(label: buttonLabel, onPressed: null, completed: isCompleted),
                                  ],
                                ),
                        ),
                      ),
                    ],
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

  /// The board's gradient: the App Theme's header colours, a little deeper
  /// in dark mode so the parchment panels stay the brightest thing.
  static List<Color> _boardColors(AppColors colors) {
    final start = AppColors.headerGradientStart;
    final end = AppColors.headerGradientEnd;
    if (!colors.isDark) return [start, end];
    return [Color.lerp(start, Colors.black, 0.3)!, Color.lerp(end, Colors.black, 0.3)!];
  }
}

class _RuleRow {
  const _RuleRow(this.icon, this.text);
  final IconData icon;
  final String text;
}

/// The top of the quest (DESIGN.md, "Quest details"): the admin's cover
/// photo (or the theme artwork) with the "Quest Details" ribbon and a close
/// button, then the location, the quest's name and its pills. The picture
/// fades out at the bottom into the board, so the reward band below sits
/// on one surface with it.
class _QuestHeader extends StatelessWidget {
  const _QuestHeader({required this.quest, this.cover});
  final CampusQuest quest;
  final Uint8List? cover;

  static const _titleShadows = [
    Shadow(color: Color(0x73000000), offset: Offset(0, 2), blurRadius: 8),
    Shadow(color: Color(0x40000000), offset: Offset(0, 1), blurRadius: 1),
  ];

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned.fill(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black, Colors.black, Colors.transparent],
              stops: [0, 0.72, 1],
            ).createShader(bounds),
            child: CampusArtwork(theme: quest.theme, seed: CampusArtwork.seedOf(quest.id), photo: cover, iconSize: 140, scrim: true),
          ),
        ),
        // Not positioned, so it sets the header's height: the top row, room
        // for the picture to show, then the location, title and pills. It
        // grows with large text and under a notch.
        Padding(
          padding: EdgeInsets.fromLTRB(16, topInset + 8, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SizedBox(width: 48),
                  Expanded(
                    child: Center(child: GameRibbon(label: tr('Quest Details', 'Butiran Misi'), onPhoto: true)),
                  ),
                  _CloseButton(onTap: () => Navigator.of(context).pop()),
                ],
              ),
              const SizedBox(height: 96),
              if (quest.locationName.isNotEmpty) ...[
                _GlassPill(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppIcon(Icons.location_on_rounded, size: 15, color: Colors.white),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          quest.locationName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                quest.name,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  height: 1.12,
                  letterSpacing: -0.4,
                  shadows: _titleShadows,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _RaisedPill(
                    fill: difficultyBackground(quest.difficulty),
                    ink: difficultyForeground(quest.difficulty),
                    icon: Icons.local_fire_department_rounded,
                    label: difficultyLabel(quest.difficulty),
                  ),
                  _GlassPill(
                    child: Text(
                      frequencyLabel(quest.frequency),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                    ),
                  ),
                  if (quest.isStudentOnly) _RaisedPill(fill: AppColors.studentFill, ink: Colors.white, icon: Icons.school_rounded, label: tr('Student', 'Pelajar')),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The round close button on the header's photo: 40 px drawn, 48 px to
/// tap.
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr('Close', 'Tutup'),
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withValues(alpha: 0.42),
                border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 1.5),
              ),
              child: const AppIcon(Icons.close_rounded, color: Colors.white, size: 22),
            ),
          ),
        ),
      ),
    );
  }
}

/// A dark see-through pill on the photo (the location, how often the
/// quest repeats). No blur: a tint and a light rim.
class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: child,
    );
  }
}

/// A solid pill that stands off the photo (difficulty, Student): its own
/// colours with a light top and a soft drop.
class _RaisedPill extends StatelessWidget {
  const _RaisedPill({required this.fill, required this.ink, required this.icon, required this.label});
  final Color fill;
  final Color ink;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(fill, Colors.white, 0.25)!, fill]),
        border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
        boxShadow: const [BoxShadow(color: Color(0x40000000), offset: Offset(0, 2), blurRadius: 5)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 14, color: ink),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: ink, fontWeight: FontWeight.w900, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// XP, points and time on one gold-rimmed parchment band (DESIGN.md,
/// "Quest details"): what the quest is worth, the first thing under its
/// name. Two still sparkles on the rim (the hero's sparkle budget).
class _RewardBand extends StatelessWidget {
  const _RewardBand({required this.quest});
  final CampusQuest quest;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final divider = Container(
      width: 1.5,
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.treasureGoldDeep.withValues(alpha: 0),
            AppColors.treasureGoldDeep.withValues(alpha: 0.7),
            AppColors.treasureGoldDeep.withValues(alpha: 0),
          ],
        ),
      ),
    );
    return Semantics(
      container: true,
      label: tr('Rewards: ${quest.xpReward} XP and ${formatCount(quest.points)} points. About ${quest.estimatedMinutes} minutes.', 'Ganjaran: ${quest.xpReward} XP dan ${formatCount(quest.points)} mata. Kira-kira ${quest.estimatedMinutes} minit.'),
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.treasureGoldLight, AppColors.treasureGold, AppColors.treasureGoldDeep, AppColors.treasureGold],
                stops: [0, 0.35, 0.7, 1],
              ),
              boxShadow: const [BoxShadow(color: Color(0x4D000000), offset: Offset(0, 8), blurRadius: 18)],
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(19.5), color: colors.panelWarm, gradient: _parchment(colors)),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _RewardStat(
                        icon: Icons.bolt_rounded,
                        value: '+${formatCount(quest.xpReward)} XP',
                        label: tr('XP Reward', 'Ganjaran XP'),
                        ink: colors.xpText,
                        wash: colors.xpBackground,
                      ),
                    ),
                    divider,
                    Expanded(
                      child: _RewardStat(
                        icon: Icons.star_rounded,
                        value: '+${formatCount(quest.points)}',
                        label: tr('Points', 'Mata'),
                        ink: colors.pointsText,
                        wash: colors.pointsBackground,
                      ),
                    ),
                    divider,
                    Expanded(
                      child: _RewardStat(
                        icon: Icons.schedule_rounded,
                        value: '${quest.estimatedMinutes} min',
                        label: tr('Est. Time', 'Anggaran Masa'),
                        ink: colors.timeText,
                        wash: colors.timeBackground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Positioned(top: -7, left: 16, child: GameSparkle(size: 15)),
          const Positioned(bottom: -5, right: 22, child: GameSparkle(size: 10)),
        ],
      ),
    );
  }
}

class _RewardStat extends StatelessWidget {
  const _RewardStat({required this.icon, required this.value, required this.label, required this.ink, required this.wash});
  final IconData icon;
  final String value;
  final String label;
  final Color ink;
  final Color wash;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(shape: BoxShape.circle, color: wash),
            child: AppIcon(icon, size: 19, color: ink),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(color: ink, fontWeight: FontWeight.w900, fontSize: 18, letterSpacing: -0.2),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w700, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// The parchment's light top: a little brighter where the light falls.
LinearGradient _parchment(AppColors colors) => LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color.lerp(colors.panelWarm, Colors.white, colors.isDark ? 0.04 : 0.7)!, colors.panelWarm],
  stops: const [0, 0.4],
);

/// One section of the quest on the board (DESIGN.md, "Quest details"): a
/// parchment panel with a raised icon tile and its heading.
class _DetailPanel extends StatelessWidget {
  const _DetailPanel({required this.icon, required this.title, required this.child, this.trailing});
  final IconData icon;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: colors.panelWarm,
        gradient: _parchment(colors),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.panelWarmBorder, width: 1.2),
        boxShadow: const [BoxShadow(color: Color(0x40000000), offset: Offset(0, 6), blurRadius: 16)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GameIconTile(icon: icon, tone: AppColors.brandGreen, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w900, fontSize: 17, letterSpacing: -0.2, height: 1.2),
                  ),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _PanelText extends StatelessWidget {
  const _PanelText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Text(text, style: TextStyle(fontSize: 14.5, height: 1.45, color: colors.textPrimary));
  }
}

/// One of the quest's rules as a pill inside the Rules panel.
class _RulePill extends StatelessWidget {
  const _RulePill({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = AppColors.readableOn(AppColors.brandGreen, colors.panelWarmInset, minContrast: 3);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.panelWarmInset,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.panelWarmBorder.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.brandGreen.withValues(alpha: colors.isDark ? 0.22 : 0.12),
            ),
            child: AppIcon(icon, size: 16, color: ink),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13.5, height: 1.3, color: colors.textPrimary, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// A row in a panel the player can act on (a badge, a checkpoint): a
/// raised parchment tile that squashes when pressed, or a green one once
/// [done].
class _PanelRow extends StatelessWidget {
  const _PanelRow({
    required this.leading,
    required this.title,
    this.subtitle,
    this.titleColor,
    this.subtitleColor,
    this.trailing,
    this.onTap,
    this.done = false,
  });
  final Widget leading;
  final String title;
  final String? subtitle;
  final Color? titleColor;
  final Color? subtitleColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final edge = done ? colors.successBorder : colors.panelWarmBorder;
    return GamePressable(
      onTap: onTap,
      builder: (context, pressed) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: done ? colors.successBackground : colors.panelWarm,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: edge, width: 1.2),
          boxShadow: [BoxShadow(color: edge, offset: Offset(0, pressed ? 1 : 3))],
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: titleColor ?? colors.textPrimary),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: subtitleColor ?? colors.textSecondary),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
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
        final pills = [for (final mode in _modes) _ModePill(colors: colors, mode: mode, active: activeMode == mode)];
        if ((constraints.maxWidth - 3 * 8) / 4 >= pillNeeds) {
          return Row(children: [pills[0], const SizedBox(width: 8), pills[1], const SizedBox(width: 8), pills[2], const SizedBox(width: 8), pills[3]]);
        }
        return Column(
          children: [
            Row(children: [pills[0], const SizedBox(width: 8), pills[1]]),
            const SizedBox(height: 10),
            Row(children: [pills[2], const SizedBox(width: 8), pills[3]]),
          ],
        );
      },
    );
  }
}

/// A quest mode. This quest's own mode is lit: the App Theme's colour
/// (deepened so white reads at 4.5:1), raised on its edge, with a soft
/// green glow. The others are quiet outlines.
class _ModePill extends StatelessWidget {
  const _ModePill({required this.colors, required this.mode, required this.active});
  final AppColors colors;
  final String mode;
  final bool active;

  static const labelStyle = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800);

  @override
  Widget build(BuildContext context) {
    final fill = AppColors.readableOn(AppColors.brandGreen, Colors.white);
    final ink = active ? Colors.white : colors.textSecondary;
    return Expanded(
      child: Semantics(
        selected: active,
        label: active ? tr('${questModeLabel(mode)}, this quest\'s mode', '${questModeLabel(mode)}, mod misi ini') : questModeLabel(mode),
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? fill : colors.panelWarm,
            gradient: active
                ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(fill, Colors.white, 0.16)!, fill])
                : null,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? Colors.white.withValues(alpha: 0.35) : colors.panelWarmBorder, width: 1.5),
            boxShadow: active
                ? [
                    BoxShadow(color: Color.lerp(fill, Colors.black, 0.4)!, offset: const Offset(0, 3)),
                    BoxShadow(color: AppColors.brandGreenBright.withValues(alpha: 0.45), offset: const Offset(0, 4), blurRadius: 12),
                  ]
                : null,
          ),
          // Safety net only: _ModePills already uses two rows when one row
          // would be too narrow.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(questModeIcon(mode), size: 15, color: ink),
                const SizedBox(width: 5),
                Text(questModeLabel(mode), maxLines: 1, style: labelStyle.copyWith(color: ink)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
