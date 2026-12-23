part of 'scene_geometry.dart';

/// Half the carriageway width of a junction arm; each driving direction is one lane this wide.
const double roadHalf = 13;
const double cyclePathLat = 17;
const double cyclePathHalf = 2;
const double pavementHalf = 2.5;
const double ringOuter = 25;
const double ringInner = 12;
const double _ringMid = (ringOuter + ringInner) / 2;
const double _cycleRing = 31.5;
const double _bikeLat = 11.2;

Offset _unit(Arm a) => switch (a) {
  Arm.n => const Offset(0, -1),
  Arm.o => const Offset(1, 0),
  Arm.z => const Offset(0, 1),
  Arm.w => const Offset(-1, 0),
};

/// Screen angle, clockwise from east because y points down.
double _angle(Arm a) => _unit(a).direction;

class JunctionLayout {
  JunctionLayout(Scene s)
    : roundabout = s.type == SceneType.rotonde,
      hasCycle = s.cyclePaths.isNotEmpty,
      hasPavement =
          s.yard ||
          s.driveways.isNotEmpty ||
          s.actors.any((a) => a.kind == ActorKind.voetganger) ||
          s.markings.any((m) => m.kind == MarkingKind.zebra),
      _twoLines = s.arms.any((arm) => hasMarking(s, arm, MarkingKind.haaientanden) && hasStopLine(s, arm));

  static bool hasMarking(Scene s, Arm arm, MarkingKind kind) => s.markings.any((m) => m.arm == arm && m.kind == kind);

  /// Traffic lights bring their own stop line.
  static bool hasStopLine(Scene s, Arm arm) =>
      hasMarking(s, arm, MarkingKind.stopstreep) || s.lights.any((l) => l.arm == arm);

  final bool roundabout;
  final bool hasCycle;
  final bool hasPavement;

  /// Haaientanden in front of a stop line, so everybody waits a little further back.
  final bool _twoLines;
  late final double half;

  Offset get center => Offset(half, half);
  double get pavementLat => hasCycle ? 22 : 16;

  /// Distance from the centre at which cycle path and pavement cross an arm: a radius on a
  /// roundabout, a straight line on a crossroads.
  double get cycleCross => roundabout ? _cycleRing : cyclePathLat;
  double get pavementCross => roundabout ? (hasCycle ? 37 : 29) : pavementLat;

  double get _crossEnd => hasPavement
      ? pavementCross + 3
      : hasCycle
      ? cycleCross + cyclePathHalf + .5
      : roundabout
      ? ringOuter + 1
      : roadHalf + 3;

  /// Haaientanden start at [lineNear], a stop line ends at [lineFar], measured from the centre.
  double get lineNear => _crossEnd + .8;
  double get lineFar => lineNear + (_twoLines ? 5.4 : 2.4);
  double get stop => lineFar + 1.2;

  /// [d] from the centre along [arm]; [lat] to the right as seen by traffic approaching over it.
  Offset at(Arm arm, double d, double lat) => center + _unit(arm) * d + _rightOf(-_unit(arm)) * lat;

  double crossAt(double cross, double lat) => roundabout ? math.sqrt(cross * cross - lat * lat) : cross;
}

bool _onCyclePath(Scene s, SceneActor a, Arm arm) =>
    s.cyclePaths.contains(arm) &&
    (a.kind == ActorKind.fiets ||
        a.kind == ActorKind.bromfiets && s.signs.any((x) => x.code.toUpperCase().startsWith('G12A')));

