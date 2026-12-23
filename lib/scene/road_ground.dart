part of 'ground_painter.dart';

class _Road {
  _Road(this.canvas, this.g, this.r) : s = g.scene, h = g.size.height;

  final Canvas canvas;
  final SceneGeometry g;
  final RoadLayout r;
  final Scene s;
  final double h;

  bool get _oneWay => s.oncomingLanes == 0;

  /// The road itself narrows, instead of a hatched area next to the oncoming lane.
  bool get _leftEdgeMoves => r.ends == RoadSide.links && _oneWay;

  void paint() {
    if (s.yard) {
      _bushes(r.left - 12, r.right + 12);
      _bricks(canvas, Path()..addRect(Rect.fromLTRB(r.left - 9, 0, r.right + 9, h)));
      return;
    }
    _bushes(r.otherCarriageway == null ? r.left - 4 : 0, (s.exit ? g.size.width : r.right) + 4);
    _median();
    _surface();
    if (s.cycleLane || s.suggestionLane) _cycleLanes();
    if (_oneWay && r.otherCarriageway == null) _directionArrows();
    if (r.ends != null) _endingLane();
    _lines();
    _markings();
  }

  void _bushes(double left, double right) {
    for (final (x, y) in [(5.0, .16), (6.5, .74), (94.0, .62), (95.0, .93)]) {
      final c = Offset(x, y * h);
      if (x > left && x < right) continue;
      final taken = [...g.signs.map((sign) => sign.rect), ...g.lights.map((l) => l.rect)];
      if (!taken.any((t) => t.inflate(4).contains(c))) _bush(canvas, c, 3.6);
    }
  }

  /// Guardrail and the opposite carriageway: this is what tells a motorway from a two-way road.
  void _median() {
    final other = r.otherCarriageway;
    if (other == null) return;
    canvas
      ..drawRect(Rect.fromLTRB(0, 0, other + .8, h), _fill(kerb))
      ..drawRect(Rect.fromLTRB(0, 0, other, h), _fill(asphalt))
      ..drawLine(Offset(other - 1.4, 0), Offset(other - 1.4, h), _stroke(Colors.white, 1.1));
    final rail = other + (r.left - other) / 2;
    canvas.drawLine(Offset(rail, 0), Offset(rail, h), _stroke(steel, 1.3));
    for (var y = 3.0; y < h; y += 7) {
      canvas.drawRect(Rect.fromCenter(center: Offset(rail, y), width: 2.4, height: 1.1), _fill(steel));
    }
    canvas.drawLine(Offset(rail - .2, 0), Offset(rail - .2, h), _stroke(kerb, .4));
  }

  /// A line along the road at [x], from below; it follows the edge where a lane ends.
  List<Offset> _along(double x, {bool left = false}) {
    final moves = left ? _leftEdgeMoves : r.ends == RoadSide.rechts;
    if (!moves) return [Offset(x, h), Offset(x, 0)];
    final end = x + (left ? r.laneWidth : -r.laneWidth);
    return [Offset(x, h), Offset(x, RoadLayout.taperFrom), Offset(end, RoadLayout.taperTo), Offset(end, 0)];
  }

  List<Offset> _besideExit(double lat) {
    final line = r.exitLine;
    return [
      for (var i = 0; i < line.length; i++)
        () {
          final v = line[math.min(i + 1, line.length - 1)] - line[math.max(i - 1, 0)];
          return line[i] + Offset(-v.dy, v.dx) / v.distance * lat;
        }(),
    ];
  }

  void _polyline(List<Offset> points, Paint paint) => canvas.drawPath(Path()..addPolygon(points, false), paint);

  void _surface() {
    final road = Path()..addPolygon([..._along(r.left, left: true), ..._along(r.right).reversed], true);
    final surfaces = [
      road,
      if (s.exit)
        Path()..addPolygon([
          Offset(r.rightLanes, h),
          Offset(r.right, h),
          ..._besideExit(-r.laneWidth / 2),
          ..._besideExit(r.laneWidth / 2).reversed,
        ], true),
    ];
    for (final p in surfaces) {
      canvas.drawPath(p, _stroke(kerb, 1.6)..strokeJoin = StrokeJoin.round);
    }
    for (final p in surfaces) {
      canvas.drawPath(p, _fill(asphalt));
    }
    if (s.exit) _exit();
  }

