import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_quest.dart';
import '../models/quest_progress.dart';
import '../models/quest_quiz.dart';
import '../services/auth_service.dart';
import '../widgets/app_layout.dart';
import '../widgets/guest_save_sheet.dart';
import '../services/notifications_service.dart';
import '../services/quest_progress_service.dart';
import '../theme/app_colors.dart';

/// What the quiz screen hands back to the quest detail screen.
class QuizOutcome {
  /// The saved progress after this try (null if it couldn't be saved).
  final QuestProgress? progress;

  /// The player chose "Try again".
  final bool retry;

  const QuizOutcome({this.progress, this.retry = false});
}

/// Plays one try of a quiz quest: one question at a time, an optional
/// countdown (the quest's time limit), then the result with a review.
///
/// The try was already counted by QuestProgressService.startQuizAttempt
/// before this screen opened, so leaving half-way uses it up. Correct
/// answers are only revealed once the player passes or has no tries left,
/// so a failed try can't simply be repeated with the answers.
class QuizScreen extends StatefulWidget {
  const QuizScreen({
    super.key,
    required this.quest,
    required this.questions,
    required this.startedAt,
  });

  final CampusQuest quest;

  /// Already in the order to show (shuffled when the admin asked for it).
  final List<QuizQuestion> questions;
  final DateTime startedAt;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final QuestProgressService _progressService = QuestProgressService();
  final NotificationsService _notificationsService = NotificationsService();

  late final List<int?> _answers = List<int?>.filled(widget.questions.length, null);
  int _index = 0;

  Timer? _timer;
  Duration? _timeLeft;

  bool _submitting = false;
  bool _submitted = false;
  String? _saveError;
  QuestProgress? _savedProgress;
  bool _completedNow = false;

  QuestQuiz get _quiz => widget.quest.quiz ?? const QuestQuiz();

  DateTime? get _deadline {
    final limit = widget.quest.timeLimitMinutes;
    return limit == null ? null : widget.startedAt.add(Duration(minutes: limit));
  }

  int get _correctCount {
    var count = 0;
    for (var i = 0; i < widget.questions.length; i++) {
      if (_answers[i] == widget.questions[i].correctIndex) count++;
    }
    return count;
  }

