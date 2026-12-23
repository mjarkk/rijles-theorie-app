import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/content.dart';
import '../models/course.dart';
import '../models/question.dart';
import 'exam_draft.dart';
import 'progress.dart';
import 'session.dart';
import 'streak.dart';

/// What the learner gets to see after finishing a round.
class Reward {
  const Reward({
    required this.km,
    required this.streak,
    required this.firstToday,
    required this.freezeEarned,
    required this.goalReached,
  });
  final int km;
  final int streak;
  final bool firstToday;
  final bool freezeEarned;
  final bool goalReached;
}

class ExamOutcome {
  const ExamOutcome({required this.result, required this.correctById, required this.reward});
  final ExamResult result;
  final Map<String, bool> correctById;

  /// Null when nothing was answered.
  final Reward? reward;
}

enum NextStep { review, lesson, exam }

const kmPerQuestion = 2;
const kmReviewBonus = 1;

/// Above this many due questions, repeating comes before a new lesson.
/// Without it the backlog grows faster than it is worked off.
const reviewFirstFrom = 12;
const reviewRound = 12;

class AppState extends ChangeNotifier {
  AppState({required this.content, required this.prefs, DateTime Function()? now, Random? random})
    : now = now ?? DateTime.now,
      random = random ?? Random() {
    _load();
    refreshDay();
  }

  static const _key = 'progress_v1';
  static const _draftKey = 'exam_draft_v1';

  final Content content;
  final SharedPreferences prefs;
  final DateTime Function() now;
  final Random random;
  Progress progress = Progress();
  late String _shownDay = today;

  /// Days pechhulp has just covered, until the learner has been told.
  int freezesJustUsed = 0;

  String get today => dayKey(now());
  int get streak => streakOn(today, progress.activeDays, progress.frozenDays);
  int get longest => longestStreak(progress.activeDays, progress.frozenDays);
  bool get activeToday => progress.kmByDay.containsKey(today);
  int get kmToday => progress.kmByDay[today] ?? 0;

