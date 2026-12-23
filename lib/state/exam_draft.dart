import '../data/content.dart';
import '../models/question.dart';
import 'session.dart';

/// A running mock exam.
class ExamDraft {
  ExamDraft({
    required this.questions,
    required this.deadline,
    required this.startedOn,
    this.index = 0,
    Map<String, Object>? answers,
    Set<String>? flagged,
  }) : answers = answers ?? {},
       flagged = flagged ?? {};

  final List<Question> questions;

  /// Wall clock, because timers stand still while the app sleeps.
  final DateTime deadline;
  final String startedOn;
  final Map<String, Object> answers;
  final Set<String> flagged;
  int index;

  int get firstOpen => questions.indexWhere((q) => !answers.containsKey(q.id));

  Map<String, dynamic> toJson() => {
    'ids': [for (final q in questions) q.id],
    'deadline': deadline.millisecondsSinceEpoch,
    'startedOn': startedOn,
    'index': index,
    'answers': {for (final e in answers.entries) e.key: encodeAnswer(e.value)},
    'flagged': flagged.toList(),
  };

  /// Null when a question has disappeared since: the exam cannot be completed.
  static ExamDraft? fromJson(Map<String, dynamic> j, Content content) {
    final questions = <Question>[];
    for (final id in (j['ids'] as List).cast<String>()) {
      final q = content.lessonOrExamQuestion(id);
      if (q == null) return null;
      questions.add(q);
    }
    if (questions.isEmpty) return null;
    final byId = {for (final q in questions) q.id: q};
    return ExamDraft(
      questions: questions,
      deadline: DateTime.fromMillisecondsSinceEpoch(j['deadline'] as int),
      startedOn: j['startedOn'] as String,
      index: (j['index'] as int).clamp(0, questions.length - 1),
      answers: {
        for (final e in (j['answers'] as Map<String, dynamic>).entries)
          if (byId[e.key] case final q?) e.key: ?decodeAnswer(q, e.value),
      },
      flagged: (j['flagged'] as List).cast<String>().toSet(),
    );
  }
}
