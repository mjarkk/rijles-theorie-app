part of 'ground_painter.dart';

class _Junction {
  _Junction(this.canvas, this.g, this.j) : scene = g.scene, roads = g.scene.arms.difference(g.scene.driveways);

  final Canvas canvas;
  final SceneGeometry g;
  final JunctionLayout j;
  final Scene scene;

  /// Everything but the driveways.
  final Set<Arm> roads;

  Rect box(Arm arm, double d0, double d1, double lat0, double lat1) =>
      Rect.fromPoints(j.at(arm, d0, lat0), j.at(arm, d1, lat1));

  void paint() {
    _bushes();
    if (scene.yard) {
      final half = j.pavementLat + pavementHalf;
      final area = Path()..addRect(Rect.fromCircle(center: j.center, radius: half));
      for (final arm in scene.arms) {
        area.addRect(box(arm, half - 1, j.half, -half, half));
      }
      _bricks(canvas, area);
      return;
    }
    scene.driveways.forEach(_driveway);
    if (j.hasPavement) _pavement();
    if (j.hasCycle) _cyclePaths();
    scene.driveways.forEach(_ramp);
    _carriageway(roadHalf + .7, kerb, const Color(0xFFD8B97C));
    _carriageway(roadHalf, asphalt, sand);
    if (j.roundabout) _island();
    for (final arm in scene.unpaved.difference(scene.driveways)) {
      _tracks(arm, _sandFrom + .5);
    }
    if (j.hasCycle) _cycleCrossings();
    for (final arm in roads.difference(scene.unpaved)) {
      _laneMarkings(arm);
    }
  }

  void _bushes() {
    final far = j.half - 7;
    for (final arm in Arm.values) {
      final c = j.at(arm, far, far);
      final free = ![
        ...g.signs.map((s) => s.rect),
        ...g.lights.map((l) => l.rect),
      ].any((r) => r.inflate(6).contains(c));
      if (free) {
        _bush(canvas, c, 4.6);
        _bush(canvas, c + const Offset(-1.5, 6), 2.6);
      }
    }
  }

  void _band(double lat0, double lat1, Color color, Iterable<Arm> arms, double from) {
    for (final arm in arms) {
      canvas.drawRect(box(arm, from, j.half, lat0, lat1), _fill(color));
      canvas.drawRect(box(arm, from, j.half, -lat1, -lat0), _fill(color));
    }
  }

  void _pavement() {
    final outer = j.pavementLat + pavementHalf;
    final paved = roads.difference(scene.unpaved);
    if (j.roundabout) {
      canvas.drawCircle(j.center, j.pavementCross, _stroke(pavement, pavementHalf * 2));
      _band(roadHalf, outer, pavement, paved, j.pavementCross - 3);
    } else {
      final square = Rect.fromCircle(center: j.center, radius: outer);
      canvas.drawRRect(RRect.fromRectAndRadius(square, const Radius.circular(3)), _fill(pavement));
      _band(roadHalf, outer, pavement, paved, roadHalf);
    }
  }

  void _cyclePaths() {
    const inner = cyclePathLat - cyclePathHalf, outer = cyclePathLat + cyclePathHalf;
    if (j.roundabout) {
      canvas.drawCircle(j.center, j.cycleCross, _stroke(cycleRed, cyclePathHalf * 2));
      _band(inner, outer, cycleRed, scene.cyclePaths, j.crossAt(j.cycleCross, cyclePathLat));
      return;
    }
    if (j.hasPavement) canvas.drawRect(Rect.fromCircle(center: j.center, radius: inner), _fill(grass));
    _band(roadHalf, inner, grass, scene.cyclePaths, roadHalf);
    _band(inner, outer, cycleRed, scene.cyclePaths, inner);
    for (final side in Arm.values) {
      if (_cyclistsCross(side)) canvas.drawRect(box(side, inner, outer, -outer, outer), _fill(cycleRed));
    }
  }

  bool _cyclistsCross(Arm side) => scene.cyclePaths.any((c) => c != side && c != side.opposite);

