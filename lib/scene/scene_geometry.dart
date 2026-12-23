import 'dart:math' as math;
import 'dart:ui';

import '../models/scene.dart';

part 'junction_layout.dart';
part 'road_layout.dart';

const _deg = math.pi / 180;

const _bodySize = <ActorKind, Size>{
  ActorKind.auto: Size(7.6, 14),
  ActorKind.bestelbus: Size(8, 16),
  ActorKind.vrachtwagen: Size(8.6, 23),
  ActorKind.bus: Size(8.6, 24),
  ActorKind.tram: Size(8, 27),
  ActorKind.motor: Size(4.6, 10.5),
  ActorKind.bromfiets: Size(4.2, 9),
  ActorKind.fiets: Size(3.6, 9.5),
  ActorKind.voetganger: Size(6, 4),
  ActorKind.ambulance: Size(8, 16),
  ActorKind.politie: Size(7.6, 14),
  ActorKind.tractor: Size(8, 12),
};

/// Width by length, before narrow lanes shrink it.
Size bodySize(ActorKind k) => _bodySize[k]!;

/// Kinds too narrow to carry their label on the roof.
bool isSlim(ActorKind k) =>
    k == ActorKind.motor || k == ActorKind.bromfiets || k == ActorKind.fiets || k == ActorKind.voetganger;

bool _hugsKerb(SceneActor a) => a.kind == ActorKind.fiets || a.kind == ActorKind.bromfiets;

Offset _rightOf(Offset heading) => Offset(-heading.dy, heading.dx);

double _lengthOf(List<Offset> line) {
  var sum = 0.0;
  for (var i = 1; i < line.length; i++) {
    sum += (line[i] - line[i - 1]).distance;
  }
  return sum;
}

class ActorGeometry {
  ActorGeometry({
    required this.actor,
    required this.center,
    required this.heading,
    required this.width,
    required this.length,
    required this.route,
    this.rails = const [],
  });

  final SceneActor actor;
  final Offset center;

  /// Unit vector.
  final Offset heading;
  final double width;
  final double length;

  /// From the nose of the actor to the arrow tip; empty when there is no room for an arrow.
  final List<Offset> route;

  /// Trams only: centre line of the track, from picture edge to picture edge.
  final List<Offset> rails;

  late final Rect label;

  bool get isLearner => actor.id == 'jij';

  ActorGeometry _with({Offset? center, Offset? heading, required List<Offset> route}) => ActorGeometry(
    actor: actor,
    center: center ?? this.center,
    heading: heading ?? this.heading,
    width: width,
    length: length,
    route: route,
    rails: rails,
  );

  /// The same actor after driving [share] of its route, with what is left of the arrow.
  ActorGeometry driven(double share) {
    if (route.length < 2) return _with(route: route);
    final path = [center, ...route];
    final last = path.last - path[path.length - 2];
    Offset at(double d) {
      if (d <= 0) return center + heading * d;
      for (var i = 1; i < path.length; i++) {
        final step = (path[i] - path[i - 1]).distance;
        if (d <= step && step > 0) return Offset.lerp(path[i - 1], path[i], d / step)!;
        d -= step;
      }
      return path.last + last / last.distance * d;
    }

    final done = _lengthOf(route) * share;
    final nose = done + length / 2;
    final axis = at(nose) - at(done - length / 2);
    final rest = <Offset>[at(nose)];
    var passed = 0.0;
    for (var i = 1; i < path.length; i++) {
      passed += (path[i] - path[i - 1]).distance;
      if (passed > nose + .01) rest.add(path[i]);
    }
    return _with(
      center: at(done),
      heading: axis / axis.distance,
      route: rest.length < 2 || _lengthOf(rest) < 5 ? const [] : rest,
    );
  }

  List<Offset> _corners([double gap = 0]) {
    final f = heading * (length / 2 + gap), r = _rightOf(heading) * (width / 2 + gap);
    return [center + f + r, center + f - r, center - f - r, center - f + r];
  }

  late final Rect bounds = () {
    final c = _corners();
    return Rect.fromLTRB(
      c.map((p) => p.dx).reduce(math.min),
      c.map((p) => p.dy).reduce(math.min),
      c.map((p) => p.dx).reduce(math.max),
      c.map((p) => p.dy).reduce(math.max),
    );
  }();

