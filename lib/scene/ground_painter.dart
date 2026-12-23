import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/scene.dart';
import 'scene_colors.dart';
import 'scene_geometry.dart';

part 'junction_ground.dart';
part 'road_ground.dart';

Paint _fill(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w;

const _line = .8;

void paintGround(Canvas canvas, SceneGeometry g) {
  canvas.drawRect(Offset.zero & g.size, _fill(grass));
  if (g.junction case final j?) {
    _Junction(canvas, g, j).paint();
  } else if (g.road case final r?) {
    _Road(canvas, g, r).paint();
  }
}

void _dashed(Canvas canvas, Offset a, Offset b, Paint paint, {double dash = 3, double gap = 3}) {
  final v = b - a, length = v.distance;
  if (length < .1) return;
  final u = v / length;
  for (var d = 0.0; d < length; d += dash + gap) {
    canvas.drawLine(a + u * d, a + u * math.min(length, d + dash), paint);
  }
}

void _bush(Canvas canvas, Offset c, double r) {
  canvas.drawCircle(c, r, _fill(grassDark));
  canvas.drawCircle(c + Offset(-r * .25, -r * .25), r * .6, _fill(const Color(0xFFA5D28B)));
}

/// Haaientanden along a line: [a]..[b] is the flat side, [tip] points at the driver who has to yield.
void _teeth(Canvas canvas, Offset a, Offset b, Offset tip, int count) {
  final pitch = (b - a) / count.toDouble();
  final path = Path();
  for (var i = 0; i < count; i++) {
    final p = a + pitch * i.toDouble();
    path.addPolygon([p + pitch * .07, p + pitch * .93, p + pitch * .5 + tip], true);
  }
  canvas.drawPath(path, _fill(Colors.white));
}

/// Erf: small bricks from edge to edge, so nothing looks like a carriageway or a pavement.
void _bricks(Canvas canvas, Path area) {
  canvas
    ..save()
    ..clipPath(area)
    ..drawPaint(_fill(brick));
  final b = area.getBounds();
  final joints = Path();
  const course = 2.4, length = 4.8;
  var row = 0;
  for (var y = b.top; y < b.bottom; y += course, row++) {
    joints
      ..moveTo(b.left, y)
      ..lineTo(b.right, y);
    for (var x = b.left + (row.isEven ? 0 : length / 2); x < b.right; x += length) {
      joints
        ..moveTo(x, y)
        ..lineTo(x, y + course);
    }
  }
  canvas
    ..drawPath(joints, _stroke(brickDark, .25))
    ..restore();
}
