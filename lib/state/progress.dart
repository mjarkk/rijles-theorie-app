import 'streak.dart';

class Card {
  const Card(this.box, this.due);
  final int box;
  final String due;
}

class ExamResult {
  const ExamResult({
    required this.day,
    required this.correct,
    required this.total,
    this.perUnit = const {},
    this.fresh = 0,
  });
  final String day;
  final int correct;
  final int total;

  /// Unit id -> (correct, asked). Empty for exams saved by the first version.
  final Map<String, (int, int)> perUnit;

  /// Questions the learner had never seen before this exam.
  final int fresh;

  bool get passed => correct >= examPassMark;
}

const examQuestions = 50;
const examPassMark = 44;
const examDuration = Duration(minutes: 30);

/// CBR "theorie-examen met extra tijd".
const examDurationExtra = Duration(minutes: 45);

/// Days until the next repeat, indexed by Leitner box.
const reviewIntervals = [0, 1, 3, 7, 14, 30];

/// From this box on, an answer was right at least twice on different days.
const knownBox = 2;

class Progress {
  Progress();

  /// Practice points ("km") per day; a day with an entry counts for the streak.
  Map<String, int> kmByDay = {};
  Set<String> frozenDays = {};
  int freezes = 1;

  /// Best first-try score (0-100) per finished lesson.
  Map<String, int> lessons = {};
  Map<String, Card> cards = {};
  List<ExamResult> exams = [];

  /// Question ids of the latest exams, newest last, to avoid repeats.
  List<String> recentExamIds = [];
  int dailyGoal = 40;
  String themeMode = 'system';
  bool extraTime = false;

  /// Day key of the planned CBR exam.
  String? examDate;

  /// Minutes after midnight; null means no reminder.
  int? reminderMinutes;
  bool introSeen = false;

  Set<String> get activeDays => kmByDay.keys.toSet();
  int get totalKm => kmByDay.values.fold(0, (a, b) => a + b);

  bool isDue(String questionId, String today) => (cards[questionId]?.due.compareTo(today) ?? 1) <= 0;

  void review(String questionId, {required bool correct, required String today}) {
    final old = cards[questionId];
    // Extra practice before the due date proves short-term memory only.
    if (correct && old != null && old.due.compareTo(today) > 0) return;
    final box = correct ? ((old?.box ?? 0) + 1).clamp(1, reviewIntervals.length - 1) : 0;
    cards[questionId] = Card(box, addDays(today, reviewIntervals[box]));
  }

  /// Due cards, weakest first.
  List<String> dueCards(String today) {
    final due = cards.entries.where((e) => e.value.due.compareTo(today) <= 0).toList()
      ..sort((a, b) {
        final byBox = a.value.box.compareTo(b.value.box);
        return byBox != 0 ? byBox : a.value.due.compareTo(b.value.due);
      });
    return [for (final e in due) e.key];
  }

  Map<String, dynamic> toJson() => {
    'kmByDay': kmByDay,
    'frozenDays': frozenDays.toList(),
    'freezes': freezes,
    'lessons': lessons,
    'cards': {
      for (final e in cards.entries) e.key: [e.value.box, e.value.due],
    },
    'exams': [
      for (final e in exams)
        [
          e.day,
          e.correct,
          e.total,
          {
            for (final u in e.perUnit.entries) u.key: [u.value.$1, u.value.$2],
          },
          e.fresh,
        ],
    ],
    'recentExamIds': recentExamIds,
    'dailyGoal': dailyGoal,
    'themeMode': themeMode,
    'extraTime': extraTime,
    'examDate': examDate,
    'reminderMinutes': reminderMinutes,
    'introSeen': introSeen,
  };

  /// Reads every field on its own: a missing or damaged one falls back to its
  /// default, so a save from an older or newer version never costs the streak.
  /// Throws only when [j] holds none of the known data.
  factory Progress.fromJson(Map<String, dynamic> j) {
    if (!j.containsKey('kmByDay')) throw const FormatException('geen voortgang');
    final p = Progress();
    void read(String key, void Function(dynamic v) apply) {
      if (j[key] == null) return;
      try {
        apply(j[key]);
      } on Object catch (_) {}
    }

    read('kmByDay', (v) => p.kmByDay = Map<String, int>.from(v as Map));
    read('frozenDays', (v) => p.frozenDays = Set<String>.from(v as List));
    read('freezes', (v) => p.freezes = (v as int).clamp(0, maxFreezes));
    read('lessons', (v) => p.lessons = Map<String, int>.from(v as Map));
    read('cards', (v) {
      for (final e in (v as Map).entries) {
        if (e.value case [final int box, final String due]) {
          p.cards[e.key as String] = Card(box.clamp(0, reviewIntervals.length - 1), due);
        }
      }
    });
    read('exams', (v) {
      for (final e in v as List) {
        if (e case [final String day, final int correct, final int total, ...final rest]) {
          p.exams.add(
            ExamResult(
              day: day,
              correct: correct,
              total: total,
              perUnit: {
                if (rest.isNotEmpty)
                  for (final u in (rest[0] as Map).entries)
                    u.key as String: ((u.value as List)[0] as int, (u.value as List)[1] as int),
              },
              fresh: rest.length > 1 ? rest[1] as int : 0,
            ),
          );
        }
      }
    });
    read('recentExamIds', (v) => p.recentExamIds = List<String>.from(v as List));
    read('dailyGoal', (v) => p.dailyGoal = (v as int).clamp(1, 1000));
    read('themeMode', (v) => p.themeMode = const {'system', 'light', 'dark'}.contains(v) ? v as String : 'system');
    read('extraTime', (v) => p.extraTime = v as bool);
    read('examDate', (v) => p.examDate = dayKey(DateTime.parse(v as String)));
    read('reminderMinutes', (v) => p.reminderMinutes = (v as int).clamp(0, 24 * 60 - 1));
    read('introSeen', (v) => p.introSeen = v as bool);
    return p;
  }
}
