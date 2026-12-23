import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rijles_app/data/content.dart';
import 'package:rijles_app/main.dart';
import 'package:rijles_app/models/course.dart';
import 'package:rijles_app/screens/exam.dart';
import 'package:rijles_app/screens/intro.dart';
import 'package:rijles_app/screens/lesson.dart';
import 'package:rijles_app/screens/profile.dart';
import 'package:rijles_app/services/reminder.dart';
import 'package:rijles_app/state/app_state.dart';
import 'package:rijles_app/state/progress.dart' as saved;
import 'package:rijles_app/state/streak.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());

  @override
  Future<String> loadString(String key, {bool cache = true}) async => utf8.decode(File(key).readAsBytesSync());
}

const today = '2026-12-23';
String ago(int days) => addDays(today, -days);

void main() {
  late Content content;
  late List<Lesson> lessons;

  setUpAll(() async {
    content = await Content.load(_DiskBundle());
    lessons = content.units.expand((u) => u.lessons).toList();
    // The stand-in font is far wider, which says nothing about what fits.
    final font = FontLoader('Overpass');
    for (final weight in ['400', '600', '800']) {
      font.addFont(_DiskBundle().load('assets/fonts/Overpass-$weight.ttf'));
    }
    await font.load();
  });

  setUp(() => Reminder.debugSupported = true);
  tearDown(() => Reminder.debugSupported = null);

  Future<AppState> open(
    WidgetTester tester, {
    Size size = const Size(360, 720),
    double textScale = 1,
    void Function(saved.Progress p)? progress,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final p = saved.Progress()..introSeen = true;
    progress?.call(p);
    SharedPreferences.setMockInitialValues({'progress_v1': jsonEncode(p.toJson())});
    final state = AppState(
      content: content,
      prefs: await SharedPreferences.getInstance(),
      now: () => DateTime(2026, 12, 23, 12),
      random: Random(5),
    );
    await tester.pumpWidget(RijlesApp(key: UniqueKey(), state: state));
    await tester.pumpAndSettle();
    return state;
  }

  /// [due] of the questions have to be repeated today.
  void finish(saved.Progress p, int count, {int due = 0}) {
    for (final lesson in lessons.take(count)) {
      p.lessons[lesson.id] = 80;
      for (final q in lesson.questions) {
        p.cards[q.id] = saved.Card(2, due-- > 0 ? today : ago(-3));
      }
    }
  }

  void practised(saved.Progress p, Iterable<int> daysAgo) {
    for (final d in daysAgo) {
      p.kmByDay[ago(d)] = 40;
    }
  }

  Future<void> tab(WidgetTester tester, String name) async {
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('kennismaking', () {
    testWidgets('in drie stappen naar de route', (tester) async {
      final state = await open(tester, progress: (p) => p.introSeen = false);
      expect(find.text('Welkom bij Rijles'), findsOneWidget);
      await tester.tap(find.text('Verder'));
      await tester.pumpAndSettle();
      expect(find.text('Kies je examendatum'), findsOneWidget);
      await tester.tap(find.text('Verder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stevig: 3 lessen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Naar de route'));
      await tester.pumpAndSettle();
      expect(find.byType(IntroScreen), findsNothing);
      expect(state.progress.dailyGoal, 60);
      expect(state.progress.introSeen, isTrue);
    });

    testWidgets('is over te slaan', (tester) async {
      final state = await open(tester, progress: (p) => p.introSeen = false);
      await tester.tap(find.text('Overslaan'));
      await tester.pumpAndSettle();
      expect(find.byType(IntroScreen), findsNothing);
      expect(state.progress.introSeen, isTrue);
    });

    testWidgets('komt niet voor wie al bezig was', (tester) async {
      await open(
        tester,
        progress: (p) {
          p.introSeen = false;
          practised(p, [1]);
        },
      );
      expect(find.byType(IntroScreen), findsNothing);
    });
  });

  group('route', () {
    testWidgets('opent bij je les en brengt je daar terug', (tester) async {
      await open(tester, progress: (p) => finish(p, 20));
      final current = find.text(lessons[20].title);
      expect(current.hitTestable(), findsOneWidget);
      expect(find.text('Naar je les'), findsNothing);

      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 1500));
      await tester.pumpAndSettle();
      expect(current.hitTestable(), findsNothing);
      await tester.tap(find.text('Naar je les'));
      await tester.pumpAndSettle();
      expect(current.hitTestable(), findsOneWidget);
      expect(find.text('Naar je les'), findsNothing);
    });

    testWidgets('rijdt na een les door naar de volgende, ook in een nieuw hoofdstuk', (tester) async {
      final last = content.units.first.lessons.length - 1;
      final state = await open(tester, progress: (p) => finish(p, last));
      final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      final before = position.pixels;
      double stopY() => tester.getTopLeft(find.text(lessons[last].title, skipOffstage: false)).dy;
      final parkedY = stopY();
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('les'))));
      await tester.pumpAndSettle();
      state.updateSettings((p) => p.lessons[lessons[last].id] = 90);
      await tester.pumpAndSettle();
      expect(stopY(), closeTo(parkedY, 1), reason: 'pas rijden als de kaart weer in beeld is');
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(before + 100));
      expect(find.text(lessons[last + 1].title).hitTestable(), findsOneWidget);
    });

    testWidgets('les op slot zegt welke les eerst moet', (tester) async {
      await open(tester);
      await tester.tap(find.text(lessons[1].title));
      await tester.pump();
      expect(find.textContaining('Doe eerst "${lessons[0].title}"'), findsOneWidget);
      expect(find.byType(LessonScreen), findsNothing);
    });

    testWidgets('eindigt bij het proefexamen', (tester) async {
      await open(tester, progress: (p) => finish(p, lessons.length));
      await tester.tap(find.text('Finish: proefexamen'));
      await tester.pumpAndSettle();
      expect(find.byType(ExamIntroScreen).hitTestable(), findsOneWidget);
    });
  });

  group('vandaag', () {
    testWidgets('eerst herhalen vanaf twaalf vragen, maar de les blijft open', (tester) async {
      await open(tester, progress: (p) => finish(p, 3, due: 14));
      expect(find.text('12 vragen herhalen'), findsOneWidget);
      await tester.tap(find.text(lessons[3].title));
      await tester.pumpAndSettle();
      expect(find.byType(LessonScreen), findsOneWidget);
    });

    testWidgets('bij weinig herhalingen de volgende les', (tester) async {
      await open(tester, progress: (p) => finish(p, 3, due: 11));
      await tester.tap(find.text('Volgende les: ${lessons[3].title}'));
      await tester.pumpAndSettle();
      expect(find.byType(LessonScreen), findsOneWidget);
    });

    testWidgets('na alle lessen een proefexamen, zonder dat de klok al loopt', (tester) async {
      final state = await open(tester, progress: (p) => finish(p, lessons.length));
      await tester.tap(find.text('Doe een proefexamen'));
      await tester.pumpAndSettle();
      expect(find.byType(ExamIntroScreen).hitTestable(), findsOneWidget);
      expect(state.openDraft, isNull);
    });

    testWidgets('noemt na een gebroken streak je record', (tester) async {
      await open(
        tester,
        progress: (p) {
          p.freezes = 0;
          practised(p, [for (var d = 9; d < 21; d++) d]);
        },
      );
      expect(find.textContaining('Je record staat op 12 dagen'), findsOneWidget);
    });
  });

  testWidgets('pechhulp meldt zich één keer', (tester) async {
    final state = await open(
      tester,
      progress: (p) {
        p.freezes = 1;
        practised(p, [2, 3, 4]);
      },
    );
    expect(find.text('Pechhulp heeft je streak gered'), findsOneWidget);
    expect(find.textContaining('Je pechhulp is nu op'), findsOneWidget);
    await tester.tap(find.text('Verder'));
    await tester.pumpAndSettle();
    expect(state.freezesJustUsed, 0);
    await tab(tester, 'Profiel');
    expect(find.text('Pechhulp heeft je streak gered'), findsNothing);
  });

  testWidgets('balk bovenin legt streak, pechhulp en km uit', (tester) async {
    await open(tester, progress: (p) => practised(p, [1, 2]));
    for (final (label, uitleg) in [
      ('Streak: 2 dagen', 'Vandaag nog één ronde'),
      ('Pechhulp: ', 'redt pechhulp je streak vanzelf'),
      ('Vandaag 0 van 40 km', 'Elke vraag is 2 km'),
    ]) {
      await tester.tap(find.bySemanticsLabel(RegExp('^$label')).first);
      await tester.pumpAndSettle();
      expect(find.textContaining(uitleg), findsOneWidget);
      await tester.tap(find.text('Begrepen'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('teller stopt bij 99+', (tester) async {
    await open(tester, progress: (p) => finish(p, 15, due: 150));
    expect(find.text('99+'), findsOneWidget);
  });

  testWidgets('breed scherm heeft de navigatie aan de zijkant', (tester) async {
    await open(tester, size: const Size(1280, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await open(tester, size: const Size(800, 1200));
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('terug gaat vanaf een ander tabblad eerst naar de route', (tester) async {
    await open(tester);
    await tab(tester, 'Oefenen');
    expect(find.text('Slim herhalen').hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Slim herhalen').hitTestable(), findsNothing);
  });

  testWidgets('oefenen: herhalen, per onderwerp en borden', (tester) async {
    await open(tester, progress: (p) => finish(p, 5, due: 40));
    await tab(tester, 'Oefenen');
    expect(find.textContaining('12 van 40 nu'), findsOneWidget);
    for (final knop in ['Herhalen', content.units.last.title, content.signCategories.first]) {
      await tapVisible(tester, find.text(knop).last);
      expect(find.byType(LessonScreen), findsOneWidget, reason: knop);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }
  });

  group('profiel', () {
    /// Stands in for the clipboard of the device.
    String? clipboard;
    setUp(() {
      clipboard = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String;
          return call.method == 'Clipboard.getData' && clipboard != null ? {'text': clipboard} : null;
        },
      );
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    testWidgets('voortgang exporteren, wissen, importeren en dat weer ongedaan maken', (tester) async {
      final state = await open(tester, progress: (p) => finish(p, 4));
      await tab(tester, 'Profiel');
      await tapVisible(tester, find.text('Exporteren'));
      expect(clipboard, state.exportProgress());

      await tapVisible(tester, find.text('Voortgang wissen'));
      await tester.tap(find.text('Bewaren'));
      await tester.pumpAndSettle();
      expect(state.progress.lessons, hasLength(4));
      await tapVisible(tester, find.text('Voortgang wissen'));
      await tester.tap(find.text('Wissen'));
      await tester.pumpAndSettle();
      expect(state.progress.lessons, isEmpty);

      await tapVisible(tester, find.text('Importeren'));
      await tester.tap(find.text('Vervangen'));
      await tester.pumpAndSettle();
      expect(state.progress.lessons, hasLength(4));
      await tester.tap(find.text('Ongedaan maken'));
      await tester.pumpAndSettle();
      expect(state.progress.lessons, isEmpty);
    });

    testWidgets('verkeerde tekst importeren verandert niets', (tester) async {
      final state = await open(tester, progress: (p) => finish(p, 4));
      await tab(tester, 'Profiel');
      await tapVisible(tester, find.text('Importeren'));
      await tester.enterText(find.byType(TextField), 'boodschappen');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vervangen'));
      await tester.pumpAndSettle();
      expect(find.text('Dit is geen voortgang van Rijles.'), findsOneWidget);
      expect(state.progress.lessons, hasLength(4));
    });

    testWidgets('waarschuwt als de examendatum te krap is', (tester) async {
      final state = await open(tester, progress: (p) => p.examDate = ago(-10));
      await tab(tester, 'Profiel');
      expect(find.textContaining('dat past niet goed'), findsOneWidget);
      await tapVisible(tester, find.text('Datum weghalen'));
      expect(state.progress.examDate, isNull);
      expect(find.text('Kies je examendatum'), findsOneWidget);
    });

    testWidgets('kalender bladert tot de eerste oefendag', (tester) async {
      await open(tester, progress: (p) => practised(p, [1, 30]));
      await tab(tester, 'Profiel');
      expect(find.text('december 2026'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Vorige maand'));
      expect(find.text('november 2026'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Geoefend op 23')), findsOneWidget);
      expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_left)).onPressed, isNull);
      await tapVisible(tester, find.byTooltip('Volgende maand'));
      expect(find.text('december 2026'), findsOneWidget);
    });

    group('herinnering', () {
      const channel = MethodChannel('rijles/systeem');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      tearDown(() => messenger.setMockMethodCallHandler(channel, null));

      Future<AppState> turnOn(WidgetTester tester, {required bool allowed}) async {
        messenger.setMockMethodCallHandler(channel, (call) async => allowed);
        final state = await open(tester);
        await tab(tester, 'Profiel');
        await tapVisible(tester, find.byType(Switch));
        return state;
      }

      testWidgets('gaat pas aan na toestemming, en weer uit', (tester) async {
        final state = await turnOn(tester, allowed: true);
        expect(state.progress.reminderMinutes, 19 * 60 + 30);
        expect(find.text('Om 19:30'), findsOneWidget);
        expect(find.textContaining('Geen melding gekregen?'), findsOneWidget);
        await tapVisible(tester, find.byType(Switch));
        expect(state.progress.reminderMinutes, isNull);
        expect(find.textContaining('Geen melding gekregen?'), findsNothing);
      });

      testWidgets('blijft uit zonder toestemming', (tester) async {
        final state = await turnOn(tester, allowed: false);
        expect(state.progress.reminderMinutes, isNull);
        expect(find.textContaining('Meldingen staan uit'), findsOneWidget);
      });

      testWidgets('is er niet waar meldingen niet kunnen', (tester) async {
        Reminder.debugSupported = false;
        await open(tester);
        await tab(tester, 'Profiel');
        expect(find.byType(ReminderSettings), findsNothing);
      });
    });
  });

  final states = <String, void Function(saved.Progress p)>{
    'nieuw': (p) {},
    'na een week': (p) {
      finish(p, 7, due: 20);
      practised(p, [for (var d = 1; d < 8; d++) d]);
      p
        ..examDate = ago(-60)
        ..reminderMinutes = 19 * 60 + 30;
    },
    'een week voor het examen': (p) {
      finish(p, lessons.length);
      practised(p, [for (var d = 0; d < 138; d++) d]);
      p
        ..kmByDay[today] = 138
        ..dailyGoal = 100
        ..examDate = ago(-6)
        ..exams = [
          for (final n in [41, 47, 48, 47]) saved.ExamResult(day: ago(2), correct: n, total: 50, fresh: 3),
        ];
    },
  };

  for (final MapEntry(key: name, value: progress) in states.entries) {
    testWidgets('$name: alles past, ook met grote tekst', (tester) async {
      for (final (size, scale) in const [
        (Size(360, 720), 1.0),
        (Size(360, 720), 2.0),
        (Size(320, 568), 1.5),
        (Size(740, 360), 1.0),
        (Size(1280, 800), 1.0),
        (Size(900, 420), 2.0),
      ]) {
        await open(tester, size: size, textScale: scale, progress: progress);
        for (final name in ['Oefenen', 'Profiel', 'Route']) {
          await tab(tester, name);
          expect(tester.takeException(), isNull, reason: '$name $size x$scale');
        }
      }
    });

    for (final theme in ['light', 'dark']) {
      testWidgets('$name: leesbaar en goed te raken ($theme)', (tester) async {
        final semantics = tester.ensureSemantics();
        await open(
          tester,
          // Nothing half scrolled away, which would count as too small to hit.
          size: const Size(360, 7600),
          progress: (p) {
            progress(p);
            p.themeMode = theme;
          },
        );
        for (final name in ['Route', 'Oefenen', 'Profiel']) {
          await tab(tester, name);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: name);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: name);
          await expectLater(tester, meetsGuideline(textContrastGuideline), reason: name);
        }
        semantics.dispose();
      });
    }
  }
}
