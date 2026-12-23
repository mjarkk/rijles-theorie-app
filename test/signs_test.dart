import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rijles_app/data/content.dart';
import 'package:rijles_app/models/question.dart';
import 'package:rijles_app/screens/sign_catalog.dart';
import 'package:rijles_app/state/app_state.dart';
import 'package:rijles_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());

  @override
  Future<String> loadString(String key, {bool cache = true}) async => utf8.decode(File(key).readAsBytesSync());
}

void main() {
  late Content content;
  late AppState state;

  setUpAll(() async => content = await Content.load(_DiskBundle()));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    state = AppState(content: content, prefs: await SharedPreferences.getInstance(), random: Random(5));
  });

  group('gegevens', () {
    test('elk bord heeft een korte naam, uitleg, beschrijving en plaatje', () {
      for (final s in content.signs.values) {
        expect(s.short.length, inInclusiveRange(3, 58), reason: s.code);
        expect(s.hint, endsWith('.'), reason: s.code);
        expect(s.look, isNotEmpty, reason: s.code);
        final png = File('assets/signs/${s.code}.png').readAsBytesSync().buffer.asByteData();
        expect(max(png.getUint32(16), png.getUint32(20)), inInclusiveRange(240, 512), reason: s.code);
      }
      expect({for (final s in content.signs.values) s.short}, hasLength(content.signs.length));
    });

    test('elke categorie heeft genoeg borden voor een ronde van tien', () {
      for (final category in content.signCategories) {
        expect(state.signRound(category: category), hasLength(10), reason: category);
      }
    });

    test('verwijzingen naar andere borden bestaan', () {
      for (final s in content.signs.values) {
        expect(content.signs.keys, containsAll({...s.confusedWith, ...s.avoid}), reason: s.code);
      }
    });
  });

  test('nooit twee goede antwoorden, in beide richtingen', () {
    for (final sign in content.trainerSigns) {
      for (var seed = 0; seed < 60; seed++) {
        for (final asPictures in [false, true]) {
          final q = content.signQuestion(sign, Random(seed), reverse: asPictures) as ChoiceQuestion;
          expect(q.options.toSet(), hasLength(4), reason: sign.code);
          expect(q.options[q.answer], asPictures ? sign.code : sign.short);
          for (final option in q.options.skip(1)) {
            final wrong = content.signs.values.firstWhere((s) => (asPictures ? s.code : s.short) == option);
            final alsoTrue = asPictures ? wrong.avoid.contains(sign.code) : sign.avoid.contains(wrong.code);
            expect(alsoTrue, isFalse, reason: '${sign.code} met ${wrong.code}');
          }
        }
      }
    }
  });

  test('een ruimer bord is geen fout antwoord, het engere bord wel', () {
    // C6 (cars and everything wider) also bars lorries; C7 does not bar cars.
    Set<Object> options(String code, {required bool asPictures}) => {
      for (var seed = 0; seed < 300; seed++)
        ...(content.signQuestion(content.signs[code]!, Random(seed), reverse: asPictures) as ChoiceQuestion).options,
    };
    final lorry = content.signs['C7']!.short;
    expect(options('C6', asPictures: false), isNot(contains(lorry)));
    expect(options('C7', asPictures: true), isNot(contains('C6')));
    expect(options('B7', asPictures: false), isNot(contains(content.signs['B6']!.short)));
    expect(options('B7', asPictures: true), contains('B6'));
  });

  test('lookalikes staan bij de foute antwoorden', () {
    for (final (code, other) in [('J12', 'J13'), ('C17', 'C18'), ('DB-dimlicht', 'DB-grootlicht'), ('AG-2', 'AG-3')]) {
      final shown = [
        for (var seed = 0; seed < 40; seed++)
          (content.signQuestion(content.signs[code]!, Random(seed), reverse: true) as ChoiceQuestion).options,
      ];
      expect(shown.where((o) => o.contains(other)).length, greaterThan(15), reason: code);
    }
  });

  test('vraagt naar een bord, gebaar, lampje of verkeerslicht', () {
    String prompt(String code) => content.signQuestion(content.signs[code]!, Random(1), reverse: false).prompt;
    expect(prompt('B6'), 'Wat betekent dit bord?');
    expect(prompt('AG-1'), 'Wat betekent dit gebaar?');
    expect(prompt('DB-accu'), 'Wat betekent dit lampje?');
    expect(prompt('VL-bus'), 'Wat betekent dit verkeerslicht?');
    expect(prompt('C22e5'), 'Wat betekent dit onderbord?');
    expect(content.signs['A1-30-ZB']!.source, 'RVV bijlage 1, bord A1');
    expect(content.signs['C23-02']!.source, 'RVV bijlage 1, bord C23-02');
    expect(content.signs['C22e5']!.source, 'RVV bijlage 1, bord C22e5');
    expect(content.signs['FIETSSTRAAT']!.source, isNull);
  });

  test('ronde: eerst herhalen, dan de kern, dan de rest', () {
    const category = 'Waarschuwing';
    final signs = content.trainerSigns.where((s) => s.category == category).toList();
    final extra = signs.firstWhere((s) => !s.core);
    final id = '${Content.signPrefix}${extra.code}';
    state.progress.review(id, correct: false, today: '2020-01-01');
    final round = state.signRound(category: category);
    expect(round.first.id, id);
    for (final q in round.skip(1)) {
      expect(content.signs[q.id.substring(Content.signPrefix.length)]!.core, isTrue);
    }

    for (final s in signs) {
      state.progress.review('${Content.signPrefix}${s.code}', correct: true, today: state.today);
    }
    expect(state.signRound(category: category), hasLength(10), reason: 'altijd kunnen oefenen');
  });

  group('bordenboek', () {
    Future<void> open(
      WidgetTester tester, {
      String? category,
      Size size = const Size(360, 720),
      double scale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: SignCatalogScreen(category: category),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    test('zoekt op betekenis, code en alles wat erop staat', () {
      List<String> find(String query) => [for (final s in findSigns(content.signs.values, query)) s.code];
      expect(find('b6').first, 'B6');
      expect(find('mtx 50').first, 'MTX-50');
      expect(find('  parkeren  FIETS ').every((c) => content.signs.containsKey(c)), isTrue);
      expect(find('accu'), contains('DB-accu'));
      expect(find('xyzzy'), isEmpty);
    });

    testWidgets('opent op een categorie, zoekt overal en toont de officiële tekst', (tester) async {
      await open(tester, category: 'Voorrang');
      expect(find.text(content.signs['B1']!.short), findsOneWidget);
      expect(find.text('Dashboardlampje'), findsNothing);

      await tester.enterText(find.byType(TextField), 'oliedruk');
      await tester.pumpAndSettle();
      expect(find.text(content.signs['DB-oliedruk']!.short), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'B6');
      await tester.pumpAndSettle();
      await tester.tap(find.text(content.signs['B6']!.short));
      await tester.pumpAndSettle();
      expect(find.text('Officiële tekst'), findsOneWidget);
      expect(find.text('RVV bijlage 1, bord B6'), findsOneWidget);

      final other = find.text(content.signs['B7']!.short).last;
      await tester.ensureVisible(other);
      await tester.tap(other);
      await tester.pumpAndSettle();
      expect(find.text('RVV bijlage 1, bord B7'), findsOneWidget);
    });

    testWidgets('kiest een andere categorie en meldt een lege zoekopdracht', (tester) async {
      await open(tester, category: 'bestaat niet');
      await tester.tap(find.text('Alles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rijrichting').last);
      await tester.pumpAndSettle();
      expect(find.text(content.signs['C3']!.short), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'xyzzy');
      await tester.pumpAndSettle();
      expect(find.textContaining('Niets gevonden'), findsOneWidget);
      await tester.tap(find.byTooltip('Zoekopdracht wissen'));
      await tester.pumpAndSettle();
      expect(find.text(content.signs['C3']!.short), findsOneWidget);
    });

    for (final (size, scale) in [(const Size(360, 720), 2.0), (const Size(320, 568), 1.5)]) {
      testWidgets('past op ${size.width.toInt()} px met tekst x$scale', (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester, size: size, scale: scale);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        for (var i = 0; i < 80; i++) {
          await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
          await tester.pump();
        }
        await open(tester, size: size, scale: scale, category: 'Aanwijzingen en verkeerslichten');
        await tester.tap(find.text('Aanwijzingen en verkeerslichten').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Alles'));
        await tester.pumpAndSettle();
        handle.dispose();
      });
    }

    testWidgets('detail past bij grote tekst', (tester) async {
      for (final code in ['AG-6', 'VL-rechtsaf-fietsers-vrij', 'DB-oliedruk', 'FIETSSTRAAT']) {
        await open(tester, size: const Size(320, 568), scale: 2);
        showSign(tester.element(find.byType(TextField)), content.signs[code]!);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: code);
      }
    });
  });
}