SceneGeometry _layoutJunction(Scene s, double zoom) {
  final j = JunctionLayout(s);

  double lat(SceneActor a, Arm arm) {
    if (_onCyclePath(s, a, arm)) return cyclePathLat;
    return _hugsKerb(a) ? _bikeLat : roadHalf / 2;
  }

  // Wide vehicles move towards the centre line to leave room for somebody at the kerb.
  bool sharesLane(Arm arm) =>
      s.actors.any((a) => a.from == arm && _hugsKerb(a) && !a.leftSide && !_onCyclePath(s, a, arm));

  final queue = <String, double>{};
  final placed = <SceneActor, ({double d, double lat, int nr})>{};
  final counts = <String, int>{};
  for (final a in s.actors) {
    final from = a.from;
    if (from == null) continue;
    final body = bodySize(a.kind);
    final double l;
    if (a.kind == ActorKind.voetganger) {
      l = a.leftSide ? -j.pavementLat : j.pavementLat;
    } else if (_hugsKerb(a)) {
      l = lat(a, from) * (a.leftSide ? -1 : 1);
    } else {
      l = sharesLane(from) ? 4.6 : roadHalf / 2;
    }
    final file =
        '${from.name}${a.kind == ActorKind.voetganger
            ? 'v'
            : _hugsKerb(a)
            ? 'f'
            : 'a'}${l < 0}';
    final front = queue[file] ?? j.stop;
    placed[a] = (d: front, lat: l, nr: counts.update(file, (v) => v + 1, ifAbsent: () => 0));
    queue[file] = front + body.height + 2.2;
  }

  final arrowEnd = j.stop + 9;
  var half = math.max(50.0, arrowEnd + 8);
  for (final e in placed.entries) {
    half = math.max(half, e.value.d + bodySize(e.key.kind).height + 1.5);
  }
  j.half = half;
  final g = SceneGeometry._(s, Size.square(half * 2), zoom, junction: j);

  final exits = _exitSlots(s);
  final radii = _ringRadii(s);

  for (final a in s.actors) {
    final body = bodySize(a.kind);
    final slot = exits[a]!;
    // One arrowhead further back per neighbour, so that the heads do not cover each other.
    final end = arrowEnd - slot.nr % 3 * 5.0;
    final exitLat = slot.lat ?? lat(a, a.to!);

    if (a.ring != null) {
      final r = radii[a]!;
      final halfAngle = body.height / 2 / r;
      ActorGeometry build(double theta) {
        final route = _Route(j.center + Offset.fromDirection(theta - halfAngle, r));
        _ringExit(j, route, theta - halfAngle, r, a.to!, exitLat, lat(a, a.to!), end);
        return ActorGeometry(
          actor: a,
          center: j.center + Offset.fromDirection(theta, r),
          heading: Offset(math.sin(theta), -math.cos(theta)),
          width: body.width,
          length: body.height,
          route: route.points,
        );
      }

      var theta = a.to == a.ring
          ? _angle(a.to!) + _mergeAngle(r, lat(a, a.to!)) + halfAngle + 6 * _deg
          : _angle(a.ring!);
      var car = build(theta);
      for (var i = 0; i < 40 && g.actors.any((b) => car.overlaps(b, gap: 1.5)); i++) {
        car = build(theta += 4 * _deg);
      }
      g._add(car);
      continue;
    }

    final p = placed[a]!;
    if (a.kind == ActorKind.voetganger) {
      g._add(_pedestrian(j, a, p.d, end));
      continue;
    }

    List<Offset> route(double from, double startLat, double to, double endLat) => j.roundabout
        ? _roundaboutRoute(j, a, radii[a]!, from, startLat, to, endLat)
        : _crossingRoute(j, a, from, startLat, to, endLat);

    // Shifted per place in the queue, or the arrows of followers would hide under the leader's.
    final startLat = p.lat + (_hugsKerb(a) ? 0 : const [0.0, -1.6, 1.6][p.nr % 3]);
    g._add(
      ActorGeometry(
        actor: a,
        center: j.at(a.from!, p.d + body.height / 2, p.lat),
        heading: -_unit(a.from!),
        width: body.width,
        length: body.height,
        route: route(p.d, startLat, end, exitLat),
        rails: a.kind == ActorKind.tram ? route(half, p.lat, half, exitLat) : const [],
      ),
    );
  }

  _placeRoadside(g, j);
  return g;
}

