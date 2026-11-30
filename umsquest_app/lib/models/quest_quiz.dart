/// One multiple-choice question of a quiz quest, as written in the admin
/// portal's Quest Management.
class QuizQuestion {
  final String id;
  final String question;
  final List<String> options;
  final int correctIndex;

  /// Shown after answering (may be empty).
  final String explanation;

  const QuizQuestion({
    required this.id,
    required this.question,
    required this.options,
    required this.correctIndex,
    this.explanation = '',
  });

  /// Usable in the app: has text, at least two options and a valid answer.
  bool get isPlayable =>
      question.trim().isNotEmpty && options.length >= 2 && correctIndex >= 0 && correctIndex < options.length;

  factory QuizQuestion.fromMap(Map<String, dynamic> map, int index) {
    return QuizQuestion(
      id: map['id'] as String? ?? 'q${index + 1}',
      question: map['question'] as String? ?? '',
      options: (map['options'] as List<dynamic>?)?.map((o) => '$o').toList() ?? const [],
      correctIndex: (map['correctIndex'] as num?)?.toInt() ?? -1,
      explanation: map['explanation'] as String? ?? '',
    );
  }
}

/// The quiz part of a quiz quest (`quests/{id}.quiz`).
class QuestQuiz {
  final List<QuizQuestion> questions;

  /// Percentage of correct answers needed to pass (1-100).
  final int passingScore;

  /// Show the questions in a different order on each attempt.
  final bool shuffleQuestions;

  const QuestQuiz({
    this.questions = const [],
    this.passingScore = 70,
    this.shuffleQuestions = false,
  });

  List<QuizQuestion> get playableQuestions => questions.where((q) => q.isPlayable).toList();

  /// Score out of 100 for [correct] right answers out of [total].
  static int scoreFor(int correct, int total) => total == 0 ? 0 : (correct * 100 / total).round();

  bool passes(int correct, int total) => total > 0 && scoreFor(correct, total) >= passingScore;

  static QuestQuiz? fromData(dynamic data) {
    if (data is! Map) return null;
    final map = Map<String, dynamic>.from(data);
    final rawQuestions = map['questions'] as List<dynamic>? ?? const [];
    return QuestQuiz(
      questions: [
        for (var i = 0; i < rawQuestions.length; i++)
          if (rawQuestions[i] is Map) QuizQuestion.fromMap(Map<String, dynamic>.from(rawQuestions[i] as Map), i),
      ],
      passingScore: ((map['passingScore'] as num?)?.toInt() ?? 70).clamp(1, 100).toInt(),
      shuffleQuestions: map['shuffleQuestions'] as bool? ?? false,
    );
  }
}
