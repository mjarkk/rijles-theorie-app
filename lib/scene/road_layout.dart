part of 'scene_geometry.dart';

const _roadSize = Size(100, 86);

class RoadLayout {
  RoadLayout._({
    required this.laneWidth,
    required this.left,
    required this.leftLanes,
    required this.center,
    required this.rightLanes,
    required this.right,
    required this.cycleWidth,
    required this.crossingY,
    required this.stopY,
    required this.ends,
    required this.exitLine,
    required this.otherCarriageway,
  });

  factory RoadLayout(Scene s) {
    final sides = s.oncomingLanes > 0 ? 2 : 1;
    final cycle = s.cycleLane || s.suggestionLane ? .45 : 0.0, shoulder = s.shoulder ? .7 : 0.0;
    final units = s.lanes + s.oncomingLanes + (cycle + shoulder) * sides;
    final lane = math.min(15.0, (_roadSize.width - 34) / units);
    final left = (_roadSize.width - units * lane) / 2;
    final leftLanes = left + (sides == 2 ? (cycle + shoulder) * lane : 0);
    final center = leftLanes + s.oncomingLanes * lane;
    final rightLanes = center + s.lanes * lane;
    final crossingY = _roadSize.height * .42;
    final exitX = rightLanes + lane / 2;
    return RoadLayout._(
      laneWidth: lane,
      left: left,
      leftLanes: leftLanes,
      center: center,
      rightLanes: rightLanes,
      right: _roadSize.width - left,
      cycleWidth: cycle * lane,
      crossingY: crossingY,
      stopY: crossingY + (s.markings.any((m) => m.kind == MarkingKind.zebra) ? 5 : 0),
      ends: s.laneEnds,
      exitLine: s.exit
          ? (_Route(Offset(exitX, 68))
                  ..line(Offset(exitX, exitBend))
                  ..cubic(Offset(exitX, 24), Offset(exitX + (106 - exitX) * .4, 12), const Offset(106, 0)))
                .points
          : const [],
      otherCarriageway: s.oncomingLanes == 0 && s.shoulder && left > 21 ? left - 17 : null,
    );
  }

  /// Where an ending lane starts to narrow and where it is gone.
  static const double taperFrom = 36, taperTo = 12;

  /// Where the exit bends away from the main road.
  static const double exitBend = 42;

  final double laneWidth;

  /// Outer edges of the asphalt, and the edges of the driving lanes proper.
  final double left, leftLanes, center, rightLanes, right;
  final double cycleWidth;
  final double crossingY, stopY;
  final RoadSide? ends;

  /// Centre line of the exit, from below; empty without one.
  final List<Offset> exitLine;

  /// Motorways only: right edge of the opposite carriageway behind the median.
  final double? otherCarriageway;

  /// How much of the ending lane is gone at [y].
  double lostAt(double y) => ends == null ? 0 : laneWidth * ((taperFrom - y) / (taperFrom - taperTo)).clamp(0, 1);
}

