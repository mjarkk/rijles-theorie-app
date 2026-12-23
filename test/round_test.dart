import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rijles_app/data/content.dart';
import 'package:rijles_app/models/question.dart';
import 'package:rijles_app/screens/exam.dart';
import 'package:rijles_app/screens/exam_result.dart';
import 'package:rijles_app/screens/finish.dart';
import 'package:rijles_app/screens/lesson.dart';
import 'package:rijles_app/state/app_state.dart';
import 'package:rijles_app/state/progress.dart';
import 'package:rijles_app/theme.dart';
import 'package:rijles_app/widgets/common.dart';
import 'package:rijles_app/widgets/feedback.dart';
import 'package:rijles_app/widgets/option_tile.dart';
import 'package:rijles_app/widgets/question_view.dart';
import 'package:rijles_app/widgets/tips.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_test.dart' show rightAnswer;

class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());

  @override
  Future<String> loadString(String key, {bool cache = true}) async => utf8.decode(File(key).readAsBytesSync());
}

Object wrongAnswer(Question q) => switch (q) {
  ChoiceQuestion() => (q.answer + 1) % q.options.length,
  YesNoQuestion() => !q.answer,
  MultiQuestion() => {
    for (var i = 0; i < q.options.length; i++)
      if (!q.answers.contains(i)) i,
  },
  NumberQuestion() => q.answer + 1,
  OrderQuestion() => q.items.reversed.toList(),
  HotspotQuestion() => q.scene!.actors.firstWhere((a) => a.id != q.answer).id,
  MatchQuestion() => false,
};