  void _load() {
    final raw = prefs.getString(_key);
    if (raw == null) return;
    try {
      progress = Progress.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object catch (_) {
      // The next save overwrites the main key, so keep the unreadable copy.
      prefs.setString('${_key}_corrupt', raw);
    }
  }

  void _save() {
    prefs.setString(_key, jsonEncode(progress.toJson()));
    notifyListeners();
  }

  bool _applyFreezes() {
    final days = daysToFreeze(today, progress.activeDays, progress.frozenDays, progress.freezes);
    progress.frozenDays.addAll(days);
    progress.freezes -= days.length;
    freezesJustUsed += days.length;
    return days.isNotEmpty;
  }

  /// Call on start and on resume: the date may have changed in the background.
  void refreshDay() {
    final newDay = _shownDay != today;
    _shownDay = today;
    if (_applyFreezes()) {
      _save();
    } else if (newDay) {
      notifyListeners();
    }
  }

  void acknowledgeFreeze() {
    freezesJustUsed = 0;
    notifyListeners();
  }

  // Route

  bool lessonDone(Lesson l) => progress.lessons.containsKey(l.id);

  /// The first lesson of every unit is open, so prior knowledge can be used.
  bool lessonOpen(Unit u, int index) => index == 0 || lessonDone(u.lessons[index]) || lessonDone(u.lessons[index - 1]);

  Lesson? get nextLesson {
    for (final u in content.units) {
      for (final l in u.lessons) {
        if (!lessonDone(l)) return l;
      }
    }
    return null;
  }

  NextStep get nextStep {
    final due = dueCount;
    if (due >= reviewFirstFrom) return NextStep.review;
    if (nextLesson != null) return NextStep.lesson;
    return due > 0 ? NextStep.review : NextStep.exam;
  }

  /// 0-1: how much of the unit's lesson questions are known, half credit for
  /// those that were right only once.
  double mastery(Unit u) {
    var points = 0.0;
    var total = 0;
    for (final q in u.questions) {
      total++;
      final box = progress.cards[q.id]?.box ?? 0;
      points += box >= knownBox ? 1 : box * 0.5;
    }
    return total == 0 ? 0 : points / total;
  }

  // Rounds

  Session startSession(List<Question> questions) => Session(questions, startedOn: today);

  int get dueCount {
    final day = today;
    return progress.cards.entries.where((e) => e.value.due.compareTo(day) <= 0 && content.contains(e.key)).length;
  }

  List<Question> _resolve(Iterable<String> ids, int max) =>
      ids.map((id) => content.question(id, random)).nonNulls.take(max).toList();

  /// Weakest first, then mixed over the topics: mixing makes rules stick better.
  List<Question> dueQuestions({int max = reviewRound}) => _resolve(progress.dueCards(today), max)..shuffle(random);

  /// Practice for one topic: due and wrong first, then unseen, then the rest.
  List<Question> unitRound(Unit u, {int max = 10}) {
    int rank(Question q) {
      final card = progress.cards[q.id];
      if (card == null) return 1;
      return card.due.compareTo(today) <= 0 ? 0 : 2 + card.box;
    }

    final pool = u.questions.toList()..shuffle(random);
    pool.sort((a, b) => rank(a).compareTo(rank(b)));
    return pool.take(max).toList()..shuffle(random);
  }

  /// Due signs first, then unseen core signs, unseen others, and the rest.
  List<Question> signRound({String? category, int max = 10}) {
    int rank(SignInfo s) {
      final card = progress.cards['${Content.signPrefix}${s.code}'];
      if (card == null) return s.core ? 1 : 2;
      return card.due.compareTo(today) <= 0 ? 0 : 3 + card.box;
    }

    final pool = content.trainerSigns.where((s) => category == null || s.category == category).toList()
      ..shuffle(random);
    pool.sort((a, b) => rank(a).compareTo(rank(b)));
    return [for (final s in pool.take(max)) content.signQuestion(s, random)];
  }

  /// Saves the first answer to a question right away, so quitting loses nothing.
  void answer(Session session, {required bool correct}) {
    final id = session.current.id;
    if (!session.isRetry) {
      if (progress.isDue(id, today)) session.reviewed++;
      progress.review(id, correct: correct, today: today);
    }
    session.submit(correct: correct);
    _save();
  }

  /// [session] must be complete.
  Reward finishSession(Session session, {Lesson? lesson}) {
    if (lesson != null) {
      progress.lessons[lesson.id] = max(session.percent, progress.lessons[lesson.id] ?? 0);
    }
    return _reward(session.total * kmPerQuestion + session.reviewed * kmReviewBonus, session.startedOn);
  }

  Reward _reward(int km, String startedOn) {
    _applyFreezes();
    final day = _creditDay(startedOn);
    final firstToday = !progress.kmByDay.containsKey(day);
    final before = progress.kmByDay[day] ?? 0;
    progress.kmByDay[day] = before + km;
    final freezeEarned = firstToday && streak % freezeEvery == 0 && progress.freezes < maxFreezes;
    if (freezeEarned) progress.freezes++;
    _save();
    return Reward(
      km: km,
      streak: streak,
      firstToday: firstToday,
      freezeEarned: freezeEarned,
      goalReached: before < progress.dailyGoal && before + km >= progress.dailyGoal,
    );
  }

  /// A round started before midnight counts for that day if it was still empty,
  /// giving back the pechhulp that may just have been spent on it.
  String _creditDay(String startedOn) {
    if (startedOn != addDays(today, -1) || progress.kmByDay.containsKey(startedOn)) return today;
    if (progress.frozenDays.remove(startedOn)) {
      progress.freezes++;
      if (freezesJustUsed > 0) freezesJustUsed--;
    }
    return startedOn;
  }

  // Exam

  ExamDraft startExam() {
    final draft = ExamDraft(
      questions: pickExam(
        content.units,
        examQuestions,
        random,
        seen: progress.cards.containsKey,
        recent: progress.recentExamIds.toSet(),
      ),
      deadline: now().add(progress.extraTime ? examDurationExtra : examDuration),
      startedOn: today,
    );
    saveDraft(draft);
    return draft;
  }

  /// Does not notify: called on every answer.
  void saveDraft(ExamDraft draft) => prefs.setString(_draftKey, jsonEncode(draft.toJson()));

  void discardDraft() {
    prefs.remove(_draftKey);
    notifyListeners();
  }

  ExamDraft? get openDraft {
    final raw = prefs.getString(_draftKey);
    if (raw == null) return null;
    try {
      return ExamDraft.fromJson(jsonDecode(raw) as Map<String, dynamic>, content);
    } on Object catch (_) {
      return null;
    }
  }

  /// Unanswered questions count as wrong for the score but say nothing about
  /// what the learner knows, so they leave the repeat schedule alone.
  ExamOutcome finishExam(ExamDraft draft) {
    final correctById = {for (final q in draft.questions) q.id: isCorrect(q, draft.answers[q.id])};
    final fresh = draft.questions.where((q) => !progress.cards.containsKey(q.id)).length;
    final perUnit = <String, (int, int)>{};
    for (final q in draft.questions) {
      final unit = content.unitOf(q.id)?.id;
      if (unit == null) continue;
      final (c, n) = perUnit[unit] ?? (0, 0);
      perUnit[unit] = (c + (correctById[q.id]! ? 1 : 0), n + 1);
      if (draft.answers.containsKey(q.id)) progress.review(q.id, correct: correctById[q.id]!, today: today);
    }
    final result = ExamResult(
      day: today,
      correct: correctById.values.where((ok) => ok).length,
      total: draft.questions.length,
      perUnit: perUnit,
      fresh: fresh,
    );
    prefs.remove(_draftKey);
    Reward? reward;
    if (draft.answers.isNotEmpty) {
      progress.exams.add(result);
      final recent = [...progress.recentExamIds, for (final q in draft.questions) q.id];
      progress.recentExamIds = recent.sublist(max(0, recent.length - 3 * examQuestions));
      reward = _reward(draft.answers.length * kmPerQuestion, draft.startedOn);
    } else {
      notifyListeners();
    }
    return ExamOutcome(result: result, correctById: correctById, reward: reward);
  }

  // Settings

  void updateSettings(void Function(Progress p) change) {
    change(progress);
    _save();
  }

  String exportProgress() => jsonEncode(progress.toJson());

  /// Throws a [FormatException] and changes nothing when [text] is not an export.
  void importProgress(String text) {
    final Object? json;
    try {
      json = jsonDecode(text.trim());
    } on FormatException {
      throw const FormatException('Dit is geen voortgang van Rijles.');
    }
    if (json is! Map<String, dynamic>) throw const FormatException('Dit is geen voortgang van Rijles.');
    progress = Progress.fromJson(json);
    _applyFreezes();
    _save();
  }

  void reset() {
    progress = Progress()
      ..dailyGoal = progress.dailyGoal
      ..themeMode = progress.themeMode
      ..extraTime = progress.extraTime
      ..reminderMinutes = progress.reminderMinutes
      ..introSeen = true;
    prefs.remove(_draftKey);
    _save();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Does not subscribe; for use in callbacks and initState.
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