  void _exit() {
    final edge = _besideExit(-r.laneWidth / 2);
    // The hatched nose between road and exit.
    final nose = [
      for (final p in edge)
        if (p.dy <= RoadLayout.exitBend && p.dx < r.rightLanes + 9) p,
    ];
    final top = nose.last.dy;
    final area = Path()..addPolygon([...nose, Offset(r.rightLanes, top)], true);
    canvas
      ..save()
      ..clipPath(area)
      ..drawPaint(_fill(asphalt));
    for (var y = top - 6; y < RoadLayout.exitBend; y += 4.2) {
      canvas.drawLine(Offset(r.rightLanes, y + 7), Offset(r.rightLanes + 12, y - 1), _stroke(Colors.white, 1.3));
    }
    canvas.restore();
    _polyline(edge.where((p) => p.dy <= RoadLayout.exitBend).toList(), _stroke(Colors.white, _line));
    _polyline([
      for (final p in _besideExit(r.laneWidth / 2 - 1))
        if (p.dy < 66) p,
    ], _stroke(Colors.white, _line));
    _dashed(
      canvas,
      Offset(r.rightLanes, 78),
      Offset(r.rightLanes, RoadLayout.exitBend),
      _stroke(Colors.white, 1.6),
      dash: 2.6,
      gap: 2.6,
    );
  }

  bool _free(Rect area) =>
      !g.actors.any((a) => a.bounds.inflate(1).overlaps(area) || a.route.any(area.inflate(.8).contains));

