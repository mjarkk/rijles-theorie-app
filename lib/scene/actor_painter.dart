import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/scene.dart';
import 'scene_colors.dart';
import 'scene_geometry.dart';

const _glass = Color(0xFF2B3A4A);
const _tyre = Color(0xFF2A2D33);
const _skin = Color(0xFFF2C9A1);
const _blueLight = Color(0xFF1F8BFF);

Paint _fill(Color c) => Paint()..color = c;

Color _shade(Color c, double amount) => Color.lerp(c, amount < 0 ? Colors.black : Colors.white, amount.abs())!;

Path _polyline(List<Offset> points) => Path()..addPolygon(points, false);

void paintRails(Canvas canvas, List<Offset> track) {
  if (track.length < 2) return;
  for (final side in [-1.9, 1.9]) {
    final rail = <Offset>[];
    for (var i = 0; i < track.length; i++) {
      final v = track[math.min(i + 1, track.length - 1)] - track[math.max(i - 1, 0)];
      rail.add(track[i] + Offset(-v.dy, v.dx) / v.distance * side);
    }
    for (final (color, width) in [(const Color(0xFF5C636C), 1.3), (const Color(0xFFCDD2D8), .5)]) {
      canvas.drawPath(
        _polyline(rail),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );
    }
  }
}

