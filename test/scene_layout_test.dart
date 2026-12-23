import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rijles_app/models/scene.dart';
import 'package:rijles_app/scene/scene_geometry.dart';
import 'package:rijles_app/scene/scene_text.dart';

/// Every scene in the content, in questions and tips alike, with the id of the nearest object that has one.
Iterable<(String, Scene)> _contentScenes() sync* {
  Iterable<(String, Scene)> walk(Object? node, String id) sync* {
    if (node is List) {
      for (final (i, x) in node.indexed) {
        yield* walk(x, x is Map && x['id'] is String ? id : '$id[$i]');
      }
    } else if (node is Map<String, dynamic>) {
      final own = node['id'] is String ? node['id'] as String : id;
      for (final e in node.entries) {
        if (e.key == 'scene' && e.value is Map<String, dynamic>) {
          yield (own, Scene.fromJson(e.value as Map<String, dynamic>));
        } else {
          yield* walk(e.value, own);
        }
      }
    }
  }

  for (final f in Directory('assets/content').listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
    yield* walk(jsonDecode(f.readAsStringSync()), f.uri.pathSegments.last);
  }
}

bool _hit(Rect a, Rect b) => a.deflate(.05).overlaps(b.deflate(.05));

/// Everything that lies on top of something else, at the start and after `play`.
List<String> _collisions(Scene scene) => [
  for (final zoom in [1.0, 1.2])
    for (final g in [SceneGeometry(scene, zoom: zoom)])
      for (final (moment, actors) in [('start', g.actors), if (scene.play != null) ('eind', g.end.actors)])
        ...() {
          final fixed = [
            for (final s in g.signs) ('bord ${s.code}', s.rect),
            for (final l in g.lights) ('licht ${l.color.name}', l.rect),
          ];
          return [
            for (final (i, a) in fixed.indexed) ...[
              if (!(Offset.zero & g.size).inflate(.1).contains(a.$2.topLeft) ||
                  !(Offset.zero & g.size).inflate(.1).contains(a.$2.bottomRight))
                '${a.$1} buiten beeld ($zoom)',
              for (final b in fixed.skip(i + 1))
                if (_hit(a.$2, b.$2)) '${a.$1} op ${b.$1} ($zoom)',
              for (final b in actors)
                if (_hit(a.$2, b.bounds)) '${a.$1} op ${b.actor.id} ($zoom, $moment)',
            ],
            for (final (i, a) in actors.indexed)
              for (final b in actors.skip(i + 1))
                if (a.overlaps(b)) '${a.actor.id} op ${b.actor.id} ($zoom, $moment)',
          ];
        }(),
];

Map<String, dynamic> _actor(String id, String? from, String to, {String kind = 'auto', String? ring}) => {
  'id': id,
  'kind': kind,
  'from': ?from,
  'ring': ?ring,
  'to': to,
};

List<Offset> _dense(List<Offset> line) => [
  for (var i = 1; i < line.length; i++)
    for (var t = 0.0; t < 1; t += .1) Offset.lerp(line[i - 1], line[i], t)!,
];

double _gap(List<Offset> a, List<Offset> b) {
  final other = _dense(b);
  return _dense(a).map((p) => other.map((q) => (p - q).distance).reduce(math.min)).reduce(math.min);
}