  void _cycleLanes() {
    canvas.drawRect(Rect.fromLTRB(r.rightLanes, 0, r.rightLanes + r.cycleWidth, h), _fill(cycleRed));
    if (!_oneWay) canvas.drawRect(Rect.fromLTRB(r.leftLanes - r.cycleWidth, 0, r.leftLanes, h), _fill(cycleRed));
    if (!s.cycleLane) return;
    final symbol = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.pedal_bike.codePoint),
        style: TextStyle(fontFamily: Icons.pedal_bike.fontFamily, fontSize: r.cycleWidth, color: Colors.white),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    for (final (x, turned) in [
      (r.rightLanes + r.cycleWidth / 2, false),
      if (!_oneWay) (r.leftLanes - r.cycleWidth / 2, true),
    ]) {
      for (final y in const [15.0, 43.0, 71.0]) {
        final c = Offset(x, y);
        if (!_free(Rect.fromCircle(center: c, radius: r.cycleWidth / 2))) continue;
        canvas
          ..save()
          ..translate(c.dx, c.dy)
          ..rotate(turned ? math.pi : 0);
        symbol.paint(canvas, Offset(-symbol.width / 2, -symbol.height / 2));
        canvas.restore();
      }
    }
    symbol.dispose();
  }

  void _arrow(Offset c, {double aside = 0}) {
    final bend = c + Offset(0, aside == 0 ? -1.4 : .6);
    final tip = c + (aside == 0 ? const Offset(0, -5.2) : Offset(aside * 4.2, -4.6));
    final v = (tip - bend) / (tip - bend).distance, side = Offset(-v.dy, v.dx);
    final neck = tip - v * 3.6;
    canvas
      ..drawPath(
        Path()..addPolygon([c + const Offset(0, 5), bend, neck + v * .2], false),
        _stroke(Colors.white, .95)..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(Path()..addPolygon([tip, neck + side * 1.6, neck - side * 1.6], true), _fill(Colors.white));
  }

  /// At most [max] arrows in the lane around [x], where no vehicle or route hides them.
  void _arrows(double x, List<double> heights, int max, {double aside = 0}) => heights
      .map((y) => Offset(x, y))
      .where((c) => _free(Rect.fromCenter(center: c, width: 5, height: 11)))
      .take(max)
      .forEach((c) => _arrow(c, aside: aside));

  void _directionArrows() {
    for (var i = 0; i < s.lanes; i++) {
      final ending = r.ends == RoadSide.links ? i == 0 : r.ends == RoadSide.rechts && i == s.lanes - 1;
      if (!ending) _arrows(r.center + (i + .5) * r.laneWidth, const [76, 28, 52, 8], 2);
    }
  }

  void _endingLane() {
    final left = r.ends == RoadSide.links;
    _arrows(
      left ? r.center + r.laneWidth / 2 : r.rightLanes - r.laneWidth / 2,
      const [76, 47, 62],
      2,
      aside: left ? 1 : -1,
    );
    if (!left || _oneWay) return;
    final edge = [
      Offset(r.center, RoadLayout.taperFrom),
      Offset(r.center + r.laneWidth, RoadLayout.taperTo),
      Offset(r.center + r.laneWidth, 0),
    ];
    canvas
      ..save()
      ..clipPath(Path()..addPolygon([...edge, Offset(r.center, 0)], true));
    for (var y = -4.0; y < RoadLayout.taperFrom + 8; y += 4.6) {
      canvas.drawLine(Offset(r.center, y), Offset(r.center + r.laneWidth, y - 8), _stroke(Colors.white, 1.3));
    }
    canvas.restore();
    _polyline(edge, _stroke(Colors.white, 1));
  }

  void _vertical(double x, {bool dashed = false, double width = _line, double dash = 5, double top = 0}) {
    final paint = _stroke(Colors.white, width);
    dashed
        ? _dashed(canvas, Offset(x, h + 1), Offset(x, top), paint, dash: dash, gap: dash)
        : canvas.drawLine(Offset(x, top), Offset(x, h), paint);
  }

  void _laneLine(double x, LaneLine line, {double top = 0}) {
    const off = .95;
    switch (line) {
      case LaneLine.onderbroken:
        _vertical(x, dashed: true, top: top);
      case LaneLine.doorgetrokken:
        _vertical(x, width: 1, top: top);
      case LaneLine.dubbel:
        _vertical(x - off, top: top);
        _vertical(x + off, top: top);
      case LaneLine.linksDoorgetrokken:
        _vertical(x - off, top: top);
        _vertical(x + off, dashed: true, top: top);
      case LaneLine.rechtsDoorgetrokken:
        _vertical(x - off, dashed: true, top: top);
        _vertical(x + off, top: top);
    }
  }

  void _lines() {
    for (var i = 1; i < s.oncomingLanes; i++) {
      _vertical(r.leftLanes + i * r.laneWidth, dashed: true);
    }
    for (var i = 1; i < s.lanes; i++) {
      final gone = r.ends == RoadSide.links ? i == 1 : r.ends == RoadSide.rechts && i == s.lanes - 1;
      _laneLine(r.center + i * r.laneWidth, s.line, top: gone ? RoadLayout.taperTo + 4 : 0);
    }
    if (!_oneWay) _laneLine(r.center, s.centerLine);

    for (final (x, inward) in [(r.leftLanes, 1.0), (r.rightLanes, -1.0)]) {
      final hasStrip = inward < 0 || !_oneWay;
      if (r.cycleWidth > 0 && hasStrip) {
        _vertical(x, dashed: true, dash: 2.5);
        continue;
      }
      final edge = s.shoulder && hasStrip ? x : x + inward;
      final paint = _stroke(Colors.white, s.shoulder ? 1.1 : .7);
      if (s.exit && inward < 0) {
        canvas.drawLine(Offset(edge, h), Offset(edge, 79), paint);
        canvas.drawLine(Offset(edge, RoadLayout.exitBend), Offset(edge, 0), paint);
      } else {
        _polyline(_along(edge, left: inward > 0), paint);
      }
    }
  }

  void _markings() {
    final kinds = {for (final m in s.markings) m.kind};
    if (kinds.contains(MarkingKind.zebra)) {
      canvas.drawRect(Rect.fromLTRB(r.left, r.crossingY - 5, r.right, r.crossingY + 5), _fill(asphalt));
      final n = ((r.right - r.left) / 3.8).round();
      final pitch = (r.right - r.left) / n;
      for (var i = 0; i < n; i++) {
        final x = r.left + pitch * (i + .5);
        canvas.drawRect(
          Rect.fromCenter(center: Offset(x, r.crossingY), width: pitch * .54, height: 7),
          _fill(Colors.white),
        );
      }
    }
    final teeth = kinds.contains(MarkingKind.haaientanden);
    if (teeth) {
      final width = r.rightLanes - r.center - 1;
      final a = Offset(r.center + .5, r.stopY);
      _teeth(canvas, a, a + Offset(width, 0), const Offset(0, 2.8), (width / 2.5).round());
    }
    if (kinds.contains(MarkingKind.stopstreep) || s.lights.isNotEmpty) {
      final y = r.stopY + (teeth ? 3.8 : 0);
      canvas.drawRect(Rect.fromLTRB(r.center + .6, y, r.rightLanes - .6, y + 1.8), _fill(Colors.white));
    }
  }
}
