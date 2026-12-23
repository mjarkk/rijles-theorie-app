import 'dart:math';
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../models/scene.dart';
import '../scene/actor_painter.dart';
import '../scene/scene_colors.dart' as scene;
import '../scene/scene_geometry.dart';

const roadWidth = 48.0;

/// Painted past both edges, or a seam shows where two stretches meet on a
/// fraction of a pixel.
const _overlap = 2.0;

/// The world of the traffic pictures, by day and by night.
class LandscapeColors {
  const LandscapeColors._({
    required this.grass,
    required this.leaf,
    required this.leafLight,
    required this.road,
    required this.kerb,
    required this.line,
    required this.water,
    required this.bank,
    required this.roof,
    required this.wall,
    required this.night,
  });

  final Color grass, leaf, leafLight, road, kerb, line, water, bank, roof, wall;
  final bool night;

  static const day = LandscapeColors._(
    grass: scene.grass,
    leaf: scene.grassDark,
    leafLight: Color(0xFFA5D28B),
    road: scene.asphalt,
    kerb: scene.kerb,
    line: Colors.white,
    water: Color(0xFF8CC6E4),
    bank: Color(0xFF9DCB84),
    roof: Color(0xFFC46A4E),
    wall: Color(0xFFF3EDE2),
    night: false,
  );

  static const dark = LandscapeColors._(
    grass: Color(0xFF1D2C22),
    leaf: Color(0xFF2B4433),
    leafLight: Color(0xFF365641),
    road: Color(0xFF434B54),
    kerb: Color(0xFF66707A),
    line: Color(0xFFC9D0D4),
    water: Color(0xFF1B3D55),
    bank: Color(0xFF263B2C),
    roof: Color(0xFF6B3E33),
    wall: Color(0xFF55534D),
    night: true,
  );

  static LandscapeColors of(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? dark : day;
}

/// A road that comes in at the top, bends past every stop and leaves at the
/// bottom, so that stretches placed under each other join up.
class RoadPath {
  RoadPath({required double x, required double straight, required List<Offset> stops, required double height}) {
    path
      ..moveTo(x, -_overlap)
      ..lineTo(x, straight);
    var from = Offset(x, straight);
    var length = straight + _overlap;
    for (final (i, to) in [...stops, Offset(x, height)].indexed) {
      final midY = (from.dy + to.dy) / 2;
      final bend = Path()
        ..moveTo(from.dx, from.dy)
        ..cubicTo(from.dx, midY, to.dx, midY, to.dx, to.dy);
      path.cubicTo(from.dx, midY, to.dx, midY, to.dx, to.dy);
      length += bend.computeMetrics().fold(0, (sum, m) => sum + m.length);
      if (i < stops.length) stopAt.add(length);
      from = to;
    }
    path.lineTo(x, height + _overlap);
    metric = path.computeMetrics().first;
  }

  final path = Path();
  late final PathMetric metric;

  /// Distance along the road of every stop.
  final List<double> stopAt = [];

  double get length => metric.length;

  ({Offset position, double angle}) at(double distance) {
    final t = metric.getTangentForOffset(distance.clamp(0, length))!;
    return (position: t.position, angle: atan2(t.vector.dy, t.vector.dx));
  }
}

enum Scenery { village, bulbs, polder, forest }

class LandscapePainter extends CustomPainter {
  LandscapePainter({
    required this.road,
    required this.colors,
    required this.seed,
    this.scenery = Scenery.forest,
    this.keepClear = const [],
    this.ditchAt,
    this.finishAt,
  });

  final RoadPath road;
  final LandscapeColors colors;
  final int seed;
  final Scenery scenery;

  /// Covered by labels and markers; scenery there would only peek out from under them.
  final List<Rect> keepClear;

  /// Height at which water crosses under the road.
  final double? ditchAt;