void paintRoute(Canvas canvas, ActorGeometry a, Color color, double scale) {
  final points = a.route;
  if (points.length < 2) return;
  final slim = isSlim(a.actor.kind);
  final headLength = (slim ? 3.6 : 4.6) * scale, headHalf = (slim ? 2.3 : 3.0) * scale;

  // The shaft stops inside the head, so its square end never pokes out of the tip.
  final tip = points.last;
  final shaft = [...points];
  while (shaft.length > 2 && (shaft[shaft.length - 2] - tip).distance < headLength * .8) {
    shaft.removeLast();
  }
  final v = tip - shaft[shaft.length - 2];
  final dir = v / v.distance;
  shaft.last = tip - dir * headLength * .8;

  final side = Offset(-dir.dy, dir.dx) * headHalf;
  final head = Path()..addPolygon([tip, tip - dir * headLength + side, tip - dir * headLength - side], true);
  final width = (slim ? 1.3 : 1.9) * scale, casing = .9 * scale;
  for (final (c, extra) in [(Colors.white, casing), (color, 0.0)]) {
    canvas.drawPath(
      _polyline(shaft),
      Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = width + extra
        ..strokeJoin = StrokeJoin.round,
    );
    if (extra > 0) {
      canvas.drawPath(
        head,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = extra
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.drawPath(head, _fill(c));
  }
}

RRect _haloShape(ActorGeometry a) => RRect.fromRectAndRadius(
  Rect.fromCenter(center: Offset.zero, width: a.width, height: a.length).inflate(1.9),
  const Radius.circular(3.4),
);

void _aligned(Canvas canvas, ActorGeometry a, VoidCallback paint) {
  canvas
    ..save()
    ..translate(a.center.dx, a.center.dy)
    ..rotate(a.heading.direction + math.pi / 2);
  paint();
  canvas.restore();
}

void paintHalo(Canvas canvas, ActorGeometry a, Color color) => _aligned(canvas, a, () {
  final ring = _haloShape(a);
  canvas.drawRRect(ring, _fill(Color.lerp(color, Colors.white, .55)!));
  for (final (c, w) in [(Colors.white, 2.8), (color, 1.7)]) {
    canvas.drawRRect(
      ring,
      Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = w,
    );
  }
});

/// Check or cross on the halo, because red and green alone do not tell everybody the difference.
void paintBadge(Canvas canvas, SceneGeometry g, List<ActorGeometry> actors, ActorGeometry a, {required bool right}) {
  final r = 3.3 * g.uiScale;
  final box = a.bounds.inflate(1.9);
  final taken = [
    for (final o in actors) ...[o.label.inflate(.4), if (o != a) o.bounds],
    for (final s in g.signs) s.rect,
    for (final l in g.lights) l.rect,
  ];
  double hidden(Offset c) {
    final area = Rect.fromCircle(center: c, radius: r);
    var sum = (Offset.zero & g.size).deflate(.5).intersect(area) == area ? 0.0 : 50.0;
    for (final t in taken) {
      final o = t.intersect(area);
      if (o.width > 0 && o.height > 0) sum += o.width * o.height;
    }
    return sum;
  }

  final spots = [box.topRight, box.topLeft, box.bottomRight, box.bottomLeft, box.centerRight, box.centerLeft];
  final c = spots.reduce((x, y) => hidden(y) < hidden(x) - .01 ? y : x);
  final stroke = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = r * .32
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  canvas
    ..drawCircle(c, r + .5 * g.uiScale, _fill(Colors.white))
    ..drawCircle(c, r, _fill(right ? haloCorrect : haloWrong));
  Offset p(double x, double y) => c + Offset(x, y) * r;
  if (right) {
    canvas.drawPath(_polyline([p(-.45, .05), p(-.12, .38), p(.48, -.32)]), stroke);
  } else {
    canvas
      ..drawLine(p(-.36, -.36), p(.36, .36), stroke)
      ..drawLine(p(.36, -.36), p(-.36, .36), stroke);
  }
}

void paintActor(Canvas canvas, ActorGeometry a, Color color) => _aligned(canvas, a, () {
  final size = bodySize(a.actor.kind);
  // Bodies are drawn at full size; narrow lanes shrink the whole vehicle.
  canvas.scale(a.length / size.height);
  final body = _Body(canvas, size.width, size.height, color)..paint(a.actor.kind);
  if (a.actor.still && !isSlim(a.actor.kind)) body.brakeLights();
});

/// Draws a body around the origin, nose towards negative y.
class _Body {
  _Body(this.canvas, this.w, this.h, this.color);

  final Canvas canvas;
  final double w, h;
  final Color color;

  /// Box with x as a fraction of the half width, y as a fraction of the half length.
  void box(double x0, double y0, double x1, double y1, Color c, [double radius = .8]) => canvas.drawRRect(
    RRect.fromLTRBR(x0 * w / 2, y0 * h / 2, x1 * w / 2, y1 * h / 2, Radius.circular(radius)),
    _fill(c),
  );

  void hull(Color c, double nose, double tail) {
    final shape = RRect.fromLTRBAndCorners(
      -w / 2,
      -h / 2,
      w / 2,
      h / 2,
      topLeft: Radius.circular(nose),
      topRight: Radius.circular(nose),
      bottomLeft: Radius.circular(tail),
      bottomRight: Radius.circular(tail),
    );
    canvas.drawRRect(shape.shift(const Offset(.4, .5)), _fill(Colors.black.withValues(alpha: .22)));
    canvas.drawRRect(shape, _fill(c));
    canvas.drawRRect(
      shape.deflate(.2),
      Paint()
        ..color = _shade(c, -.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .4,
    );
  }

  void lamps() {
    for (final x in [-.62, .62]) {
      canvas.drawCircle(Offset(x * w / 2, -h / 2 + .8), .75, _fill(const Color(0xFFFFF3B0)));
      canvas.drawCircle(Offset(x * w / 2, h / 2 - .6), .6, _fill(const Color(0xFFD3302A)));
    }
  }

  void brakeLights() {
    for (final x in [-.66, .66]) {
      final c = Offset(x * w / 2, h / 2 - .4);
      canvas
        ..drawCircle(c, 1.7, _fill(const Color(0x66FF3B30)))
        ..drawCircle(c, .95, _fill(const Color(0xFFFF3B30)));
    }
  }

  void beacons(double y) {
    box(-.72, y - .07, .72, y + .07, const Color(0xFF0D3F86), .5);
    box(-.7, y - .06, -.12, y + .06, _blueLight, .5);
    box(.12, y - .06, .7, y + .06, _blueLight, .5);
  }

  void car(Color c) {
    for (final x in [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x * w / 2, -h * .14), width: 1.6, height: 1.1),
        _fill(_shade(c, -.2)),
      );
    }
    hull(c, 2.6, 2);
    box(-.78, -.46, .78, -.12, _glass, 1.2);
    box(-.7, .62, .7, .82, _glass, .8);
    box(-.7, -.2, .7, .66, _shade(c, .18), 1.2);
    lamps();
  }

  void van(Color c) {
    hull(c, 1.6, .7);
    box(-.82, -.78, .82, -.52, _glass, .8);
    box(-.84, -.42, .84, .9, _shade(c, .2), .5);
    lamps();
  }

  void rider(double y, Color shirt, {Color? helmet, double shoulders = 3.6}) {
    canvas.drawOval(Rect.fromCenter(center: Offset(0, y), width: shoulders, height: 2.3), _fill(shirt));
    canvas.drawCircle(Offset(0, y - .3), 1.15, _fill(helmet ?? const Color(0xFF6B4A2F)));
    if (helmet != null) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset(0, y - .3), radius: .85),
        math.pi * 1.15,
        math.pi * .7,
        false,
        Paint()
          ..color = _glass
          ..style = PaintingStyle.stroke
          ..strokeWidth = .55,
      );
    }
  }

  void wheel(double y, double length, double width) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(0, y), width: width, height: length),
      Radius.circular(width / 2),
    ),
    _fill(_tyre),
  );

  void handlebar(double y, double half, double stroke) => canvas.drawLine(
    Offset(-half, y),
    Offset(half, y),
    Paint()
      ..color = _tyre
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round,
  );

  void paint(ActorKind kind) {
    switch (kind) {
      case ActorKind.auto:
        car(color);
      case ActorKind.politie:
        car(Colors.white);
        for (final x in [-1, 1]) {
          for (var i = 0; i < 3; i++) {
            final y = .02 + i * .22;
            canvas.drawPath(
              Path()..addPolygon([
                Offset(x * w * .49, y * h / 2),
                Offset(x * w * .33, (y + .1) * h / 2),
                Offset(x * w * .33, (y + .22) * h / 2),
                Offset(x * w * .49, (y + .12) * h / 2),
              ], true),
              _fill(i.isEven ? const Color(0xFFE2231A) : const Color(0xFF1747A6)),
            );
          }
        }
        box(-.6, -.92, .6, -.6, const Color(0xFF1747A6), .6);
        beacons(-.2);
      case ActorKind.ambulance:
        van(const Color(0xFFFFD21F));
        for (final x in [-.92, .92]) {
          for (var y = -.3; y < .85; y += .3) {
            box(x - .07, y, x + .07, y + .15, const Color(0xFFE2231A), .1);
          }
        }
        box(-.5, .66, .5, .76, const Color(0xFFE2231A), .1);
        box(-.12, .54, .12, .88, const Color(0xFFE2231A), .1);
        beacons(-.4);
      case ActorKind.bestelbus:
        van(color);
        box(-.03, .5, .03, .9, _shade(color, -.25), .1);
      case ActorKind.vrachtwagen:
        box(-.5, -.6, .5, -.4, _tyre, .2);
        canvas.save();
        canvas.translate(0, h * .13);
        _Body(canvas, w, h * .74, _shade(color, .72)).hull(_shade(color, .72), .5, .5);
        canvas.restore();
        for (final y in [-.3, -.02, .5, .74]) {
          canvas.drawLine(
            Offset(-w * .44, y * h / 2),
            Offset(w * .44, y * h / 2),
            Paint()
              ..color = _shade(color, .35)
              ..strokeWidth = .35,
          );
        }
        canvas.save();
        canvas.translate(0, -h * .385);
        _Body(canvas, w * .96, h * .23, color)
          ..hull(color, 1.4, .5)
          ..box(-.84, -.62, .84, -.02, _glass, .6);
        canvas.restore();
      case ActorKind.bus:
        hull(color, 1.2, 1);
        box(-.88, -.96, .88, -.84, _glass, .5);
        for (final x in [-.93, .93]) {
          for (var y = -.74; y < .8; y += .26) {
            box(x - .06, y, x + .06, y + .19, _glass, .2);
          }
        }
        box(-.72, -.74, .72, .9, _shade(color, .22), 1);
        box(-.4, -.62, .4, -.36, _shade(color, .5), .5);
        box(-.4, .5, .4, .76, _shade(color, .5), .5);
      case ActorKind.tram:
        hull(color, 3.4, 3.4);
        box(-.6, -.95, .6, -.82, _glass, .9);
        box(-.6, .82, .6, .95, _glass, .9);
        box(-.7, -.76, .7, .76, _shade(color, .55), .8);
        for (final y in [-.28, .34]) {
          box(-1, y - .02, 1, y + .02, _glass, .1);
        }
        final pantograph = Paint()
          ..color = _tyre
          ..strokeWidth = .5
          ..style = PaintingStyle.stroke;
        canvas.drawPath(
          Path()..addPolygon([
            Offset(0, -h * .33),
            Offset(w * .22, -h * .26),
            Offset(0, -h * .19),
            Offset(-w * .22, -h * .26),
          ], true),
          pantograph,
        );
        canvas.drawLine(Offset(-w * .36, -h * .26), Offset(w * .36, -h * .26), pantograph);
      case ActorKind.motor:
        wheel(-h * .36, 3.2, 1.3);
        wheel(h * .36, 3.2, 1.6);
        handlebar(-h * .2, 2.2, .7);
        canvas.drawOval(Rect.fromCenter(center: Offset(0, -h * .04), width: 2.7, height: h * .5), _fill(color));
        box(-.28, .2, .28, .72, _tyre, .6);
        canvas.drawCircle(Offset(0, -h * .33), .8, _fill(const Color(0xFFFFF3B0)));
        rider(h * .08, _shade(color, -.25), helmet: color, shoulders: 4.4);
      case ActorKind.bromfiets:
        wheel(-h * .38, 2, 1);
        wheel(h * .38, 2, 1.2);
        box(-.62, -.62, .62, -.3, color, .9);
        box(-.4, -.4, .4, .84, _shade(color, .3), .8);
        box(-.6, .3, .6, .86, color, .9);
        handlebar(-h * .24, 1.9, .55);
        rider(h * .12, _shade(color, -.25), helmet: color, shoulders: 3.8);
      case ActorKind.fiets:
        wheel(-h * .31, 3.5, .75);
        wheel(h * .31, 3.5, .75);
        canvas.drawLine(
          Offset(0, -h * .3),
          Offset(0, h * .3),
          Paint()
            ..color = color
            ..strokeWidth = .8,
        );
        handlebar(-h * .16, 1.7, .55);
        rider(h * .08, color);
      case ActorKind.voetganger:
        for (final (x, y) in [(-1.1, -1.5), (1.1, 1.2)]) {
          canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 1.3, height: 2.3), _fill(_tyre));
        }
        canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: w, height: 2.7), _fill(color));
        for (final (x, y) in [(-2.5, .9), (2.5, -.9)]) {
          canvas.drawCircle(Offset(x, y), .65, _fill(_skin));
        }
        canvas.drawCircle(const Offset(0, .1), 1.4, _fill(const Color(0xFF6B4A2F)));
        canvas.drawCircle(const Offset(0, -.7), .75, _fill(_skin));
      case ActorKind.tractor:
        for (final x in [-.83, .83]) {
          box(x - .17, .12, x + .17, .96, _tyre, .6);
          box(x * .8 - .13, -.86, x * .8 + .13, -.36, _tyre, .5);
        }
        box(-.36, -1, .36, .1, color, .9);
        box(-.24, -.98, .24, -.84, const Color(0xFFFFF3B0), .4);
        canvas.drawCircle(Offset(w * .13, -h * .2), .5, _fill(_tyre));
        box(-.62, -.12, .62, .8, _shade(color, -.2), .8);
        box(-.5, -.06, .5, .12, _glass, .4);
        box(-.5, .16, .5, .72, _shade(color, .25), .6);
    }
  }
}

