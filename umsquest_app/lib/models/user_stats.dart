/// A signed-in user's REAL, computed stats -- derived entirely from their
/// own QuestProgress records cross-referenced with quest data (see
/// computeUserStats in quest_progress_service.dart). Nothing here is
/// invented placeholder data; every field is a genuine count/sum.
///
/// weeklyPoints/monthlyPoints are fixed periods: points earned this week
/// (Monday to Sunday) and this calendar month, in the phone's local time.
/// They feed the leaderboard's Weekly/Monthly tabs, together with the week
/// and month they belong to (see LeaderboardEntry.weekKey/monthKey), so a
/// player who hasn't opened the app since last week shows 0 this week
/// instead of last week's total. totalPoints remains the lifetime figure
/// used everywhere else (dashboard, titles, badges).
///
/// currentStreak is genuinely computed from completedAt dates (consecutive
/// calendar days with at least one completion, ending today or yesterday
/// -- yesterday counts too, so the streak doesn't look broken before
/// today is even over). No separate tracking system needed for this after
/// all; it turned out to be fully derivable from data already collected.
///
/// studentPoints is a SUB-TOTAL of totalPoints -- specifically, points
/// earned only from quests tagged isStudentOnly (see CampusQuest). It's
/// the same underlying points, just also counted separately for Student
/// Features purposes: claiming a student-only reward checks THIS balance
/// (via a derived "Available Student Points" in RewardsScreen, same
/// pattern as the existing general Available Points), not totalPoints --
/// so spending on student rewards can never touch points earned from
/// general quests, and vice versa. Only meaningful for student accounts;
/// always 0 for external users since they can't complete student quests.
///
/// Rank itself still isn't a field here -- ranking requires comparing
/// against every OTHER user, which is what LeaderboardService (a
/// genuinely different, cross-user data source) is for, not something
/// derivable from one user's own stats alone.
class UserStats {
  final int totalXp;
  final int totalPoints;
  final int weeklyPoints;
  final int monthlyPoints;
  final int studentPoints;
  final int questsCompletedCount;
  final int badgesEarnedCount;
  final int questsCompletedToday;
  final int currentStreak;

  const UserStats({
    this.totalXp = 0,
    this.totalPoints = 0,
    this.weeklyPoints = 0,
    this.monthlyPoints = 0,
    this.studentPoints = 0,
    this.questsCompletedCount = 0,
    this.badgesEarnedCount = 0,
    this.questsCompletedToday = 0,
    this.currentStreak = 0,
  });

  /// Simple, deliberately easy-to-explain levelling formula: every 200 XP
  /// is one level. A flat per-level threshold rather than a scaling curve
  /// -- easy to retune later once there's real usage data to calibrate
  /// against, but not worth over-engineering before that data exists.
  static const int xpPerLevel = 200;

  int get level => (totalXp ~/ xpPerLevel) + 1;
  int get xpIntoCurrentLevel => totalXp % xpPerLevel;
  int get xpTargetForCurrentLevel => xpPerLevel;
}