  static const double _drivewayHalf = roadHalf - 1.5;

  void _driveway(Arm arm) {
    final sandy = scene.unpaved.contains(arm);
    canvas.drawRect(box(arm, roadHalf, j.half, -_drivewayHalf, _drivewayHalf), _fill(sandy ? sand : drivewayGrey));
    final from = j.pavementLat + pavementHalf;
    if (sandy) return _tracks(arm, from);
    for (var d = from; d < j.half; d += 3.2) {
      canvas.drawLine(j.at(arm, d, -_drivewayHalf), j.at(arm, d, _drivewayHalf), _stroke(drivewayJoint, .3));
    }
  }

  /// The pavement carries on across an uitrit; only a row of sloping blocks leads up to it.
  void _ramp(Arm arm) {
    final to = j.hasCycle ? cyclePathLat - cyclePathHalf : roadHalf + 2.4;
    canvas.drawRect(box(arm, roadHalf, to, -_drivewayHalf, _drivewayHalf), _fill(rampLight));
    const blocks = 8, pitch = _drivewayHalf * 2 / blocks;
    for (var i = 0; i < blocks; i++) {
      final lat = -_drivewayHalf + pitch * i;
      canvas.drawPath(
        Path()..addPolygon([
          j.at(arm, roadHalf + .7, lat + .25),
          j.at(arm, roadHalf + .7, lat + pitch - .25),
          j.at(arm, to, lat + pitch / 2),
        ], true),
        _fill(rampDark),
      );
    }
    // Tile joints across the mouth show that the pavement runs on.
    final p0 = j.pavementLat - pavementHalf, p1 = j.pavementLat + pavementHalf;
    for (var lat = -_drivewayHalf; lat <= _drivewayHalf + .1; lat += pitch) {
      canvas.drawLine(j.at(arm, math.max(to, p0), lat), j.at(arm, p1, lat), _stroke(kerb, .35));
    }
  }

  void _cycleCrossings() {
    const inner = cyclePathLat - cyclePathHalf, outer = cyclePathLat + cyclePathHalf;
    for (final arm in roads) {
      if (j.roundabout) {
        final half = math.asin(roadHalf / j.cycleCross);
        final mid = (j.at(arm, 1, 0) - j.center).direction;
        final ring = Rect.fromCircle(center: j.center, radius: j.cycleCross);
        canvas.drawArc(ring, mid - half, half * 2, false, _stroke(cycleRed, cyclePathHalf * 2));
        for (final r in [j.cycleCross - cyclePathHalf, j.cycleCross + cyclePathHalf]) {
          final rect = Rect.fromCircle(center: j.center, radius: r);
          for (var a = -half; a < half; a += half / 4) {
            canvas.drawArc(rect, mid + a, half / 8, false, _stroke(Colors.white, .7));
          }
        }
      } else if (_cyclistsCross(arm)) {
        canvas.drawRect(box(arm, inner, outer, -roadHalf, roadHalf), _fill(cycleRed));
        for (final d in [inner, outer]) {
          _dashed(
            canvas,
            j.at(arm, d, -roadHalf),
            j.at(arm, d, roadHalf),
            _stroke(Colors.white, .7),
            dash: 1.6,
            gap: 1.6,
          );
        }
      }
    }
  }

  void _carriageway(double half, Color paved, Color unpaved) {
    final grow = half - roadHalf;
    final allSand = roads.difference(scene.unpaved).isEmpty;
    for (final arm in roads) {
      canvas.drawRect(box(arm, 0, j.half, -half, half), _fill(allSand ? unpaved : paved));
    }
    if (j.roundabout) {
      canvas.drawCircle(j.center, ringOuter + grow, _fill(paved));
    } else {
      canvas.drawRect(Rect.fromCircle(center: j.center, radius: half), _fill(allSand ? unpaved : paved));
      _cornerFillets(half, _cornerRadius - grow, allSand ? unpaved : paved);
    }
    for (final arm in scene.unpaved.difference(scene.driveways)) {
      canvas.drawRect(box(arm, _sandFrom, j.half, -half, half), _fill(unpaved));
    }
  }