IconData? _icon(ActorKind k) => switch (k) {
  ActorKind.fiets => Icons.pedal_bike,
  ActorKind.bromfiets => Icons.moped,
  ActorKind.motor => Icons.two_wheeler,
  ActorKind.voetganger => Icons.directions_walk,
  _ => null,
};

void paintLabel(Canvas canvas, ActorGeometry a, Color color, double scale, String? fontFamily) {
  final r = a.label;
  final shape = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
  final background = a.isLearner ? ink : Colors.white;
  final foreground = a.isLearner ? Colors.white : ink;
  canvas.drawRRect(shape.shift(Offset(0, .5 * scale)), _fill(Colors.black.withValues(alpha: .25)));
  canvas.drawRRect(shape, _fill(background));
  canvas.drawRRect(
    shape.deflate(.35 * scale),
    Paint()
      ..color = a.isLearner ? Colors.white : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8 * scale,
  );

  var textArea = r.deflate((a.isLearner ? 1.7 : 1.1) * scale);
  final icon = _icon(a.actor.kind);
  if (icon != null) {
    final size = 5 * scale;
    final glyph = _text(
      String.fromCharCode(icon.codePoint),
      TextStyle(
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
        fontSize: size,
        color: a.isLearner ? Colors.white : color,
      ),
    );
    glyph.paint(canvas, Offset(r.left + 1.5 * scale, r.center.dy - glyph.height / 2));
    glyph.dispose();
    textArea = Rect.fromLTRB(r.left + 6.8 * scale, textArea.top, textArea.right, textArea.bottom);
  }
  final text = _text(
    a.isLearner ? 'JIJ' : a.actor.id,
    TextStyle(fontFamily: fontFamily, fontSize: 4.9 * scale, height: 1, fontWeight: FontWeight.w800, color: foreground),
  );
  final fit = math.min(1.0, textArea.width / text.width);
  canvas.save();
  canvas.translate(textArea.center.dx, textArea.center.dy);
  canvas.scale(fit);
  // Centred on the capitals; line metrics put some fonts, Overpass among them, visibly too high.
  final baseline = text.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  text.paint(canvas, Offset(-text.width / 2, 4.9 * scale * .35 - baseline));
  canvas.restore();
  text.dispose();
}

