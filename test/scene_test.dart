import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rijles_app/models/scene.dart';
import 'package:rijles_app/scene/scene_geometry.dart';
import 'package:rijles_app/scene/scene_view.dart';

Scene _scene(Map<String, dynamic> json) => Scene.fromJson(json);

Map<String, dynamic> _actor(String id, String kind, String from, String to) => {
  'id': id,
  'kind': kind,
  'from': from,
  'to': to,
};

/// Positive when [p] lies to the right of the arm axis, looking towards the junction.
double _rightOfAxis(SceneGeometry g, Offset p, Arm arm) {
  final v = p - g.size.center(Offset.zero);
  return switch (arm) {
    Arm.z => v.dx,
    Arm.n => -v.dx,
    Arm.o => -v.dy,
    Arm.w => v.dy,
  };
}

void main() {
  for (final type in ['kruising', 'rotonde']) {
    test('$type: traffic approaches and leaves on the right-hand side', () {
      for (final from in Arm.values) {
        for (final to in Arm.values.where((a) => a != from)) {
          for (final kind in ['auto', 'vrachtwagen', 'fiets', 'tram']) {
            final g = SceneGeometry(
              _scene({
                'type': type,
                'actors': [_actor('jij', kind, from.name, to.name)],
              }),
            );
            final a = g.actor('jij');
            final reason = '$kind ${from.name} -> ${to.name}';
            expect(_rightOfAxis(g, a.center, from), greaterThan(a.width / 2), reason: reason);
            expect(_rightOfAxis(g, a.route.last, to), lessThan(0), reason: reason);
            final towardsCentre = g.size.center(Offset.zero) - a.center;
            expect(towardsCentre.dx * a.heading.dx + towardsCentre.dy * a.heading.dy, greaterThan(0), reason: reason);
          }
        }
      }
    });
  }

  test('ring traffic drives counter-clockwise', () {
    final g = SceneGeometry(
      _scene({
        'type': 'rotonde',
        'actors': [
          {'id': 'A', 'kind': 'auto', 'ring': 'o', 'to': 'w'},
        ],
      }),
    );
    expect(g.actor('A').center.dx, greaterThan(g.size.width / 2));
    expect(g.actor('A').heading.dy, closeTo(-1, .01));
  });

  test('actors sharing an arm do not overlap and stay inside the picture', () {
    for (final type in ['kruising', 'rotonde']) {
      for (final arm in Arm.values) {
        for (final cyclePaths in [<String>[], Arm.values.map((a) => a.name).toList()]) {
          final to = arm.opposite.name;
          final g = SceneGeometry(
            _scene({
              'type': type,
              'cyclePaths': cyclePaths,
              'actors': [
                _actor('jij', 'auto', arm.name, to),
                _actor('A', 'vrachtwagen', arm.name, to),
                _actor('B', 'fiets', arm.name, to),
                _actor('C', 'bromfiets', arm.name, to),
                _actor('D', 'voetganger', arm.name, to),
                {..._actor('E', 'voetganger', arm.name, to), 'side': 'links'},
              ],
            }),
          );
          for (final a in g.actors) {
            expect((Offset.zero & g.size).expandToInclude(a.bounds), Offset.zero & g.size);
            for (final b in g.actors.where((b) => b != a)) {
              expect(a.overlaps(b), isFalse, reason: '$type ${arm.name}: ${a.actor.id} on ${b.actor.id}');
            }
          }
        }
      }
    }
  });

  testWidgets('a tap on the body or label reports that actor', (tester) async {
    tester.view.physicalSize = const Size(330, 330);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final scene = _scene({
      'type': 'kruising',
      'actors': [
        _actor('jij', 'auto', 'z', 'n'),
        _actor('A', 'fiets', 'z', 'n'),
        _actor('B', 'voetganger', 'z', 'n'),
        _actor('C', 'auto', 'o', 'w'),
      ],
    });
    String? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: SceneView(scene: scene, onActorTap: (id) => tapped = id),
      ),
    );
    final g = SceneGeometry(scene);
    for (final a in g.actors) {
      expect(a.tapArea(48 * g.size.width / 330).shortestSide * 330 / g.size.width, greaterThanOrEqualTo(47.9));
      for (final p in [a.center, a.label.center]) {
        tapped = null;
        await tester.tapAt(p * (330 / g.size.width));
        expect(tapped, a.actor.id);
      }
    }
    tapped = null;
    await tester.tapAt(const Offset(20, 20));
    expect(tapped, isNull);
  });

  group('in the app', () {
    final junction = _scene({
      'type': 'kruising',
      'actors': [_actor('jij', 'auto', 'z', 'n'), _actor('A', 'auto', 'o', 'w')],
    });
    final moving = _scene({
      'type': 'kruising',
      'play': .5,
      'actors': [_actor('jij', 'auto', 'z', 'n'), _actor('A', 'auto', 'o', 'w')],
    });

    Future<void> pump(WidgetTester tester, Widget child, {bool reducedMotion = false}) => tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
            child: child,
          ),
        ),
      ),
    );

    testWidgets('a tap on somebody\'s arrow counts as a tap on them', (tester) async {
      String? tapped;
      await pump(
        tester,
        Center(
          child: SizedBox(
            width: 330,
            child: SceneView(scene: junction, onActorTap: (id) => tapped = id),
          ),
        ),
      );
      final g = SceneGeometry(junction);
      final origin = tester.getTopLeft(find.byType(SceneView));
      for (final a in g.actors) {
        await tester.tapAt(origin + a.route.last * (330 / g.size.width));
        expect(tapped, a.actor.id);
      }
    });

    testWidgets('a parent that limits the height gets the whole picture, scaled down', (tester) async {
      await pump(
        tester,
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400, maxHeight: 260),
            child: SceneView(scene: junction),
          ),
        ),
      );
      final picture = tester.getSize(find.descendant(of: find.byType(SceneView), matching: find.byType(ClipRRect)));
      expect(picture.height, closeTo(260, .1));
      expect(picture.width, closeTo(260, .1));
      expect(tester.getSize(find.byType(SceneView)).height, closeTo(260, .1));
    });

    testWidgets('a rebuild around the scene keeps the layout and paints nothing', (tester) async {
      late StateSetter rebuild;
      var ticks = 0;
      await pump(
        tester,
        StatefulBuilder(
          builder: (context, set) {
            rebuild = set;
            return Column(
              children: [
                Text('${++ticks}'),
                SizedBox(width: 330, child: SceneView(scene: junction)),
              ],
            );
          },
        ),
      );
      final paints = find.descendant(of: find.byType(SceneView), matching: find.byType(CustomPaint));
      List<CustomPainter> painters() => [for (final p in tester.widgetList<CustomPaint>(paints)) p.painter!];
      final before = painters();
      rebuild(() {});
      await tester.pump();
      expect(ticks, 2);
      for (final (i, now) in painters().indexed) {
        expect(now.shouldRepaint(before[i]), isFalse);
      }
    });

    final replay = find.byTooltip('Opnieuw afspelen');

    testWidgets('play runs for three seconds, freezes and can be repeated', (tester) async {
      await pump(
        tester,
        Center(
          child: SizedBox(width: 330, child: SceneView(scene: moving)),
        ),
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isTrue);
      expect(replay, findsNothing);
      await tester.pump(const Duration(milliseconds: 3100));
      await tester.pumpAndSettle();
      expect(replay, findsOneWidget);
      expect(tester.getSize(replay).shortestSide, greaterThanOrEqualTo(48));

      await tester.tap(replay);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(replay, findsNothing);
      expect(await tester.pumpAndSettle(), greaterThan(1));
      expect(replay, findsOneWidget);
    });

    testWidgets('reduced motion shows the end state at once', (tester) async {
      await pump(
        tester,
        Center(
          child: SizedBox(width: 330, child: SceneView(scene: moving)),
        ),
        reducedMotion: true,
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(replay, findsNothing);
      String? tapped;
      await pump(
        tester,
        Center(
          child: SizedBox(
            width: 330,
            child: SceneView(scene: moving, onActorTap: (id) => tapped = id),
          ),
        ),
        reducedMotion: true,
      );
      final g = SceneGeometry(moving);
      await tester.tapAt(tester.getTopLeft(find.byType(SceneView)) + g.end.actor('A').center * (330 / g.size.width));
      expect(tapped, 'A');
    });

    testWidgets('play waits while the scene is scrolled off screen', (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await pump(
        tester,
        SingleChildScrollView(
          controller: scroll,
          child: Column(
            children: [
              SizedBox(width: 330, child: SceneView(scene: moving)),
              const SizedBox(height: 3000),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isTrue);
      scroll.jumpTo(1500);
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      scroll.jumpTo(0);
      await tester.pump();
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(replay, findsOneWidget);
    });

    testWidgets('leaving halfway leaves nothing running', (tester) async {
      await pump(
        tester,
        Center(
          child: SizedBox(width: 330, child: SceneView(scene: moving)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpWidget(const SizedBox());
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('screen readers get the scene and one button per actor', (tester) async {
      final semantics = tester.ensureSemantics();
      final tapped = <String>[];
      await pump(
        tester,
        Center(
          child: SizedBox(
            width: 330,
            child: SceneView(scene: junction, selectedActor: 'A', onActorTap: tapped.add),
          ),
        ),
      );
      expect(find.bySemanticsLabel(describeScene(junction)), findsOneWidget);
      for (final a in junction.actors) {
        final node = tester.getSemantics(find.bySemanticsLabel(describeActor(junction, a)));
        expect(node, isSemantics(isButton: true, hasTapAction: true, isSelected: a.id == 'A'));
        expect(node.rect.shortestSide, greaterThanOrEqualTo(47.9));
      }
      semantics.dispose();
    });
  });
}