/// Spreads arrows that leave over the same arm across its lane, so every arrowhead stays visible.
/// A null lat means the actor keeps its usual place at the kerb.
Map<SceneActor, ({int nr, double? lat})> _exitSlots(Scene s) {
  final slots = <SceneActor, ({int nr, double? lat})>{for (final a in s.actors) a: (nr: 0, lat: null)};
  for (final arm in s.arms) {
    final arriving = s.actors.where((a) => a.to == arm && !a.still).toList();
    final kerb = arriving.where((a) => _hugsKerb(a) || a.kind == ActorKind.voetganger);
    for (final (i, a) in kerb.indexed) {
      slots[a] = (nr: i, lat: null);
    }
    // Right-turners nearest the kerb, so arrows do not cross each other on the way out.
    int rank(SceneActor a) => (arm.index - (a.from ?? a.ring!).index + 4) % 4;
    final lane = arriving.where((a) => !kerb.contains(a)).toList()..sort((a, b) => rank(a).compareTo(rank(b)));
    final tram = lane.where((a) => a.kind == ActorKind.tram).firstOrNull;
    if (tram != null) {
      // Its arrow has to stay on the rails, in the middle of the lane.
      lane
        ..remove(tram)
        ..insert(math.min(1, lane.length), tram);
    }
    final crowded = kerb.any((a) => _hugsKerb(a) && !_onCyclePath(s, a, arm));
    final middle = crowded && tram == null ? 5.2 : roadHalf / 2;
    final gap = lane.length == 2 && tram == null ? 5.4 : 4.0;
    for (final (i, a) in lane.indexed) {
      final offset = tram != null ? i - lane.indexOf(tram) : i - (lane.length - 1) / 2;
      slots[a] = (nr: i, lat: middle + (offset * gap).clamp(-4.2, 4.2));
    }
  }
  return slots;
}

List<Offset> _crossingRoute(JunctionLayout j, SceneActor a, double from, double startLat, double to, double endLat) {
  final arm = a.from!, dest = a.to!;
  final route = _Route(j.at(arm, from, startLat));
  final turnsLeft = dest.index == (arm.index + 1) % 4;
  // Somebody on the wrong side only stays there while that needs no extra crossing.
  final exit = startLat < 0 && (dest == arm.opposite || turnsLeft) ? endLat : -endLat;
  final target = j.at(dest, to, exit);
  if (dest == arm) {
    route
      ..line(j.at(arm, 6, startLat))
      ..cubic(j.at(arm, -6, startLat), j.at(arm, -6, exit), j.at(arm, 6, exit))
      ..line(target);
  } else if (dest == arm.opposite) {
    route.line(j.at(arm, roadHalf, startLat));
    route.merge(-_unit(arm), j.at(dest, roadHalf, exit), _unit(dest));
    route.line(target);
  } else {
    final bend = j.center + _rightOf(-_unit(arm)) * startLat + _rightOf(-_unit(dest)) * exit;
    // Two cars turning left from opposite sides pass in front of each other, so they cut the corner.
    final cuts = turnsLeft && !_hugsKerb(a);
    route
      ..corner(bend, target, cuts ? 24 : (turnsLeft ? 13 : 8), handle: cuts ? .3 : .56)
      ..line(target);
  }
  return route.points;
}

/// Everybody on the ring gets a path of their own, or their arrows would hide each other.
/// Who stays on the roundabout longest takes the inside.
Map<SceneActor, double> _ringRadii(Scene s) {
  final radii = <SceneActor, double>{};
  if (s.type != SceneType.rotonde) return radii;
  final cars = <SceneActor>[];
  for (final a in s.actors) {
    if (a.kind == ActorKind.voetganger) continue;
    if (_onCyclePath(s, a, a.ring ?? a.from!)) {
      radii[a] = _cycleRing;
    } else if (_hugsKerb(a)) {
      radii[a] = 22.3;
    } else {
      cars.add(a);
    }
  }
  int travel(SceneActor a) {
    final steps = ((a.ring ?? a.from!).index - a.to!.index + 4) % 4;
    return steps == 0 && a.ring == null ? 4 : steps;
  }

  final order = [...cars]..sort((a, b) => travel(b).compareTo(travel(a)));
  final spread = math.min(5.4, 4.0 * (cars.length - 1));
  final outside = radii.values.contains(22.3) ? math.min(spread / 2, .6) : spread / 2;
  for (final (i, a) in order.indexed) {
    var r = _ringMid + outside - (order.length < 2 ? 0 : spread * (1 - i / (order.length - 1)));
    if (a.ring != null) {
      // Keep the whole body between the island and the outer kerb.
      final body = bodySize(a.kind);
      final widest = math.sqrt(math.pow(ringOuter - .2, 2) - math.pow(body.height / 2, 2)) - body.width / 2;
      r = r.clamp(math.min(ringInner + .3 + body.width / 2, widest), widest);
    }
    radii[a] = r;
  }
  return radii;
}

