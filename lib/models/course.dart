import 'question.dart';
import 'scene.dart';

class Tip {
  Tip({required this.title, required this.text, required this.signs, this.scene});
  final String title;
  final String text;

  /// Shown with their short names as captions.
  final List<String> signs;
  final Scene? scene;

  Iterable<String> get allSigns => [...signs, ...?scene?.signs.map((s) => s.code)];

  factory Tip.fromJson(Map<String, dynamic> j) {
    checkKeys(j, {'title', 'text', 'signs', 'scene'}, 'tip');
    return Tip(
      title: j['title'] as String,
      text: j['text'] as String,
      signs: (j['signs'] as List? ?? const []).cast<String>(),
      scene: j['scene'] == null ? null : Scene.fromJson(j['scene'] as Map<String, dynamic>),
    );
  }
}

class Lesson {
  Lesson({required this.id, required this.title, required this.tips, required this.questions});
  final String id;
  final String title;
  final List<Tip> tips;
  final List<Question> questions;

  factory Lesson.fromJson(Map<String, dynamic> j) {
    checkKeys(j, {'id', 'title', 'tips', 'questions'}, 'les');
    return Lesson(
      id: j['id'] as String,
      title: j['title'] as String,
      tips: [for (final t in (j['tips'] as List).cast<Map<String, dynamic>>()) Tip.fromJson(t)],
      questions: [for (final q in (j['questions'] as List).cast<Map<String, dynamic>>()) Question.fromJson(q)],
    );
  }
}

class Unit {
  Unit({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.lessons,
    this.examOnly = const [],
  });
  final String id;
  final String title;
  final String subtitle;
  final List<Lesson> lessons;

  /// Kept out of the lessons, so a mock exam holds questions never seen before.
  final List<Question> examOnly;

  factory Unit.fromJson(Map<String, dynamic> j, {Map<String, dynamic>? exam}) {
    checkKeys(j, {'id', 'title', 'subtitle', 'lessons'}, 'hoofdstuk');
    if (exam != null) checkKeys(exam, {'questions'}, 'examenvragen');
    return Unit(
      id: j['id'] as String,
      title: j['title'] as String,
      subtitle: j['subtitle'] as String,
      lessons: [for (final l in (j['lessons'] as List).cast<Map<String, dynamic>>()) Lesson.fromJson(l)],
      examOnly: [
        if (exam != null)
          for (final q in (exam['questions'] as List).cast<Map<String, dynamic>>()) Question.fromJson(q),
      ],
    );
  }

  /// Lesson questions only.
  Iterable<Question> get questions => lessons.expand((l) => l.questions);
}

/// Course order. Each entry is `assets/content/<id>.json` (lessons) plus
/// `assets/content/examen_<id>.json` (exam-only questions).
const unitIds = [
  'gebruik_van_de_weg',
  'voorrang',
  'verkeerstekens',
  'bijzondere_wegen',
  'veilig_rijden',
  'verantwoord_en_milieu',
  'wetgeving',
  'voertuigkennis',
];