SceneGeometry _layoutRoad(Scene s, double zoom) {
  final width = _roadSize.width, height = _roadSize.height;
  final r = RoadLayout(s);
  final lane = r.laneWidth;
  final hasZebra = s.markings.any((m) => m.kind == MarkingKind.zebra);
  final g = SceneGeometry._(s, _roadSize, zoom, road: r);
  final scale = math.min(1.0, lane / 12.5);

  double laneX(bool oncoming, int i) => (oncoming ? r.leftLanes : r.center) + (i + .5) * lane;

  final bodies = <SceneActor, Rect>{};
  for (final a in s.actors) {
    final b = bodySize(a.kind) * scale;
    final up = !a.oncoming;
    var x = laneX(a.oncoming, a.lane!);
    var y = height - 9 - a.pos * (height - 9 - 14);
    if (a.kind == ActorKind.voetganger) {
      x = a.leftSide ? r.left - 5 : r.right + 5;
      if (hasZebra) y = r.crossingY;
    } else if (_hugsKerb(a)) {
      final side = up ? 1 : -1;
      x = r.cycleWidth > 0
          ? (up ? r.rightLanes : r.leftLanes) + side * r.cycleWidth / 2
          : x + side * (lane / 2 - b.width / 2 - .4);
    }
    y = y.clamp(b.height / 2 + 1, height - b.height / 2 - 1);
    bodies[a] = Rect.fromCenter(center: Offset(x, y), width: b.width, height: b.height);
  }

  double direction(SceneActor a) => a.oncoming ? 1 : -1;
  double noseOf(SceneActor a) => bodies[a]!.center.dy + direction(a) * bodies[a]!.height / 2;

  /// Whoever is next in front of [a], with the distances from its nose to that tail and nose.
  ({SceneActor actor, double tail, double nose})? leaderOf(SceneActor a) {
    ({SceneActor actor, double tail, double nose})? best;
    for (final o in bodies.entries) {
      if (o.key == a || (o.value.center.dx - bodies[a]!.center.dx).abs() > lane * .45) continue;
      final near = (o.value.center.dy - noseOf(a)) * direction(a) - o.value.height / 2;
      if (near > -.5 && (best == null || near < best.tail)) {
        best = (actor: o.key, tail: near, nose: near + o.value.height);
      }
    }
    return best;
  }

  bool overtakes(SceneActor a) =>
      !a.still &&
      !_hugsKerb(a) &&
      a.to == (a.oncoming ? Arm.o : Arm.w) &&
      a.lane == (a.oncoming ? s.oncomingLanes - 1 : 0) &&
      s.lanes + s.oncomingLanes > 1;
  bool takesExit(SceneActor a) => s.exit && a.to == Arm.o && !a.oncoming && a.lane == s.lanes - 1;
  final overtaken = {for (final a in s.actors.where(overtakes)) ?leaderOf(a)?.actor};

  List<Offset> routeOf(SceneActor a) {
    final dir = direction(a);
    final nose = Offset(bodies[a]!.center.dx, noseOf(a));
    final ending = !a.oncoming && s.laneEnds != null && a.lane == (s.laneEnds == RoadSide.links ? 0 : s.lanes - 1);
    final room = switch (dir < 0 ? nose.dy : height - nose.dy) {
      // Whoever stays in a lane that ends gets no further than the start of the taper.
      final d when ending && a.toLane == null => d - RoadLayout.taperFrom + 2,
      final d => d - 2,
    };
    final route = _Route(nose);
    Offset ahead(double x, double by) => Offset(x, nose.dy + dir * by);
    final leader = leaderOf(a);
    if (a.toLane != null && a.toLane != a.lane) {
      final x = laneX(a.oncoming, a.toLane!);
      final length = math.min(room, 24.0);
      route
        ..line(ahead(nose.dx, length * .1))
        ..sidestep(ahead(x, length * .75))
        ..line(ahead(x, length));
    } else if (takesExit(a)) {
      final x = r.exitLine.first.dx;
      if (nose.dy > RoadLayout.exitBend + 12) {
        route.sidestep(Offset(x, math.max(RoadLayout.exitBend, nose.dy - 22)));
      }
      final bend = [
        for (final p in r.exitLine)
          if (p.dy < route.points.last.dy - 6 && p.dx < width - 6) p,
      ];
      if (bend.length > 1) {
        route.merge(const Offset(0, -1), bend.first, (bend[1] - bend[0]) / (bend[1] - bend[0]).distance);
        bend.skip(1).forEach(route.line);
      }
    } else if (overtakes(a)) {
      final x = nose.dx + dir * lane;
      final out = math.min(room * .6, 13.0);
      route.sidestep(ahead(x, out));
      final back = leader == null ? double.infinity : math.min(room, leader.nose + 16);
      if (leader != null && back >= leader.nose + 12) {
        route
          ..line(ahead(x, math.max(out, leader.nose - 1)))
          ..sidestep(ahead(nose.dx, back - 4))
          ..line(ahead(nose.dx, back));
      } else {
        route.line(ahead(x, math.min(room, math.max(out + 6, leader == null ? 0 : leader.nose + 5))));
      }
    } else {
      // Short in front of an overtaker, whose arrow comes back into this lane.
      final longest = overtaken.contains(a) ? 6.5 : 14.0;
      final length = math.min(math.min(room, longest), (leader?.tail ?? 99) - 1.5);
      if (length >= 5) route.line(ahead(nose.dx, length));
    }
    return route.points.length < 2 ? const [] : route.points;
  }

  for (final a in s.actors) {
    final body = bodies[a]!;
    if (a.kind == ActorKind.voetganger && hasZebra) {
      final h = Offset(a.leftSide ? 1 : -1, 0);
      g._add(
        ActorGeometry(
          actor: a,
          center: body.center,
          heading: h,
          width: body.width,
          length: body.height,
          route: [body.center + h * 2, Offset(width - body.center.dx, body.center.dy)],
        ),
      );
      continue;
    }
    g._add(
      ActorGeometry(
        actor: a,
        center: body.center,
        heading: Offset(0, direction(a)),
        width: body.width,
        length: body.height,
        route: routeOf(a),
        rails: a.kind == ActorKind.tram ? [Offset(body.center.dx, height), Offset(body.center.dx, 0)] : const [],
      ),
    );
  }

  final verge = (s.exit ? r.rightLanes + lane : r.right) + 1.5;
  final bottom = height - 2, right = width - 1.5;
  // A sign that belongs to something stands just before it.
  final before = hasZebra
      ? r.crossingY + 6
      : s.exit
      ? RoadLayout.exitBend + 2
      : null;
  final whole = (rect: Rect.fromLTRB(verge, before ?? 2, right, bottom), wish: before ?? 14.0);
  var regions = [whole];
  final lights = _sortedLights(s, (arm) => arm != Arm.n && arm != Arm.w);
  if (lights.isNotEmpty) {
    final row = _lightRow(lights.length, g.uiScale, room: right - verge - .5);
    final origin = Offset(verge + .5, r.stopY + 1);
    for (final (i, l) in lights.indexed) {
      g.lights.add((color: l.color, arrow: l.arrow, rect: row.rects[i].shift(origin)));
    }
    final block = origin & row.size;
    regions = [
      if (before == null) (rect: Rect.fromLTRB(verge, 2, right, block.top - 1.5), wish: 14.0),
      (rect: Rect.fromLTRB(block.right + 1.5, block.top, right, bottom), wish: block.top),
      (rect: Rect.fromLTRB(verge, block.bottom + 1.5, right, bottom), wish: block.bottom + 1.5),
    ];
  }
  final share = _signShare * width * zoom;
  void post(List<String> codes, List<({Rect rect, double wish})> regions, {required bool leftVerge}) {
    if (codes.isEmpty) return;
    var size = 0.0, region = regions.first;
    for (final x in regions) {
      final fits = _signSize(codes.length, x.rect.size, share, column: true);
      if (fits > size + .01) (size, region) = (fits, x);
    }
    final total = codes.length * (size + _signGap) - _signGap;
    final top = math.max(region.rect.top, math.min(region.wish, region.rect.bottom - total));
    final x = leftVerge ? region.rect.right - size : region.rect.left;
    for (final (i, code) in codes.indexed) {
      g.signs.add((code: code, rect: Rect.fromLTWH(x, top + i * (size + _signGap), size, size)));
    }
  }

  bool onLeft(Arm arm) => arm == Arm.n || arm == Arm.w;
  post(
    [
      for (final x in s.signs)
        if (!onLeft(x.arm)) x.code,
    ],
    regions,
    leftVerge: false,
  );
  final leftTop = hasZebra ? r.crossingY + 6 : 2.0;
  post(
    [
      for (final x in s.signs)
        if (onLeft(x.arm)) x.code,
    ],
    [(rect: Rect.fromLTRB(1.5, leftTop, r.left - 1.5, bottom), wish: hasZebra ? leftTop : 14.0)],
    leftVerge: true,
  );
  return g;
}