/// Angle between an arm's axis and the point where its lane joins the ring.
/// Must stay under 45°, or a right turn would leave before it entered.
double _mergeAngle(double r, double lat) => math.min(44 * _deg, math.asin(math.min(1, lat / r)) + 19 * _deg);

void _ringExit(
  JunctionLayout j,
  _Route route,
  double theta,
  double r,
  Arm to,
  double exitLat,
  double lane,
  double end,
) {
  var leave = _angle(to) + _mergeAngle(r, lane);
  while (leave > theta + .01) {
    leave -= 2 * math.pi;
  }
  while (leave < theta - 2 * math.pi) {
    leave += 2 * math.pi;
  }
  route.arc(j.center, r, theta, leave);
  route.merge(Offset(math.sin(leave), -math.cos(leave)), j.at(to, j.lineNear, -exitLat), _unit(to));
  route.line(j.at(to, math.max(end, j.lineNear + 3), -exitLat));
}

List<Offset> _roundaboutRoute(
  JunctionLayout j,
  SceneActor a,
  double r,
  double from,
  double startLat,
  double to,
  double exitLat,
) {
  final arm = a.from!, dest = a.to!;
  final route = _Route(j.at(arm, from, startLat));
  if (startLat < 0) {
    final enter = _angle(arm) + _mergeAngle(r, -startLat);
    var leave = _angle(dest) - _mergeAngle(r, exitLat);
    while (leave < enter - .01) {
      leave += 2 * math.pi;
    }
    route
      ..line(j.at(arm, j.lineNear, startLat))
      ..merge(-_unit(arm), j.center + Offset.fromDirection(enter, r), Offset(-math.sin(enter), math.cos(enter)))
      ..arc(j.center, r, enter, leave)
      ..merge(Offset(-math.sin(leave), math.cos(leave)), j.at(dest, j.lineNear, exitLat), _unit(dest))
      ..line(j.at(dest, to, exitLat));
    return route.points;
  }
  final enter = _angle(arm) - _mergeAngle(r, startLat);
  route
    ..line(j.at(arm, j.lineNear, startLat))
    ..merge(-_unit(arm), j.center + Offset.fromDirection(enter, r), Offset(math.sin(enter), -math.cos(enter)));
  _ringExit(j, route, enter, r, dest, exitLat, exitLat, to);
  return route.points;
}