  bool overlaps(ActorGeometry other, {double gap = 0}) {
    final mine = _corners(gap), theirs = other._corners();
    for (final axis in [heading, _rightOf(heading), other.heading, _rightOf(other.heading)]) {
      double dot(Offset p) => p.dx * axis.dx + p.dy * axis.dy;
      final a = mine.map(dot), b = theirs.map(dot);
      if (a.reduce(math.max) <= b.reduce(math.min) || b.reduce(math.max) <= a.reduce(math.min)) return false;
    }
    return true;
  }

  /// Body and label, grown to at least [min] in both directions.
  Rect tapArea(double min) {
    final hit = bounds.expandToInclude(label).inflate(1);
    return Rect.fromCenter(center: hit.center, width: math.max(min, hit.width), height: math.max(min, hit.height));
  }

  double _distanceTo(Offset p) {
    final v = p - center, r = _rightOf(heading);
    final dl = math.max(0.0, (v.dx * heading.dx + v.dy * heading.dy).abs() - length / 2);
    final dw = math.max(0.0, (v.dx * r.dx + v.dy * r.dy).abs() - width / 2);
    return math.min(math.sqrt(dl * dl + dw * dw), _distanceToRect(p, label));
  }

  double _distanceToRoute(Offset p) {
    var best = double.infinity;
    for (var i = 1; i < route.length; i++) {
      final a = route[i - 1], v = route[i] - a, w = p - a;
      final t = v.distanceSquared == 0 ? 0.0 : ((w.dx * v.dx + w.dy * v.dy) / v.distanceSquared).clamp(0.0, 1.0);
      best = math.min(best, (w - v * t).distance);
    }
    return best;
  }
}

double _distanceToRect(Offset p, Rect r) {
  final dx = math.max(0.0, math.max(r.left - p.dx, p.dx - r.right));
  final dy = math.max(0.0, math.max(r.top - p.dy, p.dy - r.bottom));
  return math.sqrt(dx * dx + dy * dy);
}

typedef PlacedSign = ({String code, Rect rect});
typedef PlacedLight = ({LightColor color, LightArrow? arrow, Rect rect});

/// Where everything in a [Scene] goes, in units of roughly 1/100 of the picture width.
///
/// The width grows beyond 100 when a queue or a wide profile needs the room.
class SceneGeometry {
  SceneGeometry._(this.scene, this.size, this.zoom, {this.junction, this.road});

  /// [zoom] enlarges labels, signs and arrows for small pictures; it never changes [size].
  factory SceneGeometry(Scene scene, {double zoom = 1}) {
    final g = scene.type == SceneType.weg ? _layoutRoad(scene, zoom) : _layoutJunction(scene, zoom);
    _placeLabels(g);
    return g;
  }

  final Scene scene;
  final Size size;
  final double zoom;
  final JunctionLayout? junction;
  final RoadLayout? road;
  final List<ActorGeometry> actors = [];
  final List<PlacedSign> signs = [];
  final List<PlacedLight> lights = [];

  /// Fixed share of the picture, so labels and signs stay legible when [size] grows.
  double get uiScale => size.width / 100 * zoom;

  /// The still that remains once everybody drove [Scene.play] of their route.
  late final SceneGeometry end = () {
    final share = scene.play;
    if (share == null) return this;
    final g = SceneGeometry._(scene, size, zoom, junction: junction, road: road)
      ..signs.addAll(signs)
      ..lights.addAll(lights)
      ..actors.addAll([for (final a in actors) a.driven(share * _pace[a]!)]);
    _placeLabels(g);
    return g;
  }();

  /// Everybody drives the same share of their own route, but whoever queues before a junction starts further back
  /// and would drive into the vehicle ahead: they go no further than that one does.
  late final Map<ActorGeometry, double> _pace = () {
    double distance(ActorGeometry a) {
      final own = _lengthOf(a.route);
      final ahead = junction == null || a.route.isEmpty ? null : _nextInQueue(a);
      return ahead == null || ahead.route.isEmpty ? own : math.min(own, distance(ahead));
    }

    return {for (final a in actors) a: a.route.isEmpty ? 1.0 : distance(a) / _lengthOf(a.route)};
  }();

  ActorGeometry? _nextInQueue(ActorGeometry a) {
    final side = _rightOf(a.heading);
    ActorGeometry? next;
    var nearest = double.infinity;
    for (final o in actors) {
      final v = o.center - a.center;
      final ahead = v.dx * a.heading.dx + v.dy * a.heading.dy;
      final aside = (v.dx * side.dx + v.dy * side.dy).abs();
      if (o == a || (o.heading - a.heading).distance > .1 || aside > (a.width + o.width) / 2) continue;
      if (ahead > 0 && ahead < nearest) (next, nearest) = (o, ahead);
    }
    return next;
  }

