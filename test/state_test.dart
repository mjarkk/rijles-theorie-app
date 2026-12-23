import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rijles_app/data/content.dart';
import 'package:rijles_app/models/course.dart';
import 'package:rijles_app/models/question.dart';
import 'package:rijles_app/state/app_state.dart';
import 'package:rijles_app/state/progress.dart';
import 'package:rijles_app/state/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

Question yesNo(String id) =>
    Question.fromJson({'id': id, 'type': 'janee', 'prompt': 'p', 'explanation': 'e', 'answer': true});

Content makeContent() => Content(
  signs: const {},
  units: [
    for (final u in ['a', 'b'])
      Unit(
        id: u,
        title: u,
        subtitle: u,
        lessons: [
          for (var l = 1; l <= 2; l++)
            Lesson(
              id: '$u-$l',
              title: '$l',
              tips: const [],
              questions: [for (var q = 1; q <= 40; q++) yesNo('$u-$l-$q')],
            ),
        ],
      ),
  ],
);

void main() {
  late DateTime now;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    now = DateTime(2026, 12, 1, 20);
  });

  AppState app() => AppState(content: makeContent(), prefs: prefs, now: () => now, random: Random(1));

  Session finished(AppState a, List<Question> questions, {Set<String> wrong = const {}}) {
    final s = a.startSession(questions);
    while (!s.done) {
      a.answer(s, correct: s.isRetry || !wrong.contains(s.current.id));
    }
    return s;
  }

  test('foute vraag komt terug en telt niet als in één keer goed', () {
    final s = Session([yesNo('1'), yesNo('2')]);
    s.submit(correct: false);
    expect(s.current.id, '2');
    s.submit(correct: true);
    expect(s.isRetry, isTrue);
    s.submit(correct: true);
    expect(s.done, isTrue);
    expect(s.firstTryCorrect, 1);
    expect(s.percent, 50);
  });

  test('voortgang en streak overleven een herstart', () {
    final a = app();
    a.finishSession(finished(a, [yesNo('a-1-1')]), lesson: a.content.units.first.lessons.first);
    now = now.add(const Duration(days: 1));
    final b = app();
    expect(b.streak, 1);
    expect(b.activeToday, isFalse);
    expect(b.lessonOpen(b.content.units.first, 1), isTrue);
    expect(b.lessonOpen(b.content.units.last, 1), isFalse);
  });

  test('pechhulp vangt één gemiste dag op bij het openen', () {
    final a = app();
    a.finishSession(finished(a, [yesNo('a-1-1')]));
    expect(a.progress.freezes, 1);
    now = now.add(const Duration(days: 2));
    final b = app();
    expect(b.streak, 1);
    expect(b.progress.freezes, 0);
    now = now.add(const Duration(days: 2));
    expect(app().streak, 0);
  });

  test('zevende dag op rij levert pechhulp op, tot het maximum', () {
    final a = app();
    for (var day = 1; day <= 21; day++) {
      final reward = a.finishSession(finished(a, [yesNo('a-1-1')]));
      expect(reward.streak, day);
      expect(reward.freezeEarned, day == 7);
      now = now.add(const Duration(days: 1));
    }
    expect(a.progress.freezes, 2);
  });

  test('herhaling: fout is direct aan de beurt, goed steeds later', () {
    final a = app();
    a.finishSession(finished(a, [yesNo('a-1-1'), yesNo('a-1-2')], wrong: {'a-1-2'}));
    expect(a.dueQuestions().map((q) => q.id), ['a-1-2']);
    a.finishSession(finished(a, a.dueQuestions()));
    expect(a.dueCount, 0);
    now = now.add(const Duration(days: 1));
    expect(a.dueCount, 2);
    a.finishSession(finished(a, a.dueQuestions()));
    now = now.add(const Duration(days: 2));
    expect(a.dueCount, 0);
    now = now.add(const Duration(days: 1));
    expect(a.dueCount, 2);
  });

  test('extra oefenen op dezelfde dag schuift niets vooruit', () {
    final p = Progress();
    for (var i = 0; i < 4; i++) {
      p.review('x', correct: true, today: '2026-12-01');
    }
    expect(p.cards['x']!.box, 1);
  });

  test('verdwenen vragen worden overgeslagen', () {
    final a = app()..progress.review('weg-1-1', correct: false, today: '2026-12-01');
    expect(a.dueCount, 0);
  });

  test('onleesbare opslag wordt bewaard en breekt het opstarten niet', () async {
    await prefs.setString('progress_v1', '{kapot');
    expect(app().streak, 0);
    expect(prefs.getString('progress_v1_corrupt'), '{kapot');
  });

  test('examen verdeelt over hoofdstukken, zonder dubbele', () {
    final picked = pickExam(makeContent().units, examQuestions, Random(3));
    expect(picked, hasLength(50));
    expect(picked.map((q) => q.id).toSet(), hasLength(50));
    expect(picked.where((q) => q.id.startsWith('a-')), hasLength(25));
  });

  test('slaaggrens ligt op 44', () {
    expect(const ExamResult(day: '', correct: 43, total: 50).passed, isFalse);
    expect(const ExamResult(day: '', correct: 44, total: 50).passed, isTrue);
  });

  test('komma en punt zijn allebei goed bij getallen', () {
    final q = Question.fromJson({
      'id': '1',
      'type': 'getal',
      'prompt': 'p',
      'explanation': 'e',
      'answer': 1.6,
      'unit': 'mm',
    });
    expect(isCorrect(q, parseNumber('1,6')), isTrue);
    expect(isCorrect(q, parseNumber('1.6')), isTrue);
    expect(correctAnswerText(q), '1,6 mm');
  });

  test('les over middernacht telt voor de dag waarop hij begon', () {
    final a = app();
    for (var day = 0; day < 6; day++) {
      a.finishSession(finished(a, [yesNo('a-1-1')]));
      now = now.add(const Duration(days: 1));
    }
    now = DateTime(2026, 12, 7, 23, 50);
    final session = a.startSession([yesNo('a-1-1')]);
    now = DateTime(2026, 12, 8, 0, 5);
    a.answer(session, correct: true);
    final reward = a.finishSession(session);
    expect(reward.streak, 7);
    expect(reward.freezeEarned, isTrue);
    expect(a.activeToday, isFalse);
  });

  test('pechhulp die tijdens de les over middernacht werd ingezet komt terug', () {
    final a = app();
    a.finishSession(finished(a, [yesNo('a-1-1')]));
    now = DateTime(2026, 12, 2, 23, 50);
    final session = a.startSession([yesNo('a-1-1')]);
    now = DateTime(2026, 12, 3, 0, 5);
    a.refreshDay();
    expect(a.progress.freezes, 0);
    a.answer(session, correct: true);
    expect(a.finishSession(session).streak, 2);
    expect(a.progress.freezes, 1);
    expect(a.progress.frozenDays, isEmpty);
  });

  test('gemiste dag wordt ook zonder herstart gedekt als de ronde klaar is', () {
    final a = app();
    a.finishSession(finished(a, [yesNo('a-1-1')]));
    now = now.add(const Duration(days: 2));
    expect(a.finishSession(finished(a, [yesNo('a-1-1')])).streak, 2);
    expect(a.progress.freezes, 0);
  });

  test('stoppen halverwege bewaart de antwoorden, zonder streak', () {
    final a = app();
    a.answer(a.startSession([yesNo('a-1-1'), yesNo('a-1-2')]), correct: false);
    final b = app();
    expect(b.dueQuestions().map((q) => q.id), ['a-1-1']);
    expect(b.streak, 0);
  });

  test('km groeit mee met het aantal vragen, herhalen levert meer op', () {
    final a = app();
    expect(a.finishSession(finished(a, [yesNo('a-1-1'), yesNo('a-1-2')])).km, 4);
    now = now.add(const Duration(days: 1));
    expect(a.finishSession(finished(a, a.dueQuestions())).km, 6);
  });

  test('voortgang van de eerste versie blijft leesbaar, ook met een kapot veld', () async {
    const v1 =
        '{"kmByDay":{"2026-11-30":25,"2026-12-01":40},"frozenDays":["2026-11-29"],"freezes":2,'
        '"lessons":{"a-1":90},"cards":{"a-1-1":[3,"2026-12-08"]},"exams":[["2026-12-01",45,50]],'
        '"dailyGoal":60,"themeMode":"dark"}';
    await prefs.setString('progress_v1', v1);
    final a = app();
    expect(a.streak, 2);
    expect(a.progress.freezes, 2);
    expect(a.progress.lessons, {'a-1': 90});
    expect(a.progress.cards['a-1-1']!.box, 3);
    expect(a.progress.exams.single.correct, 45);
    expect(a.progress.dailyGoal, 60);
    expect(a.progress.themeMode, 'dark');

    await prefs.setString(
      'progress_v1',
      v1.replaceFirst('"dailyGoal":60', '"dailyGoal":"veel"').replaceFirst('dark', 'paars'),
    );
    final b = app();
    expect(b.streak, 2);
    expect(b.progress.dailyGoal, 40);
    expect(b.progress.themeMode, 'system');
  });

  test('exporteren en importeren geeft dezelfde voortgang', () {
    final a = app();
    a.finishExam(a.startExam()..answers['a-1-1'] = true);
    a.updateSettings(
      (p) => p
        ..examDate = '2027-01-15'
        ..reminderMinutes = 1200,
    );
    final text = a.exportProgress();
    a.reset();
    expect(a.streak, 0);
    a.importProgress(text);
    expect(a.exportProgress(), text);
    expect(() => a.importProgress('hallo'), throwsFormatException);
    expect(() => a.importProgress('{"x":1}'), throwsFormatException);
    expect(a.exportProgress(), text);
  });

  test('leeg examen levert niets op en laat de herhaling met rust', () {
    final a = app();
    final outcome = a.finishExam(a.startExam());
    expect(outcome.reward, isNull);
    expect(outcome.result.correct, 0);
    expect(a.progress.cards, isEmpty);
    expect(a.progress.exams, isEmpty);
    expect(a.streak, 0);
  });

  test('open vragen tellen als fout maar niet als geoefend', () {
    final a = app();
    final draft = a.startExam();
    draft.answers[draft.questions.first.id] = true;
    final outcome = a.finishExam(draft);
    expect(outcome.result.correct, 1);
    expect(outcome.result.perUnit.values.fold(0, (n, u) => n + u.$2), 50);
    expect(a.progress.cards.keys, [draft.questions.first.id]);
    expect(outcome.reward!.km, 2);
  });

  test('lopend examen overleeft een herstart', () {
    final a = app();
    final draft = a.startExam();
    final id = draft.questions[3].id;
    draft
      ..answers[id] = false
      ..flagged.add(id)
      ..index = 3;
    a.saveDraft(draft);
    final back = app().openDraft!;
    expect(back.questions.map((q) => q.id), draft.questions.map((q) => q.id));
    expect(back.answers, {id: false});
    expect(back.flagged, {id});
    expect(back.index, 3);
    expect(back.deadline, draft.deadline);
  });

  test('tweede examen vermijdt vragen uit het eerste', () {
    final a = app();
    final first = a.startExam()..answers['x'] = true;
    a.finishExam(first);
    final second = a.startExam();
    final ids = first.questions.map((q) => q.id).toSet();
    expect(second.questions.where((q) => ids.contains(q.id)), isEmpty);
  });

  test('antwoorden van elk type gaan heel door de opslag', () {
    Question q(String type, Map<String, dynamic> extra) =>
        Question.fromJson({'id': '1', 'type': type, 'prompt': 'p', 'explanation': 'e', ...extra});
    final multi = q('meerdere', {
      'options': ['a', 'b', 'c'],
      'answers': [0, 2],
    });
    final order = q('volgorde', {
      'items': ['a', 'b', 'c'],
    });
    expect(isCorrect(multi, decodeAnswer(multi, encodeAnswer({2, 0}))), isTrue);
    expect(isCorrect(multi, {0, 1, 2}), isFalse);
    expect(isCorrect(order, decodeAnswer(order, encodeAnswer(['a', 'b', 'c']))), isTrue);
    expect(isCorrect(order, ['b', 'a', 'c']), isFalse);
  });

  test('veel te herhalen gaat voor een nieuwe les', () {
    final a = app();
    expect(a.nextStep, NextStep.lesson);
    for (var i = 1; i <= reviewFirstFrom; i++) {
      a.progress.review('a-1-$i', correct: false, today: a.today);
    }
    expect(a.nextStep, NextStep.review);
  });
}