void main() {
  group('content', () {
    final scenes = _contentScenes().toList();

    test('signs, lights and vehicles never overlap', () {
      expect(scenes, isNotEmpty);
      final wrong = {
        for (final (id, scene) in scenes)
          if (_collisions(scene) case final list when list.isNotEmpty) id: list,
      };
      expect(wrong, isEmpty);
    });

    test('no two actors in a scene sound the same', () {
      for (final (id, scene) in scenes) {
        final heard = [for (final a in scene.actors) describeActor(scene, a).split(': ').last];
        expect(heard.toSet(), hasLength(heard.length), reason: '$id: $heard');
      }
    });
  });

  test('two signs and any number of lights fit next to each other on every arm', () {
    for (final type in ['kruising', 'rotonde', 'weg']) {
      for (final signs in [0, 1, 2]) {
        for (final arrows in [
          [null],
          ['links', 'rechtdoor'],
          ['links', 'rechtdoor', 'rechts'],
        ]) {
          for (final cyclePaths in [false, true]) {
            final arms = type == 'weg' ? ['z'] : ['n', 'o', 'z', 'w'];
            if (type == 'weg' && cyclePaths) continue;
            final scene = Scene.fromJson({
              'type': type,
              if (type == 'weg') 'oncomingLanes': 1,
              if (type == 'weg') 'centerLine': 'onderbroken',
              if (cyclePaths) 'cyclePaths': arms,
              'signs': [
                for (final arm in arms)
                  for (final code in ['B6', 'D1'].take(signs)) {'arm': arm, 'code': code},
              ],
              'lights': [
                for (final arm in arms)
                  for (final arrow in arrows) {'arm': arm, 'color': 'rood', 'arrow': ?arrow},
              ],
              'actors': [
                if (type == 'weg')
                  {'id': 'jij', 'kind': 'auto', 'lane': 0, 'pos': .1}
                else
                  for (final arm in Arm.values) _actor(arm.name, arm.name, arm.opposite.name),
              ],
            });
            expect(_collisions(scene), isEmpty, reason: '$type, $signs borden, $arrows, fietspad $cyclePaths');
          }
        }
      }
    }
  });

  test('two vehicles on the ring never overlap and the arrows into one exit stay apart', () {
    for (final a in Arm.values) {
      for (final b in Arm.values.where((b) => b != a)) {
        for (final to in Arm.values) {
          final scene = Scene.fromJson({
            'type': 'rotonde',
            'actors': [_actor('A', null, to.name, ring: a.name), _actor('B', null, to.name, ring: b.name, kind: 'bus')],
          });
          expect(_collisions(scene), isEmpty, reason: '${a.name} en ${b.name} naar ${to.name}');
          final g = SceneGeometry(scene);
          expect(
            (g.actor('A').route.last - g.actor('B').route.last).distance,
            greaterThan(4),
            reason: '${a.name} en ${b.name} naar ${to.name}',
          );
        }
      }
    }
  });

  test('oncoming left turns pass in front of each other', () {
    for (final (x, y) in [(Arm.z, Arm.n), (Arm.o, Arm.w)]) {
      Arm left(Arm from) => Arm.values[(from.index + 1) % 4];
      final g = SceneGeometry(
        Scene.fromJson({
          'type': 'kruising',
          'actors': [_actor('jij', x.name, left(x).name), _actor('A', y.name, left(y).name)],
        }),
      );
      expect(_gap(g.actor('jij').route, g.actor('A').route), greaterThan(6));
    }
  });

  test('the overtaken vehicle and the overtaker keep their arrowheads apart', () {
    for (final kind in ['auto', 'tractor']) {
      final g = SceneGeometry(
        Scene.fromJson({
          'type': 'weg',
          'oncomingLanes': 1,
          'centerLine': 'onderbroken',
          'actors': [
            {'id': 'jij', 'kind': 'auto', 'lane': 0, 'pos': .15, 'to': 'w'},
            {'id': 'A', 'kind': kind, 'lane': 0, 'pos': .5},
          ],
        }),
      );
      expect((g.actor('jij').route.last - g.actor('A').route.last).distance, greaterThan(5), reason: kind);
    }
  });

  test('standing still means no arrow and no movement', () {
    final g = SceneGeometry(
      Scene.fromJson({
        'type': 'weg',
        'oncomingLanes': 1,
        'centerLine': 'onderbroken',
        'play': 1,
        'actors': [
          {'id': 'jij', 'kind': 'auto', 'lane': 0, 'pos': .1, 'to': 'w'},
          {'id': 'B', 'kind': 'bus', 'lane': 0, 'pos': .6, 'stil': true},
        ],
      }),
    );
    expect(g.actor('B').route, isEmpty);
    expect(g.end.actor('B').center, g.actor('B').center);
    expect(g.end.actor('jij').center.dy, lessThan(g.actor('B').bounds.top));
  });

  test('play drives everyone the same share of their own route', () {
    final g = SceneGeometry(
      Scene.fromJson({
        'type': 'kruising',
        'play': .5,
        'actors': [_actor('jij', 'z', 'w'), _actor('A', 'o', 'w')],
      }),
    );
    for (final id in ['jij', 'A']) {
      final start = g.actor(id), end = g.end.actor(id);
      expect((end.route.last - start.route.last).distance, lessThan(.01), reason: 'the goal stays put');
      expect((end.center - start.center).distance, greaterThan(10));
      expect(g.actorsAt(0).firstWhere((a) => a.actor.id == id).center, start.center);
      expect((g.actorsAt(1).firstWhere((a) => a.actor.id == id).center - end.center).distance, lessThan(.01));
    }
    expect(g.end.actor('jij').heading.dx, lessThan(-.1), reason: 'halfway through the turn');
  });

  test('a queue drives off without anybody hitting the one ahead', () {
    for (final kind in ['bus', 'vrachtwagen']) {
      for (final play in [.2, .5, 1.0]) {
        final scene = Scene.fromJson({
          'type': 'kruising',
          'play': play,
          'actors': [_actor('B', 'n', 'z', kind: kind), _actor('A', 'n', 'o')],
        });
        expect(_collisions(scene), isEmpty, reason: '$kind, play $play');
      }
    }
  });

  group('the model refuses', () {
    void refuses(String why, Map<String, dynamic> json) => test(
      why,
      () => expect(
        () => Scene.fromJson({
          'actors': [
            {'id': 'jij', 'kind': 'auto', 'from': 'z', 'to': 'n', 'lane': 0, 'pos': .2},
          ],
          ...json,
        }),
        throwsFormatException,
      ),
    );
    refuses('fietsstrook en suggestiestrook tegelijk', {'type': 'weg', 'cycleLane': true, 'suggestionLane': true});
    refuses('een licht op een uitrit', {
      'type': 'kruising',
      'driveways': ['o'],
      'lights': [
        {'arm': 'o', 'color': 'rood'},
      ],
    });
    refuses('een rotonde als erf', {'type': 'rotonde', 'erf': true});
    refuses('een auto op een strook die al op is', {
      'type': 'weg',
      'lanes': 2,
      'laneEnds': 'links',
      'actors': [
        {'id': 'A', 'kind': 'auto', 'lane': 0, 'pos': .8},
      ],
    });
    refuses('de afrit nemen als die al voorbij is', {
      'type': 'weg',
      'lanes': 1,
      'exit': true,
      'actors': [
        {'id': 'A', 'kind': 'auto', 'lane': 0, 'pos': .5, 'to': 'o'},
      ],
    });
  });

  test('the description names what the picture shows', () {
    final junction = describeScene(
      Scene.fromJson({
        'type': 'kruising',
        'arms': ['n', 'o', 'z'],
        'driveways': ['o'],
        'signs': [
          {'arm': 'z', 'code': 'B1'},
        ],
        'actors': [_actor('jij', 'z', 'n'), _actor('A', 'o', 'z')],
      }),
      signLabel: (code) => code == 'B1' ? 'voorrangsweg' : code,
    );
    expect(junction, contains('In het oosten komt een uitrit over de stoep op de weg uit.'));
    expect(junction, contains('Voor jou: voorrangsweg.'));
    expect(junction, contains('A: auto, komt van rechts, uit de uitrit in het oosten, slaat linksaf'));

    final road = describeScene(
      Scene.fromJson({
        'type': 'weg',
        'oncomingLanes': 1,
        'centerLine': 'linksDoorgetrokken',
        'cycleLane': true,
        'actors': [
          {'id': 'jij', 'kind': 'auto', 'lane': 0, 'pos': .2},
          {'id': 'A', 'kind': 'fiets', 'lane': 0, 'pos': .5},
        ],
      }),
    );
    expect(road, contains('aan de kant van tegenliggers doorgetrokken en aan jouw kant onderbroken'));
    expect(road, contains('rode strook met fietssymbolen'));
    expect(road, contains('A: fietser, op de rode strook, schuin rechts voor je'));
  });
}