void main() {
  late Content content;
  late AppState state;
  late List<Question> all;

  setUpAll(() async {
    content = await Content.load(_DiskBundle());
    all = [for (final u in content.units) ...u.questions];
    // Layout is only true to life with the app's own, narrower font.
    final font = FontLoader('Overpass');
    for (final weight in ['400', '600', '800']) {
      font.addFont(_DiskBundle().load('assets/fonts/Overpass-$weight.ttf'));
    }
    await font.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    state = AppState(content: content, prefs: await SharedPreferences.getInstance(), random: Random(5));
  });

  void screen(WidgetTester tester, Size size, {double textScale = 1}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Future<void> show(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(key: UniqueKey(), theme: buildTheme(Brightness.light), home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> round(WidgetTester tester, List<Question> questions) =>
      show(tester, LessonScreen(title: 'Ronde', questions: questions));

  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder tile(String text) => find.widgetWithText(OptionTile, text);
  OptionState stateOf(WidgetTester tester, String text) => tester.widget<OptionTile>(tile(text)).state;

  testWidgets('na controleren staan gekozen en goede antwoord boven de uitleg', (tester) async {
    screen(tester, const Size(360, 740));
    for (final q in all.whereType<ChoiceQuestion>().where((q) => !q.optionSigns)) {
      await round(tester, [q]);
      final wrong = wrongAnswer(q) as int;
      await tapOn(tester, tile(q.options[wrong]));
      await tester.tap(find.text('Controleer'));
      await tester.pumpAndSettle();
      final top = tester.getRect(find.byType(SingleChildScrollView).first).top;
      final panel = tester.getRect(find.byType(BottomBar)).top;
      for (final i in [q.answer, wrong]) {
        final box = tester.getRect(tile(q.options[i]));
        expect(box.top >= top - 1 && box.bottom <= panel + 1, isTrue, reason: '${q.id}: ${q.options[i]} $box $panel');
      }
    }
  });

  testWidgets('naast een tekening zijn minstens twee antwoorden in beeld', (tester) async {
    screen(tester, const Size(360, 740));
    for (final q in all.where((q) => q.scene != null)) {
      await round(tester, [q]);
      final bar = tester.getRect(find.byType(BottomBar)).top;
      final visible = tester
          .widgetList(find.byType(OptionTile))
          .where((w) => tester.getRect(find.byWidget(w)).bottom <= bar)
          .length;
      expect(visible, greaterThanOrEqualTo(2), reason: q.id);
    }
  });

  testWidgets('volgorde toont na controleren de juiste plaats en die van jou', (tester) async {
    screen(tester, const Size(360, 740));
    final q = all.whereType<OrderQuestion>().firstWhere((q) => q.scene == null && q.items.length == 4);
    await round(tester, [q]);
    for (final item in [q.items[1], q.items[0], q.items[2], q.items[3]]) {
      await tapOn(tester, tile(item));
    }
    await tester.tap(find.text('Controleer'));
    await tester.pumpAndSettle();
    final shown = tester.widgetList<OptionTile>(find.byType(OptionTile)).toList();
    expect([for (final t in shown) t.text], q.items);
    expect([for (final t in shown) t.badge], ['1', '2', '3', '4']);
    expect([for (final t in shown) t.tag], ['jij: 2', 'jij: 1', null, null]);
    expect([for (final t in shown) t.state.name], ['wrong', 'wrong', 'right', 'right']);
  });

  testWidgets('meerdere antwoorden: gemist is iets anders dan fout', (tester) async {
    screen(tester, const Size(360, 740));
    final q = all.whereType<MultiQuestion>().firstWhere((q) => q.answers.length > 1);
    final right = q.answers.toList();
    final wrong = [for (var i = 0; i < q.options.length; i++) i].firstWhere((i) => !q.answers.contains(i));
    await round(tester, [q]);
    await tapOn(tester, tile(q.options[right[0]]));
    await tapOn(tester, tile(q.options[wrong]));
    await tester.tap(find.text('Controleer'));
    await tester.pumpAndSettle();
    expect(stateOf(tester, q.options[right[0]]), OptionState.right);
    expect(stateOf(tester, q.options[right[1]]), OptionState.missed);
    expect(stateOf(tester, q.options[wrong]), OptionState.wrong);
    expect(find.text('Gemist'), findsNWidgets(right.length - 1));
  });

  testWidgets('koppelen gaat na het laatste paar vanzelf naar de uitleg', (tester) async {
    screen(tester, const Size(360, 740));
    final q = all.whereType<MatchQuestion>().firstWhere((q) => q.pairs.every((p) => p.left != null));
    await round(tester, [q]);
    await tapOn(tester, tile(q.pairs[0].left!));
    await tapOn(tester, tile(q.pairs[1].right));
    expect(find.text('Die horen niet bij elkaar'), findsOneWidget);
    for (final p in q.pairs) {
      expect(find.byType(AnswerFeedback), findsNothing);
      await tapOn(tester, tile(p.left!));
      await tapOn(tester, tile(p.right));
      expect(tester.getRect(tile(p.left!)).center.dy, closeTo(tester.getRect(tile(p.right)).center.dy, 1));
    }
    expect(find.text('Niet in één keer goed'), findsOneWidget);
    expect(find.text('Niet goed'), findsNothing);
    expect(stateOf(tester, q.pairs[0].left!), OptionState.missed);
    expect(stateOf(tester, q.pairs[1].left!), OptionState.right);
    expect(find.text('Eerst fout'), findsOneWidget);
  });

  testWidgets('met het toetsenbord loopt de focus mee naar Verder en de volgende vraag', (tester) async {
    screen(tester, const Size(1000, 900));
    final [q, next, ...] = all.whereType<YesNoQuestion>().toList();
    await round(tester, [q, next]);
    String? focused() => primaryFocus?.context?.findAncestorWidgetOfExactType<RoadButton>()?.label;
    tester.widget<QuestionView>(find.byType(QuestionView)).onAnswer(q.answer);
    await tester.pumpAndSettle();
    while (focused() != 'Controleer') {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(focused(), 'Verder');
    await tester.pump(const Duration(seconds: 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(tester.widget<QuestionView>(find.byType(QuestionView)).question.id, next.id);
    expect(
      find.descendant(of: find.byWidget(primaryFocus!.context!.widget), matching: find.text(next.prompt)),
      findsOne,
    );
  });

  testWidgets('de uitleg noemt voor schermlezers het juiste antwoord', (tester) async {
    final handle = tester.ensureSemantics();
    screen(tester, const Size(360, 740));
    final q = all.whereType<ChoiceQuestion>().firstWhere((q) => !q.optionSigns);
    await round(tester, [q]);
    await tapOn(tester, tile(q.options[wrongAnswer(q) as int]));
    await tester.tap(find.text('Controleer'));
    await tester.pumpAndSettle();
    final live = find.semantics.byPredicate(
      (node) => node.getSemanticsData().flagsCollection.isLiveRegion && node.label.contains('Niet goed'),
    );
    expect(live.evaluate().single.label, contains(q.options[q.answer]));
    // The green tile already shows it to who can see.
    expect(find.textContaining('Juiste antwoord'), findsNothing);
    handle.dispose();
  });

  testWidgets('uitleg: terugbladeren, en opnieuw te openen vanaf een antwoord', (tester) async {
    screen(tester, const Size(360, 740));
    final lesson = content.units.expand((u) => u.lessons).firstWhere((l) => l.tips.length > 1);
    await show(
      tester,
      LessonScreen(title: lesson.title, tips: lesson.tips, questions: lesson.questions, lesson: lesson),
    );
    expect(find.text(lesson.tips[0].title), findsOneWidget);
    expect(find.text('Vorige'), findsNothing);
    await tester.tap(find.text('Verder'));
    await tester.pumpAndSettle();
    expect(find.text(lesson.tips[1].title), findsOneWidget);
    await tester.tap(find.text('Vorige'));
    await tester.pumpAndSettle();
    expect(find.text(lesson.tips[0].title), findsOneWidget);

    // From a practice round, which has no tips of its own.
    final q = lesson.questions.firstWhere((q) => q is! MatchQuestion);
    await round(tester, [q]);
    tester.widget<QuestionView>(find.byType(QuestionView)).onAnswer(rightAnswer(q));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Controleer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uitleg bekijken'));
    await tester.pumpAndSettle();
    expect(find.byType(TipCard), findsNWidgets(lesson.tips.length));
    await tester.tap(find.text('Terug naar de vraag'));
    await tester.pumpAndSettle();
    expect(find.byType(TipCard), findsNothing);
    expect(find.text('Goed!'), findsOneWidget);
  });

  testWidgets('liggend blijven vraag, antwoorden en uitleg samen in beeld', (tester) async {
    screen(tester, const Size(740, 360));
    final q = all.whereType<YesNoQuestion>().firstWhere((q) => q.scene == null && q.signs.isEmpty);
    await round(tester, [q]);
    await tapOn(tester, tile(q.answer ? 'Nee' : 'Ja'));
    await tester.tap(find.text('Controleer'));
    await tester.pumpAndSettle();
    for (final finder in [find.text(q.prompt), tile('Ja'), tile('Nee'), find.text('Niet goed'), find.text('Verder')]) {
      expect(finder.hitTestable(), findsOneWidget);
    }
  });

  Reward reward({bool extras = false}) =>
      Reward(km: 20, streak: 7, firstToday: true, freezeEarned: extras, goalReached: extras);

  testWidgets('na een les zonder achterstand is er alleen Verder', (tester) async {
    screen(tester, const Size(320, 568));
    await show(
      tester,
      FinishScreen(title: 'Rechts gaat voor', isLesson: true, reward: reward(), correct: 8, total: 10),
    );
    expect(find.text('Les gehaald'), findsOneWidget);
    expect(find.text('+20 km'), findsOneWidget);
    expect(find.text('Nog een ronde'), findsNothing);
  });

  testWidgets('na een oefenronde start Nog een ronde de vragen die klaarstaan', (tester) async {
    screen(tester, const Size(360, 740));
    for (final q in all.take(30)) {
      state.progress.review(q.id, correct: false, today: state.today);
    }
    expect(state.dueCount, greaterThan(0));
    await show(tester, FinishScreen(title: 'Borden', isLesson: false, reward: reward(), correct: 8, total: 10));
    expect(find.text('Ronde klaar'), findsOneWidget);
    await tester.tap(find.text('Nog een ronde'));
    await tester.pumpAndSettle();
    expect(find.byType(FinishScreen), findsNothing);
    expect(tester.widget<LessonScreen>(find.byType(LessonScreen)).title, 'Slim herhalen');
  });

  testWidgets('eindscherm staat stil als animaties uit staan', (tester) async {
    screen(tester, const Size(360, 740));
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: FinishScreen(title: 't', isLesson: true, reward: reward(extras: true), correct: 5, total: 5),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('+20 km'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('examenuitslag telt per onderwerp alle vragen en laat het zwakste oefenen', (tester) async {
    screen(tester, const Size(360, 740));
    final draft = state.startExam();
    final weak = content.unitOf(draft.questions.first.id)!;
    for (final q in draft.questions) {
      draft.answers[q.id] = content.unitOf(q.id) == weak ? wrongAnswer(q) : rightAnswer(q);
    }
    final outcome = state.finishExam(draft);
    expect(outcome.result.perUnit.values.fold(0, (sum, score) => sum + score.$2), 50);
    await show(tester, ExamResultScreen(draft: draft, outcome: outcome));
    final asked = outcome.result.perUnit[weak.id]!.$2;
    await tester.scrollUntilVisible(find.text('0/$asked'), 200, scrollable: find.byType(Scrollable).first);
    await tapOn(tester, find.text('Oefen ${weak.title}'));
    expect(tester.widget<LessonScreen>(find.byType(LessonScreen)).title, weak.title);
  });

  test('examenadvies: pas plannen na drie keer 47 of meer', () {
    ExamResult result(int correct) =>
        ExamResult(day: '2026-12-23', correct: correct, total: 50, perUnit: const {}, fresh: 0);
    String advice(List<int> scores) => examAdvice([for (final s in scores) result(s)]);
    expect(advice([48, 47, 49]), contains('goed moment'));
    expect(advice([48, 45, 49]), contains('Nog 2 keer'));
    expect(advice([48, 48, 46]), contains('kop of munt'));
    expect(advice([48, 43]), contains('zwakste onderwerp'));
  });

  for (final (size, scale) in [(const Size(320, 568), 1.5), (const Size(360, 740), 2.0), (const Size(740, 360), 1.3)]) {
    testWidgets('niets loopt buiten beeld op $size, tekst x$scale', (tester) async {
      screen(tester, size, textScale: scale);
      void fits(Object what) => expect(tester.takeException(), isNull, reason: '$what');
      final kinds = <Type, Question>{};
      for (final q in all) {
        kinds.putIfAbsent(q.runtimeType, () => q);
      }
      for (final q in [...kinds.values, all.firstWhere((q) => q is OrderQuestion && q.scene != null)]) {
        await round(tester, [q]);
        fits(q.id);
        tester.widget<QuestionView>(find.byType(QuestionView)).onAnswer(wrongAnswer(q));
        await tester.pumpAndSettle();
        if (q is! MatchQuestion) await tester.tap(find.text('Controleer'));
        await tester.pumpAndSettle();
        fits('${q.id} nagekeken');
      }
      final lesson = content.units.expand((u) => u.lessons).firstWhere((l) => l.tips.any((t) => t.signs.length > 2));
      await show(tester, LessonScreen(title: lesson.title, tips: lesson.tips, questions: lesson.questions));
      for (var i = 0; i < lesson.tips.length; i++) {
        fits('uitleg $i');
        await tester.tap(find.text(i == lesson.tips.length - 1 ? 'Start de vragen' : 'Verder'));
        await tester.pumpAndSettle();
      }
      await show(
        tester,
        FinishScreen(title: 'Ronde', isLesson: false, reward: reward(extras: true), correct: 5, total: 5),
      );
      fits('eindscherm');
      final draft = state.startExam();
      await show(tester, ExamScreen(draft: draft));
      fits('examen');
      await tester.tap(find.byIcon(Icons.grid_view_rounded));
      await tester.pumpAndSettle();
      fits('overzicht');
      await tester.pumpWidget(const SizedBox());
      draft.answers[draft.questions.first.id] = rightAnswer(draft.questions.first);
      final outcome = state.finishExam(draft);
      await show(tester, ExamResultScreen(draft: draft, outcome: outcome));
      fits('uitslag');
      await show(tester, const Scaffold(body: ExamIntroScreen()));
      fits('examens');
    });
  }
}