/// The four pavement corners are numbered after the arm they lie to the right of, as seen by
/// traffic approaching over it. Going from corner i to i+1 crosses arm i.
ActorGeometry _pedestrian(JunctionLayout j, SceneActor a, double d, double end) {
  final from = a.from!, to = a.to!;
  final lat = j.pavementLat, side = a.leftSide ? -1 : 1;
  final body = bodySize(ActorKind.voetganger);
  ActorGeometry build(Offset center, List<Offset> route) {
    final v = route[1] - route[0];
    return ActorGeometry(
      actor: a,
      center: center,
      heading: v / v.distance,
      width: body.width,
      length: body.height,
      route: route,
    );
  }

  if (from == to) {
    final cross = j.crossAt(j.pavementCross, 0);
    return build(j.at(from, cross, side * (lat + body.height / 2)), [
      j.at(from, cross, side * lat),
      j.at(from, cross, -side * (lat + 3)),
    ]);
  }

  final start = from.index + (a.leftSide ? 1 : 0);
  var step = 9, endSide = 1;
  for (final (corner, s) in [(to.index, 1), (to.index + 1, -1)]) {
    final diff = (corner - start + 5) % 4 - 1;
    if (diff.abs() < step.abs()) (step, endSide) = (diff, s);
  }
  final target = j.at(to, end, endSide * lat);
  final route = _Route(j.at(from, d, side * lat));
  if (j.roundabout) {
    final r = j.pavementCross;
    final offset = math.asin(lat / r);
    final enter = _angle(from) - side * offset;
    var leave = _angle(to) - endSide * offset;
    // Corner numbers rise clockwise on screen, as do angles.
    while (leave < enter - .01) {
      leave += 2 * math.pi;
    }
    if (step < 0 || step == 0 && side == 1) leave -= 2 * math.pi;
    route
      ..line(j.center + Offset.fromDirection(enter, r))
      ..arc(j.center, r, enter, leave);
  } else {
    Offset corner(int i) => j.at(Arm.values[i % 4], lat, lat);
    final stops = [for (var i = 0; i <= step.abs(); i++) corner(start + i * step.sign), target];
    for (var i = 0; i < stops.length - 1; i++) {
      route.corner(stops[i], stops[i + 1], 3);
    }
  }
  route.line(target);
  return build(j.at(from, d + body.height / 2, side * lat), route.points);
}

/// Lights at the stop line, signs next to or behind them: whichever keeps the signs largest.
void _placeRoadside(SceneGeometry g, JunctionLayout j) {
  final s = g.scene;
  final base =
      1.5 +
      (j.hasPavement
          ? j.pavementLat + pavementHalf
          : j.hasCycle
          ? cyclePathLat + cyclePathHalf
          : roadHalf);
  final limit = j.half - 1.5;
  for (final arm in s.arms) {
    // North/south arms: the distance from the centre runs along y. East/west arms: along x.
    final vertical = arm == Arm.n || arm == Arm.z;
    Rect place(double d, double lat, double alongSize, double latSize) =>
        Rect.fromPoints(j.at(arm, d, lat), j.at(arm, d + alongSize, lat + latSize));

    var regions = [(from: j.lineNear, wish: j.stop + 2, lat: base)];
    final lights = _sortedLights(s, (a) => a == arm);
    if (lights.isNotEmpty) {
      final row = _lightRow(lights.length, g.uiScale, room: limit - (vertical ? base : j.lineNear));
      final along = vertical ? row.size.height : row.size.width, lat = vertical ? row.size.width : row.size.height;
      final block = place(j.lineNear, base, along, lat);
      for (final (i, l) in lights.indexed) {
        g.lights.add((color: l.color, arrow: l.arrow, rect: row.rects[i].shift(block.topLeft)));
      }
      final beyond = j.lineNear + along + 1.5;
      regions = [
        if (vertical) (from: j.lineNear, wish: j.stop + 2, lat: base + lat + 1.5),
        (from: beyond, wish: beyond, lat: base),
        if (!vertical) (from: j.lineNear, wish: j.stop + 2, lat: base + lat + 1.5),
      ];
    }

    final codes = [for (final x in s.signs.where((x) => x.arm == arm)) x.code];
    if (codes.isEmpty) continue;
    final share = _signShare * g.size.width * g.zoom;
    var size = 0.0, column = true, region = regions.first;
    for (final r in regions) {
      final along = limit - r.from, across = limit - r.lat;
      final room = vertical ? Size(across, along) : Size(along, across);
      // A column reads like signs on one post; side by side only where that would make them too small.
      for (final c in [true, false]) {
        final fits = _signSize(codes.length, room, share, column: c);
        if (fits > size + .01) (size, column, region) = (fits, c, r);
      }
    }
    final total = size * codes.length + _signGap * (codes.length - 1);
    final along = column == vertical ? total : size, across = column == vertical ? size : total;
    final block = place(math.max(region.from, math.min(region.wish, limit - along)), region.lat, along, across);
    for (final (i, code) in codes.indexed) {
      final shift = i * (size + _signGap);
      g.signs.add((
        code: code,
        rect: Rect.fromLTWH(block.left + (column ? 0 : shift), block.top + (column ? shift : 0), size, size),
      ));
    }
  }
}