  /// The actors at [t] (0-1) on the way to [end]. Labels glide along instead of being placed anew.
  List<ActorGeometry> actorsAt(double t) {
    if (t >= 1) return end.actors;
    return [
      for (final (i, a) in actors.indexed)
        () {
          final now = a.driven(scene.play! * t * _pace[a]!), last = end.actors[i];
          final offset = Offset.lerp(a.label.center - a.center, last.label.center - last.center, t)!;
          return now
            ..label = Rect.fromCenter(center: now.center + offset, width: a.label.width, height: a.label.height);
        }(),
    ];
  }

  void _add(ActorGeometry a) => actors.add(a.actor.still ? a._with(route: const []) : a);

  ActorGeometry actor(String id) => actors.firstWhere((a) => a.actor.id == id);
}

/// The actor whose body, label or arrow is closest to [p]; null when none is near.
String? actorAt(List<ActorGeometry> actors, Offset p, {required double minTap}) {
  String? best;
  var bestDistance = double.infinity;
  // Last painted first, so that the arrow on top wins where two cross.
  for (final a in paintOrder(actors).reversed) {
    final body = a.tapArea(minTap).contains(p) ? a._distanceTo(p) : double.infinity;
    final arrow = a._distanceToRoute(p);
    // An arrow only counts when no body is clearly meant.
    final d = math.min(body, arrow < 4 ? arrow + 1.5 : double.infinity);
    if (d < bestDistance) (best, bestDistance) = (a.actor.id, d);
  }
  return best;
}

/// The learner's own arrow goes on top where routes cross.
List<ActorGeometry> paintOrder(List<ActorGeometry> actors) => [
  ...actors.where((a) => !a.isLearner),
  ...actors.where((a) => a.isLearner),
];

class _Route {
  _Route(Offset start) : points = [start];
  final List<Offset> points;

  void line(Offset to) {
    if ((to - points.last).distance > .01) points.add(to);
  }

  void cubic(Offset c1, Offset c2, Offset to) {
    final from = points.last;
    for (var i = 1; i <= 16; i++) {
      final t = i / 16, u = 1 - t;
      points.add(from * (u * u * u) + c1 * (3 * u * u * t) + c2 * (3 * u * t * t) + to * (t * t * t));
    }
  }

  /// [handle] .56 gives a quarter circle, less cuts the corner.
  void corner(Offset at, Offset next, double radius, {double handle = .56}) {
    final a = at - points.last, b = next - at;
    if (a.distance < .01 || b.distance < .01) return;
    final r = math.min(radius, math.min(a.distance, b.distance) * .98);
    final p = at - a / a.distance * r, q = at + b / b.distance * r;
    line(p);
    cubic(Offset.lerp(p, at, handle)!, Offset.lerp(q, at, handle)!, q);
  }

  void arc(Offset c, double r, double from, double to) {
    final n = math.max(1, ((to - from).abs() / (4 * _deg)).ceil());
    for (var i = 1; i <= n; i++) {
      points.add(c + Offset.fromDirection(from + (to - from) * i / n, r));
    }
  }

  /// Changes lane along a vertical road.
  void sidestep(Offset to) {
    final handle = Offset(0, (to.dy - points.last.dy) * .55);
    cubic(points.last + handle, to - handle, to);
  }

  void merge(Offset fromHeading, Offset to, Offset toHeading) {
    final k = (to - points.last).distance * .4;
    cubic(points.last + fromHeading * k, to - toHeading * k, to);
  }
}

const _signShare = .138;
const _signGap = 1.0;

/// Traffic lights in one row, plus the size of the whole block.
typedef _LightRow = ({List<Rect> rects, Size size});

_LightRow _lightRow(int count, double scale, {required double room}) {
  const gap = 1.4;
  var w = 6.5 * scale, h = 15 * scale;
  final shrink = math.min(1.0, (room - gap * (count - 1)) / (w * count));
  w *= shrink;
  h *= shrink;
  return (
    rects: [for (var i = 0; i < count; i++) Rect.fromLTWH(i * (w + gap), 0, w, h)],
    size: Size(count * w + (count - 1) * gap, h),
  );
}