  double get _cornerRadius => j.hasCycle
      ? 1.6
      : j.hasPavement
      ? 3
      : 5;

  /// The side road only turns to sand past the rounded corners, which stay paved.
  double get _sandFrom => j.roundabout ? ringOuter + .5 : roadHalf + _cornerRadius;

  void _cornerFillets(double half, double r, Color color) {
    for (final arm in roads) {
      final neighbour = Arm.values[(arm.index + 3) % 4];
      if (!roads.contains(neighbour)) continue;
      final path = Path()
        ..addPolygon([
          j.at(arm, half - 1, half - 1),
          j.at(arm, half + r, half - 1),
          j.at(arm, half + r, half),
          j.at(arm, half, half),
          j.at(arm, half, half + r),
          j.at(arm, half - 1, half + r),
        ], true)
        ..moveTo(j.at(arm, half, half).dx, j.at(arm, half, half).dy)
        ..lineTo(j.at(arm, half + r, half).dx, j.at(arm, half + r, half).dy)
        ..arcToPoint(j.at(arm, half, half + r), radius: Radius.circular(r))
        ..close();
      canvas.drawPath(path, _fill(color));
    }
  }

  void _island() {
    canvas.drawCircle(j.center, ringInner, _fill(kerb));
    canvas.drawCircle(j.center, ringInner - .9, _fill(grass));
    _bush(canvas, j.center, 5);
    _bush(canvas, j.center + const Offset(5, 3.5), 2.6);
  }

  void _tracks(Arm arm, double from) {
    for (final lat in [-8.8, -4.4, 4.4, 8.8]) {
      canvas.drawLine(j.at(arm, from, lat), j.at(arm, j.half, lat), _stroke(sandDark.withValues(alpha: .55), 1.5));
    }
    final random = math.Random(arm.index);
    for (var i = 0; i < 26; i++) {
      final d = from + random.nextDouble() * (j.half - from);
      canvas.drawCircle(j.at(arm, d, random.nextDouble() * 22 - 11), .35 + random.nextDouble() * .35, _fill(sandDark));
    }
  }

  /// A road that only meets driveways here is no junction, so its centre line runs on.
  bool _runsOn(Arm arm) => roads.contains(arm.opposite) && !scene.unpaved.contains(arm.opposite) && roads.length == 2;

  void _laneMarkings(Arm arm) {
    bool has(MarkingKind kind) => JunctionLayout.hasMarking(scene, arm, kind);
    final start = j.lineNear;
    if (_runsOn(arm)) {
      _dashed(canvas, j.at(arm, 1.5, 0), j.at(arm, j.half, 0), _stroke(Colors.white, _line));
    } else {
      canvas.drawLine(j.at(arm, start, 0), j.at(arm, start + 8, 0), _stroke(Colors.white, _line));
      _dashed(canvas, j.at(arm, start + 11, 0), j.at(arm, j.half, 0), _stroke(Colors.white, _line));
    }

    if (has(MarkingKind.zebra)) {
      const stripes = 7, pitch = roadHalf * 2 / stripes;
      for (var i = 0; i < stripes; i++) {
        final lat = -roadHalf + pitch * (i + .5);
        final d = j.crossAt(j.pavementCross, lat);
        canvas.drawRect(box(arm, d - 2.6, d + 2.6, lat - pitch * .27, lat + pitch * .27), _fill(Colors.white));
      }
    }
    if (has(MarkingKind.haaientanden)) {
      final a = j.at(arm, j.lineNear, .8);
      _teeth(canvas, a, j.at(arm, j.lineNear, roadHalf - .2), j.at(arm, j.lineNear + 2.7, .8) - a, 5);
    }
    if (JunctionLayout.hasStopLine(scene, arm)) {
      canvas.drawRect(box(arm, j.lineFar - 1.8, j.lineFar, .4, roadHalf - .4), _fill(Colors.white));
    }
  }
}
