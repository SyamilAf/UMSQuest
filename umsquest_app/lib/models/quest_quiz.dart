import 'localized_text.dart';

/// One multiple-choice question of a quiz quest, as written in the admin
/// portal's Quest Management.
class QuizQuestion {
  final String id;

  // The English, and its Bahasa Melayu from translations.ms.quiz (matched
  // by the question's id). The getters below give the app's language.
  final String questionEn;
  final List<String> optionsEn;
  final String explanationEn;
  final String? questionMs;
  final List<String>? optionsMs;
  final String? explanationMs;

  final int correctIndex;

  const QuizQuestion({
    required this.id,
    required String question,
    required List<String> options,
    required this.correctIndex,
    String explanation = '',
    this.questionMs,
    this.optionsMs,
    this.explanationMs,
  })  : questionEn = question,
        optionsEn = options,
        explanationEn = explanation;

  String get question => AppLanguage.pick(questionEn, questionMs);

  /// The answers. The Malay ones line up with the English by position, so
  /// they are used only when every answer has Malay (the right answer stays
  /// at [correctIndex] either way).
  List<String> get options {
    final malay = optionsMs;
    if (!AppLanguage.isMalay || malay == null) return optionsEn;
    if (malay.length != optionsEn.length || malay.any((o) => o.trim().isEmpty)) return optionsEn;
    return malay.map((o) => o.trim()).toList();
  }

  /// Shown after answering (may be empty).
  String get explanation => AppLanguage.pick(explanationEn, explanationMs);

  /// Usable in the app: has text, at least two options and a valid answer.
  /// (Judged on the English, so the language never changes which questions play.)
  bool get isPlayable =>
      questionEn.trim().isNotEmpty && optionsEn.length >= 2 && correctIndex >= 0 && correctIndex < optionsEn.length;

  /// [ms]: this question's item from translations.ms.quiz.questions, if any.
  factory QuizQuestion.fromMap(Map<String, dynamic> map, int index, {Map<String, dynamic>? ms}) {
    final malayOptions = ms?['options'];
    return QuizQuestion(
      id: map['id'] as String? ?? 'q${index + 1}',
      question: map['question'] as String? ?? '',
      options: (map['options'] as List<dynamic>?)?.map((o) => '$o').toList() ?? const [],
      correctIndex: (map['correctIndex'] as num?)?.toInt() ?? -1,
      explanation: map['explanation'] as String? ?? '',
      questionMs: ms == null ? null : msText(ms, 'question'),
      optionsMs: malayOptions is List ? malayOptions.map((o) => o is String ? o : '').toList() : null,
      explanationMs: ms == null ? null : msText(ms, 'explanation'),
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

  /// [ms]: the quest's translations.ms.quiz ({ questions: [{ id, ... }] }).
  static QuestQuiz? fromData(dynamic data, {Object? ms}) {
    if (data is! Map) return null;
    final map = Map<String, dynamic>.from(data);
    final rawQuestions = map['questions'] as List<dynamic>? ?? const [];
    final questionsMs = msById(ms is Map ? ms['questions'] : null);
    QuizQuestion read(int i) {
      final question = Map<String, dynamic>.from(rawQuestions[i] as Map);
      return QuizQuestion.fromMap(question, i, ms: questionsMs[question['id'] ?? 'q${i + 1}']);
    }

    return QuestQuiz(
      questions: [
        for (var i = 0; i < rawQuestions.length; i++)
          if (rawQuestions[i] is Map) read(i),
      ],
      passingScore: ((map['passingScore'] as num?)?.toInt() ?? 70).clamp(1, 100).toInt(),
      shuffleQuestions: map['shuffleQuestions'] as bool? ?? false,
    );
  }
}