  @override
  void initState() {
    super.initState();
    final deadline = _deadline;
    if (deadline != null) {
      final left = deadline.difference(DateTime.now());
      _timeLeft = left.isNegative ? Duration.zero : left;
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tick() {
    final deadline = _deadline;
    if (deadline == null || _submitted) return;
    final left = deadline.difference(DateTime.now());
    if (left <= Duration.zero) {
      _timer?.cancel();
      setState(() => _timeLeft = Duration.zero);
      _submit(timeUp: true);
      return;
    }
    setState(() => _timeLeft = left);
  }

  Future<void> _submit({bool timeUp = false}) async {
    if (_submitting || (_submitted && _saveError == null)) return;
    final userId = context.read<AuthService>().currentUser?.uid;

    _timer?.cancel();
    setState(() {
      _submitting = true;
      _submitted = true;
      _saveError = null;
    });

    if (userId == null) {
      setState(() {
        _submitting = false;
        _saveError = 'You need to be signed in to save your result.';
      });
      return;
    }

    try {
      final before = (await _progressService.getProgress(userId, widget.quest.id))?.completionCount ?? 0;
      final progress = await _progressService.finishQuizAttempt(
        userId,
        widget.quest,
        correct: _correctCount,
        total: widget.questions.length,
      );
      final completedNow = progress.completionCount > before;

      if (completedNow) {
        // Best-effort -- a notification failing never undoes the result.
        try {
          await _notificationsService.notifyQuestCompleted(
            userId: userId,
            questName: widget.quest.name,
            points: widget.quest.points,
          );
        } catch (_) {
          // Not critical.
        }
      }

      if (!mounted) return;
      setState(() {
        _savedProgress = progress;
        _completedNow = completedNow;
      });
      if (completedNow) maybePromptGuestSave(context, questsCompleted: 1);
      if (timeUp) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Time\'s up! Your answers were submitted.')));
      }
    } catch (error) {
      if (mounted) setState(() => _saveError = 'Could not save your result: $error');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<bool> _confirmLeave() async {
    if (_submitted) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Leave this quiz?'),
        content: Text(
          widget.quest.maxAttempts != null
              ? 'Your answers won\'t be saved and this try will still count.'
              : 'Your answers won\'t be saved.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Keep going')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Leave')),
        ],
      ),
    );
    return leave ?? false;
  }

  Future<void> _close({bool retry = false}) async {
    if (!await _confirmLeave()) return;
    if (!mounted) return;
    Navigator.of(context).pop(QuizOutcome(progress: _savedProgress, retry: retry));
  }

  String _formatClock(Duration d) {
    final minutes = d.inMinutes;
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: colors.scaffoldBackground,
        body: Column(
          children: [
            _buildHeader(colors),
            Expanded(child: _submitted ? _buildResult(colors) : _buildQuestion(colors)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AppColors colors) {
    final total = widget.questions.length;
    final timeLeft = _timeLeft;
    final urgent = timeLeft != null && timeLeft.inSeconds < 60;

    return Container(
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
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => _close(),
                    icon: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                      child: const Icon(Icons.close, color: Colors.white, size: 20),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      widget.quest.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (timeLeft != null && !_submitted)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: urgent ? const Color(0xFFDC2626) : Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.timer_outlined, size: 14, color: Colors.white),
                          const SizedBox(width: 4),
                          Text(
                            _formatClock(timeLeft),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (!_submitted) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 0, 8),
                  child: Text(
                    'Question ${_index + 1} of $total',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : (_index + 1) / total,
                      minHeight: 6,
                      backgroundColor: Colors.white.withValues(alpha: 0.18),
                      valueColor: const AlwaysStoppedAnimation(Color(0xFF6EE7A0)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuestion(AppColors colors) {
    final question = widget.questions[_index];
    final selected = _answers[_index];
    final isLast = _index == widget.questions.length - 1;
    const letters = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context, regular: 20), 20, AppLayout.pagePadding(context, regular: 20), 12),
            children: [
              Text(
                question.question,
                style: TextStyle(fontSize: 19, height: 1.35, fontWeight: FontWeight.w800, color: colors.textPrimary),
              ),
              const SizedBox(height: 20),
              for (var i = 0; i < question.options.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    onTap: () => setState(() => _answers[_index] = i),
                    borderRadius: BorderRadius.circular(16),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: selected == i ? colors.successBackground : colors.cardBackground,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: selected == i ? AppColors.brandGreen : colors.cardBorder,
                          width: selected == i ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected == i ? AppColors.brandGreen : colors.cardBackgroundSubtle,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              i < letters.length ? letters[i] : '${i + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: selected == i ? Colors.white : colors.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              question.options[i],
                              style: TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, color: colors.textPrimary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(
              children: [
                if (_index > 0) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() => _index--),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        side: BorderSide(color: colors.cardBorder),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text('Back', style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: selected == null
                        ? null
                        : () {
                            if (isLast) {
                              _submit();
                            } else {
                              setState(() => _index++);
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandGreen,
                      disabledBackgroundColor: colors.progressTrack,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(
                      isLast ? 'Submit Answers' : 'Next',
                      style: TextStyle(
                        color: selected == null ? colors.textSecondary : Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResult(AppColors colors) {
    if (_submitting) {
      return const Center(child: CircularProgressIndicator());
    }

    final error = _saveError;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off, size: 40, color: colors.errorText),
              const SizedBox(height: 12),
              Text(error, textAlign: TextAlign.center, style: TextStyle(color: colors.textPrimary)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => _submit(),
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.brandGreen),
                child: const Text('Try saving again', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      );
    }

    final total = widget.questions.length;
    final correct = _correctCount;
    final score = QuestQuiz.scoreFor(correct, total);
    final passed = _quiz.passes(correct, total);
    final progress = _savedProgress;
    final triesLeft = quizAttemptsLeft(widget.quest, progress);
    final canRetry = !passed && triesLeft != 0 && widget.quest.isOpen() && !isCompletedThisRound(widget.quest, progress);
    final revealAnswers = passed || triesLeft == 0;
    final accent = passed ? colors.successText : colors.warningText;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context, regular: 20), 24, AppLayout.pagePadding(context, regular: 20), 12),
            children: [
              Center(
                child: SizedBox(
                  width: 128,
                  height: 128,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: score / 100,
                        strokeWidth: 10,
                        backgroundColor: colors.progressTrack,
                        valueColor: AlwaysStoppedAnimation(passed ? const Color(0xFF22C55E) : const Color(0xFFF59E0B)),
                      ),
                      Center(
                        child: Text(
                          '$score%',
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: colors.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                passed ? 'You passed!' : 'Not quite',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: accent),
              ),
              const SizedBox(height: 6),
              Text(
                '$correct of $total correct · ${_quiz.passingScore}% needed to pass',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: colors.textSecondary, fontWeight: FontWeight.w600),
              ),
              if (_completedNow) ...[
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _RewardChip(
                      icon: Icons.bolt,
                      text: '+${widget.quest.xpReward} XP',
                      background: const Color(0xFFFEF3C7),
                      foreground: const Color(0xFFB45309),
                    ),
                    _RewardChip(
                      icon: Icons.star,
                      text: '+${widget.quest.points} pts',
                      background: const Color(0xFFDBEAFE),
                      foreground: const Color(0xFF1D4ED8),
                    ),
                  ],
                ),
              ],
              if (!passed && triesLeft != null) ...[
                const SizedBox(height: 10),
                Text(
                  triesLeft == 0
                      ? 'No tries left${_roundSuffix()}.'
                      : '$triesLeft ${triesLeft == 1 ? 'try' : 'tries'} left${_roundSuffix()}.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: colors.textSecondary),
                ),
              ],
              const SizedBox(height: 22),
              Text('Your Answers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
              if (!revealAnswers) ...[
                const SizedBox(height: 4),
                Text(
                  'Correct answers are shown once you pass or run out of tries.',
                  style: TextStyle(fontSize: 12, color: colors.textSecondary, fontStyle: FontStyle.italic),
                ),
              ],
              const SizedBox(height: 10),
              for (var i = 0; i < total; i++) _buildReviewItem(colors, i, revealAnswers),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(
              children: [
                if (canRetry) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _close(retry: true),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        side: BorderSide(color: AppColors.brandGreen),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text('Try Again', style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _close(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandGreen,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Done', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _roundSuffix() {
    switch (widget.quest.frequency) {
      case 'daily':
        return ' today';
      case 'weekly':
        return ' this week';
      default:
        return '';
    }
  }

  Widget _buildReviewItem(AppColors colors, int index, bool revealAnswers) {
    final question = widget.questions[index];
    final answer = _answers[index];
    final isRight = answer == question.correctIndex;
    final answerText = answer != null && answer < question.options.length ? question.options[answer] : 'No answer';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isRight ? const Color(0xFFBEEBD1) : colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isRight ? Icons.check_circle : Icons.cancel,
                size: 20,
                color: isRight ? const Color(0xFF22C55E) : colors.errorText,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${index + 1}. ${question.question}',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, height: 1.3, color: colors.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your answer: $answerText',
                  style: TextStyle(fontSize: 13, color: isRight ? colors.successText : colors.errorText, fontWeight: FontWeight.w600),
                ),
                if (revealAnswers && !isRight) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Correct answer: ${question.options[question.correctIndex]}',
                    style: TextStyle(fontSize: 13, color: colors.successText, fontWeight: FontWeight.w700),
                  ),
                ],
                if (revealAnswers && question.explanation.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    question.explanation.trim(),
                    style: TextStyle(fontSize: 12.5, height: 1.4, color: colors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RewardChip extends StatelessWidget {
  const _RewardChip({required this.icon, required this.text, required this.background, required this.foreground});
  final IconData icon;
  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: foreground),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: foreground, fontWeight: FontWeight.w800, fontSize: 13)),
        ],
      ),
    );
  }
}
