import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rijles_app/data/content.dart';
import 'package:rijles_app/main.dart';
import 'package:rijles_app/models/question.dart';
import 'package:rijles_app/screens/lesson.dart';
import 'package:rijles_app/state/app_state.dart';
import 'package:rijles_app/state/session.dart';
import 'package:rijles_app/theme.dart';
import 'package:rijles_app/widgets/question_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());

  @override
  Future<String> loadString(String key, {bool cache = true}) async => utf8.decode(File(key).readAsBytesSync());
}

Object rightAnswer(Question q) => switch (q) {
  ChoiceQuestion() => q.answer,
  YesNoQuestion() => q.answer,
  MultiQuestion() => q.answers,
  NumberQuestion() => q.answer,
  OrderQuestion() => q.items,
  HotspotQuestion() => q.answer,
  MatchQuestion() => true,
};

void main() {
  late Content content;
  late AppState state;

  setUpAll(() async => content = await Content.load(_DiskBundle()));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    state = AppState(content: content, prefs: await SharedPreferences.getInstance(), random: Random(5));
    state.updateSettings((p) => p.introSeen = true);
  });

  void phone(WidgetTester tester, {double textScale = 1}) {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  testWidgets('hele les doorlopen geeft streak, km en opent de volgende les', (tester) async {
    phone(tester);
    await tester.pumpWidget(RijlesApp(state: state));
    await tester.pumpAndSettle();
    final unit = content.units.first;
    await tester.tap(find.text(unit.lessons.first.title));
    await tester.pumpAndSettle();
    while (find.text('Start de vragen').evaluate().isEmpty) {
      await tester.tap(find.text('Verder'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Start de vragen'));
    await tester.pumpAndSettle();

    while (find.byType(QuestionView).evaluate().isNotEmpty) {
      final view = tester.widget<QuestionView>(find.byType(QuestionView));
      view.onAnswer(rightAnswer(view.question));
      await tester.pumpAndSettle();
      // A matching question checks itself after the last pair.
      if (view.question is! MatchQuestion) await tester.tap(find.text('Controleer'));
      await tester.pumpAndSettle();
      expect(find.text('Goed!'), findsOneWidget, reason: view.question.id);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Verder'));
      await tester.pumpAndSettle();
    }

    expect(find.text('Foutloos gereden!'), findsOneWidget);
    expect(state.streak, 1);
    expect(state.kmToday, 20);
    expect(state.lessonOpen(unit, 1), isTrue);
  });

  for (final scale in [1.0, 1.5]) {
    testWidgets('elke vraag past op een smal scherm, tekst x$scale', (tester) async {
      phone(tester, textScale: scale);
      for (final q in content.units.expand((u) => [...u.questions, ...u.examOnly])) {
        for (final revealed in [false, true]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: buildTheme(Brightness.light),
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: QuestionView(
                    key: ValueKey('${q.id}$revealed'),
                    question: q,
                    random: Random(1),
                    revealed: revealed,
                    onAnswer: (_) {},
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull, reason: q.id);
        }
      }
    });
  }

  Future<void> openExam(WidgetTester tester) async {
    await tester.pumpWidget(RijlesApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Examen').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start proefexamen'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Question shown(WidgetTester tester) => tester.widget<QuestionView>(find.byType(QuestionView)).question;

  testWidgets('proefexamen houdt vragen en antwoorden na hervatten van de app', (tester) async {
    phone(tester);
    await openExam(tester);
    for (var i = 0; i < 50; i++) {
      final view = tester.widget<QuestionView>(find.byType(QuestionView));
      if (i < 44) view.onAnswer(rightAnswer(view.question));
      await tester.pump();
      if (i == 20) {
        final before = shown(tester).id;
        state.updateSettings((p) => p.themeMode = 'dark');
        await tester.pump(const Duration(milliseconds: 400));
        expect(shown(tester).id, before);
      }
      if (i < 49) await tester.tap(find.text('Volgende'));
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.tap(find.text('Inleveren'));
    await tester.pumpAndSettle();
    expect(find.textContaining('6 vragen nog niet'), findsOneWidget);
    await tester.tap(find.text('Inleveren').last);
    await tester.pumpAndSettle();
    expect(find.text('GESLAAGD'), findsOneWidget);
    expect(state.progress.exams.single.correct, 44);
    expect(state.dueCount, 0);
    state.updateSettings((p) => p.themeMode = 'light');
    await tester.pumpAndSettle();
    expect(find.text('GESLAAGD'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('proefexamen levert zichzelf in als de tijd om is', (tester) async {
    phone(tester);
    var now = DateTime(2026, 12, 23, 12);
    state = AppState(content: content, prefs: state.prefs, now: () => now, random: Random(5));
    await openExam(tester);
    await tester.tap(find.byTooltip('Stoppen'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Stoppen?'), findsOneWidget);
    now = now.add(const Duration(minutes: 31));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Nog niet geslaagd'), findsOneWidget);
    expect(state.openDraft, isNull);
  });

  testWidgets('dubbel tikken op Controleer slaat de uitleg niet over', (tester) async {
    phone(tester);
    final q = content.units.first.questions.firstWhere((q) => q is YesNoQuestion);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: LessonScreen(title: 't', questions: [q, ...content.units.first.questions.skip(1).take(2)]),
        ),
      ),
    );
    tester.widget<QuestionView>(find.byType(QuestionView)).onAnswer(!(q as YesNoQuestion).answer);
    await tester.pump();
    final button = tester.getCenter(find.text('Controleer'));
    await tester.tapAt(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Verder').hitTestable(at: Alignment.center), findsOneWidget);
    await tester.tapAt(button);
    await tester.pump();
    expect(find.text('Niet goed'), findsOneWidget);
    expect(shown(tester).id, q.id);
  });

  testWidgets('hotspot is zonder de tekening te beantwoorden', (tester) async {
    phone(tester);
    final q = content.units.expand((u) => u.questions).whereType<HotspotQuestion>().first;
    Object? answer;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: QuestionView(question: q, random: Random(1), onAnswer: (a) => answer = a),
          ),
        ),
      ),
    );
    final option = find.textContaining('${actorName(q.answer)} (');
    await tester.ensureVisible(option);
    await tester.tap(option);
    expect(answer, q.answer);
  });

  test('bordentrainer heeft vier verschillende antwoorden met het goede erbij', () {
    for (final sign in content.trainerSigns) {
      final q = content.signQuestion(sign, Random(1)) as ChoiceQuestion;
      expect(q.options.toSet(), hasLength(4), reason: sign.code);
      expect(q.options[q.answer], q.optionSigns ? sign.code : sign.short);
    }
  });
}