  /// Distance along the road of the chequered line.
  final double? finishAt;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height + _overlap), _fill(colors.grass));
    if (ditchAt case final y?) {
      canvas.drawRect(Rect.fromLTWH(0, y - 13, size.width, 26), _fill(colors.bank));
      canvas.drawRect(Rect.fromLTWH(0, y - 9, size.width, 18), _fill(colors.water));
    }
    _scatter(canvas, size);
    // A little shorter than the asphalt, which then covers its ends.
    canvas.drawPath(road.metric.extractPath(1, road.length - 1), _stroke(colors.kerb, roadWidth + 6));
    canvas.drawPath(road.path, _stroke(colors.road, roadWidth));
    final dash = _stroke(colors.line, 3);
    for (var d = 6.0; d < road.length; d += 26) {
      canvas.drawPath(road.metric.extractPath(d, d + 13), dash);
    }
    if (finishAt case final d?) _finishLine(canvas, d);
  }

  void _finishLine(Canvas canvas, double distance) {
    final at = road.at(distance);
    canvas
      ..save()
      ..translate(at.position.dx, at.position.dy)
      ..rotate(at.angle);
    const cells = 8, side = roadWidth / cells;
    canvas.drawRect(const Rect.fromLTWH(-side * 1.5, -roadWidth / 2, side * 3, roadWidth), _fill(Colors.white));
    for (var row = 0; row < 3; row++) {
      for (var i = row % 2; i < cells; i += 2) {
        canvas.drawRect(
          Rect.fromLTWH(-side * 1.5 + row * side, -roadWidth / 2 + i * side, side, side),
          _fill(scene.ink),
        );
      }
    }
    canvas.restore();
  }

  void _scatter(Canvas canvas, Size size) {
    final random = Random(seed);
    final roadPoints = [for (var d = 0.0; d < road.length; d += 14) road.at(d).position];
    final placed = <(Offset, double)>[];
    bool free(Offset c, double r) {
      if (ditchAt case final y? when (c.dy - y).abs() < r + 14) return false;
      if (c.dy < r || c.dy > size.height - r) return false;
      if (keepClear.any((rect) => rect.inflate(r * .7).contains(c))) return false;
      if (roadPoints.any((p) => (p - c).distance < r + roadWidth / 2 + 7)) return false;
      return placed.every((o) => (o.$1 - c).distance > o.$2 + r + 5);
    }

    void fill(double cell, double chance, double radius, void Function(Offset c) draw) {
      for (var y = cell / 2; y < size.height; y += cell) {
        for (var x = cell / 2; x < size.width; x += cell) {
          final c = Offset(x + (random.nextDouble() - .5) * cell * .7, y + (random.nextDouble() - .5) * cell * .7);
          if (random.nextDouble() > chance || !free(c, radius)) continue;
          placed.add((c, radius));
          draw(c);
        }
      }
    }

    switch (scenery) {
      case Scenery.village:
        fill(96, .75, 25, (c) => _house(canvas, c, random));
      case Scenery.bulbs:
        fill(110, .55, 34, (c) => _bulbField(canvas, c, random));
      case Scenery.polder:
        fill(150, .5, 40, (c) => _pond(canvas, c));
        fill(64, .5, 11, (c) => _cow(canvas, c, random));
      case Scenery.forest:
        fill(58, .8, 21, (c) => _tree(canvas, c, 19 + random.nextDouble() * 4));
    }
    fill(74, .55, 16, (c) => _tree(canvas, c, 13 + random.nextDouble() * 5));
    fill(46, .3, 8, (c) => _tree(canvas, c, 7));
  }

  void _tree(Canvas canvas, Offset c, double r) {
    canvas.drawCircle(c + Offset(r * .12, r * .18), r, _fill(Colors.black.withValues(alpha: .08)));
    canvas.drawCircle(c, r, _fill(colors.leaf));
    canvas.drawCircle(c + Offset(-r * .25, -r * .25), r * .6, _fill(colors.leafLight));
  }

  void _house(Canvas canvas, Offset c, Random random) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(random.nextInt(4) * pi / 2);
    const roof = Rect.fromLTRB(-20, -14, 20, 14);
    canvas.drawRect(roof.shift(const Offset(2, 3)), _fill(Colors.black.withValues(alpha: .12)));
    canvas.drawRect(roof, _fill(colors.roof));
    canvas.drawRect(const Rect.fromLTRB(-20, 0, 20, 14), _fill(Color.lerp(colors.roof, Colors.black, .16)!));
    canvas.drawLine(const Offset(-20, 0), const Offset(20, 0), _stroke(colors.wall, 1.4));
    canvas.drawRect(const Rect.fromLTRB(9, -10, 14, -5), _fill(colors.wall));
    canvas.restore();
  }

  static const _tulips = [Color(0xFFE2574C), Color(0xFFF5C542), Color(0xFFE88BB4), Color(0xFF8E6BBF)];

  void _bulbField(Canvas canvas, Offset c, Random random) {
    final field = Rect.fromCenter(center: c, width: 62, height: 38);
    canvas.drawRect(field, _fill(colors.leaf));
    final first = random.nextInt(_tulips.length);
    for (var i = 0; i < 5; i++) {
      final tulip = _tulips[(first + i) % _tulips.length];
      canvas.drawRect(
        Rect.fromLTWH(field.left + 3, field.top + 3 + i * 6.8, field.width - 6, 4.8),
        _fill(colors.night ? Color.lerp(tulip, colors.grass, .55)! : tulip),
      );
    }
  }

  void _pond(Canvas canvas, Offset c) {
    final water = Rect.fromCenter(center: c, width: 72, height: 44);
    canvas.drawOval(water.inflate(4), _fill(colors.bank));
    canvas.drawOval(water, _fill(colors.water));
  }

  void _cow(Canvas canvas, Offset c, Random random) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(random.nextDouble() * 2 * pi);
    final white = _fill(colors.night ? const Color(0xFF9AA19D) : Colors.white);
    final black = _fill(const Color(0xFF2A2D33));
    canvas.drawCircle(const Offset(9, 0), 3, black);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-8, -4.5, 7, 4.5), const Radius.circular(4)), white);
    canvas.drawOval(const Rect.fromLTRB(-6, -4.5, 0, 0), black);
    canvas.drawOval(const Rect.fromLTRB(1, 0, 6, 4.5), black);
    canvas.restore();
  }

  @override
  bool shouldRepaint(LandscapePainter old) => old.road != road || old.colors != colors;
}

Paint _fill(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w;

final _car = SceneGeometry(
  Scene.fromJson(const {
    'type': 'weg',
    'actors': [
      {'id': 'jij', 'kind': 'auto', 'lane': 0},
    ],
  }),
).actors.single;

/// The learner's car from the traffic pictures, nose in the direction of [angle].
void paintLearnerCar(Canvas canvas, Offset at, double angle, {double length = 42, bool lights = false}) {
  canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(angle);
  if (lights) {
    final beam = Rect.fromLTRB(length * .45, -length * .5, length * 1.7, length * .5);
    canvas.drawPath(
      Path()..addPolygon([
        Offset(beam.left, -length * .14),
        beam.topRight,
        beam.bottomRight,
        Offset(beam.left, length * .14),
      ], true),
      Paint()
        ..shader = LinearGradient(
          colors: [const Color(0xFFFFE9A8).withValues(alpha: .5), const Color(0xFFFFE9A8).withValues(alpha: 0)],
        ).createShader(beam),
    );
  }
  canvas
    ..rotate(-_car.heading.direction)
    ..scale(length / _car.length)
    ..translate(-_car.center.dx, -_car.center.dy);
  paintActor(canvas, _car, scene.learner);
  canvas.restore();
}