TextPainter _text(String s, TextStyle style) => TextPainter(
  text: TextSpan(text: s, style: style),
  textDirection: TextDirection.ltr,
)..layout();

void paintLight(Canvas canvas, PlacedLight light) {
  final r = light.rect;
  canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(.6), Radius.circular(r.width * .35)), _fill(Colors.white));
  canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.width * .3)), _fill(const Color(0xFF20242A)));
  for (final (i, (c, on)) in const [
    (LightColor.rood, Color(0xFFFF3B30)),
    (LightColor.geel, Color(0xFFFFC400)),
    (LightColor.groen, Color(0xFF2EDB62)),
  ].indexed) {
    final center = Offset(r.center.dx, r.top + r.height * (i * .305 + .195));
    final lit = c == light.color;
    if (light.arrow case final arrow?) {
      canvas.drawCircle(center, r.width * .4, _fill(lit ? Colors.black : const Color(0xFF2B3037)));
      _lightArrow(canvas, center, r.width * .33, arrow, lit ? on : const Color(0xFF5A616B));
      continue;
    }
    if (lit) canvas.drawCircle(center, r.width * .42, _fill(on.withValues(alpha: .4)));
    canvas.drawCircle(center, r.width * .33, _fill(lit ? on : const Color(0xFF474D56)));
  }
}

void _lightArrow(Canvas canvas, Offset center, double r, LightArrow arrow, Color color) {
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..rotate(switch (arrow) {
      LightArrow.links => -math.pi / 2,
      LightArrow.rechtdoor => 0,
      LightArrow.rechts => math.pi / 2,
    })
    ..drawLine(
      Offset(0, r),
      Offset(0, -r * .2),
      Paint()
        ..color = color
        ..strokeWidth = r * .55,
    )
    ..drawPath(Path()..addPolygon([Offset(0, -r * 1.1), Offset(r * .85, 0), Offset(-r * .85, 0)], true), _fill(color))
    ..restore();
}