/// Several lights stand in the order of the lanes they are for.
List<({LightColor color, LightArrow? arrow})> _sortedLights(Scene s, bool Function(Arm) onArm) => [
  for (final l in s.lights)
    if (onArm(l.arm)) (color: l.color, arrow: l.arrow),
]..sort((a, b) => (a.arrow?.index ?? 1).compareTo(b.arrow?.index ?? 1));

/// Largest size at which [count] signs fit in [room], as a column or as a row.
double _signSize(int count, Size room, double share, {required bool column}) {
  final (main, cross) = column ? (room.height, room.width) : (room.width, room.height);
  return math.min(share, math.min((main - _signGap * (count - 1)) / count, cross));
}

List<Offset> _everyUnit(List<Offset> line) => [
  for (var i = 1; i < line.length; i++)
    for (var d = 0.0, n = (line[i] - line[i - 1]).distance; d < n; d++) Offset.lerp(line[i - 1], line[i], d / n)!,
];

void _placeLabels(SceneGeometry g) {
  final k = g.uiScale;
  final bounds = Offset.zero & g.size;
  final fixed = <Rect>[for (final s in g.signs) s.rect, for (final l in g.lights) l.rect];
  final j = g.junction;
  if (j != null) {
    for (final m in g.scene.markings) {
      fixed.add(
        m.kind == MarkingKind.zebra
            ? Rect.fromPoints(
                j.at(m.arm, j.pavementCross - 2.5, -roadHalf),
                j.at(m.arm, j.pavementCross + 2.5, roadHalf),
              )
            : Rect.fromPoints(j.at(m.arm, j.lineNear, 0), j.at(m.arm, j.lineFar, roadHalf)),
      );
    }
  }
  double area(Rect a, Rect b) {
    final i = a.intersect(b);
    return i.width <= 0 || i.height <= 0 ? 0 : i.width * i.height;
  }

  Size labelSize(ActorGeometry a) {
    final h = 6.2 * k;
    final text = (a.isLearner ? 9.4 : 2.6 + 3.1 * a.actor.id.length) * k;
    return Size(math.max(h, text + (isSlim(a.actor.kind) ? 5.8 * k : 0)), h);
  }

  final routes = {for (final a in g.actors) a: _everyUnit(a.route)};
  final labels = <ActorGeometry, Rect>{};
  for (final a in g.actors) {
    if (isSlim(a.actor.kind)) continue;
    final size = labelSize(a);
    final c = a.center - a.heading * (a.length * .1);
    labels[a] = Rect.fromCenter(center: c, width: size.width, height: size.height);
  }
  for (final a in g.actors) {
    if (!isSlim(a.actor.kind)) continue;
    final size = labelSize(a);
    final b = a.bounds;
    final right = _rightOf(a.heading);
    Rect? best;
    var bestCost = double.infinity;
    for (final slide in [0.0, .5, .75, 1.0, -.5, -.75, -1.0]) {
      for (final (dir, across, pref) in [
        (right, a.heading, 0.0),
        (-right, a.heading, 3.0),
        (-a.heading, right, 2.0),
        (a.heading, right, 9.0),
      ]) {
        final reach = Offset(b.width / 2 + size.width / 2 + .7, b.height / 2 + size.height / 2 + .7);
        final shift = Offset(across.dx.abs() * reach.dx, across.dy.abs() * reach.dy) * slide;
        final c = b.center + Offset(dir.dx * reach.dx, dir.dy * reach.dy) + shift;
        final r = Rect.fromCenter(center: c, width: size.width, height: size.height);
        var cost = pref + slide.abs() * 1.5;
        cost += (r.width * r.height - area(r, bounds.deflate(1))) * 4;
        for (final o in fixed) {
          cost += area(r, o) * 2;
        }
        for (final o in labels.values) {
          cost += area(r, o.inflate(.5)) * 3;
        }
        for (final o in g.actors) {
          if (o != a) cost += area(r, o.bounds) * 2;
          if (o.route.isNotEmpty && r.inflate(3.4 * k).contains(o.route.last)) cost += 25;
          cost += routes[o]!.where(r.inflate(.8).contains).length * (o == a ? .8 : 1.6);
        }
        if (cost < bestCost) (best, bestCost) = (r, cost);
      }
    }
    labels[a] = best!;
  }
  for (final a in g.actors) {
    a.label = labels[a]!;
  }
}
