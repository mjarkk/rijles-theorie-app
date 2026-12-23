import '../models/scene.dart';

/// Turns a sign code into words; the default only knows the code.
typedef SignLabel = String Function(String code);

String _codeOnly(String code) => 'bord $code';

const _compass = {Arm.n: 'noorden', Arm.o: 'oosten', Arm.z: 'zuiden', Arm.w: 'westen'};
const _kinds = {
  ActorKind.motor: 'motorrijder',
  ActorKind.bromfiets: 'bromfietser',
  ActorKind.fiets: 'fietser',
  ActorKind.politie: 'politieauto',
};
const _ordinals = ['', 'als tweede ', 'als derde ', 'als vierde ', 'als vijfde '];

String _join(Iterable<String> parts) {
  final all = parts.toList();
  return all.length < 2 ? all.join() : '${all.sublist(0, all.length - 1).join(', ')} en ${all.last}';
}

String _sentence(String s) => '${s[0].toUpperCase()}${s.substring(1)}.';

/// The whole picture in words, detailed enough to answer the question without seeing it.
String describeScene(Scene s, {SignLabel signLabel = _codeOnly}) => [
  ...s.type == SceneType.weg ? _road(s, signLabel) : _junction(s, signLabel),
  for (final a in s.actors) describeActor(s, a),
  if (s.play != null) 'Iedereen rijdt een stukje en dan staat het beeld stil',
].map(_sentence).join(' ');

/// Who this is, where, and what it is about to do.
String describeActor(Scene s, SceneActor a) {
  final name = a.id == 'jij' ? 'Jij' : a.id;
  final parts = [
    _kinds[a.kind] ?? a.kind.name,
    ...s.type == SceneType.weg ? _onRoad(s, a) : _onJunction(s, a),
    if (a.still) 'staat stil',
  ];
  return '$name: ${parts.where((p) => p.isNotEmpty).join(', ')}';
}

SceneActor? _learner(Scene s) => s.actors.where((a) => a.id == 'jij').firstOrNull;

/// Place of [a] among the actors that [group] calls the same, nearest first.
String _rank(Scene s, SceneActor a, bool Function(SceneActor) group, double Function(SceneActor) distance) {
  final peers = s.actors.where(group).toList()..sort((x, y) => distance(x).compareTo(distance(y)));
  return _ordinals[peers.indexOf(a).clamp(0, _ordinals.length - 1)];
}

// --- junctions -------------------------------------------------------------------------------

Iterable<String> _junction(Scene s, SignLabel signLabel) sync* {
  final arms = Arm.values.where(s.arms.contains);
  final roads = arms.where((a) => !s.driveways.contains(a)).toList();
  final place = switch (s.type) {
    SceneType.rotonde => 'rotonde met ${arms.length} takken',
    _ => switch (roads.length) {
      2 => roads.first.opposite == roads.last ? 'doorgaande weg' : 'bocht',
      3 => 'T-splitsing',
      _ => 'kruising',
    },
  };
  final where = roads.length == 4 ? '' : ', met wegen in het ${_join(roads.map((a) => _compass[a]!))}';
  yield '$place van bovenaf${s.yard ? ' in een erf, zonder stoepranden of strepen' : ''}$where';
  for (final a in arms.where(s.driveways.contains)) {
    yield 'in het ${_compass[a]} komt een uitrit over de stoep op de weg uit';
  }
  if (s.unpaved.isNotEmpty) yield 'de weg in het ${_join(s.unpaved.map((a) => _compass[a]!))} is onverhard';
  if (s.cyclePaths.isNotEmpty) {
    yield 'langs de weg in het ${_join(Arm.values.where(s.cyclePaths.contains).map((a) => _compass[a]!))} ligt een fietspad';
  }

  var any = false;
  final own = _learner(s)?.from;
  for (final arm in [...arms]..sort((a, b) => (a == own ? 0 : 1).compareTo(b == own ? 0 : 1))) {
    final seen = [
      for (final l in s.lights)
        if (l.arm == arm) _light(l.color, l.arrow),
      for (final x in s.signs)
        if (x.arm == arm) signLabel(x.code),
      for (final m in s.markings)
        if (m.arm == arm) _marking(m.kind),
    ];
    if (seen.isEmpty) continue;
    any = true;
    yield '${arm == own ? 'voor jou' : 'voor verkeer uit het ${_compass[arm]}'}: ${_join(seen)}';
  }
  if (!any) yield 'er zijn geen borden, haaientanden of verkeerslichten';
}

String _light(LightColor color, LightArrow? arrow) => switch (arrow) {
  null => '${color.name} licht',
  LightArrow.rechtdoor => '${color.name} licht voor rechtdoor',
  _ => '${color.name} licht met pijl naar ${arrow.name}',
};

String _marking(MarkingKind kind) => kind == MarkingKind.zebra ? 'zebrapad' : kind.name;

Iterable<String> _onJunction(Scene s, SceneActor a) sync* {
  final from = a.from, to = a.to!;
  if (from == null) {
    bool same(SceneActor o) => o.ring == a.ring && o.kind == a.kind;
    yield 'rijdt ${_rank(s, a, same, (o) => s.actors.indexOf(o).toDouble())}op de rotonde, in het ${_compass[a.ring]}';
    yield 'gaat eraf naar het ${_compass[to]}';
    return;
  }

  final walks = a.kind == ActorKind.voetganger;
  if (walks && from == to) {
    bool same(SceneActor o) => o.from == from && o.to == to && o.kind == a.kind;
    final rank = _rank(s, a, same, (o) => s.actors.indexOf(o).toDouble());
    final road =
        '${switch (_learner(s)?.from) {
          final own? => const ['jouw weg', 'de weg links van je', 'de weg tegenover je', 'de weg rechts van je'][(from.index - own.index + 4) % 4],
          null => 'de weg',
        }} in het ${_compass[from]}';
    yield a.still ? 'wacht ${rank}om $road over te steken' : 'steekt $rank$road over';
    return;
  }
  yield _approach(s, a, from);
  final direction = switch ((to.index - from.index + 4) % 4) {
    0 => 'keert om',
    1 => walks ? 'gaat linksaf' : 'slaat linksaf',
    2 => 'gaat rechtdoor',
    _ => walks ? 'gaat rechtsaf' : 'slaat rechtsaf',
  };
  if (a.still) return;
  yield s.type == SceneType.rotonde ? 'wil naar het ${_compass[to]}' : '$direction naar het ${_compass[to]}';
}

String _approach(Scene s, SceneActor a, Arm from) {
  final compass = '${s.driveways.contains(from) ? 'uit de uitrit in' : 'uit'} het ${_compass[from]}';
  bool slim(SceneActor o) => o.kind == ActorKind.fiets || o.kind == ActorKind.bromfiets;
  bool sameFile(SceneActor o) =>
      o.from == from &&
      slim(o) == slim(a) &&
      (o.kind == ActorKind.voetganger) == (a.kind == ActorKind.voetganger) &&
      o.leftSide == a.leftSide;
  final rank = _rank(s, a, sameFile, (o) => s.actors.indexOf(o).toDouble());
  final path = a.kind == ActorKind.voetganger
      ? ' op de stoep'
      : a.kind == ActorKind.fiets && s.cyclePaths.contains(from)
      ? ' op het fietspad'
      : '';
  final you = _learner(s);
  if (a.id == 'jij' || you == null || you.from == null) {
    final side = a.kind == ActorKind.voetganger || a.leftSide ? ' aan de ${a.leftSide ? 'linker' : 'rechter'}kant' : '';
    return 'komt $rank$compass$path$side';
  }
  final side = a.leftSide ? ', aan de linkerkant van die weg' : '';
  switch ((from.index - you.from!.index + 4) % 4) {
    case 0 when sameFile(you):
      return s.actors.indexOf(a) < s.actors.indexOf(you) ? 'staat ${rank}voor je' : 'staat ${rank}achter je';
    case 0:
      return '${a.kind == ActorKind.voetganger ? 'loopt' : 'rijdt'} $rank'
          '${a.leftSide ? 'aan de linkerkant van jouw weg' : 'rechts naast je'}$path';
    case 1:
      return 'komt ${rank}van links$path, $compass$side';
    case 2:
      return 'komt je ${rank}tegemoet$path, $compass$side';
    default:
      return 'komt ${rank}van rechts$path, $compass$side';
  }
}

// --- straight roads --------------------------------------------------------------------------

String _laneName(Scene s, int lane, {bool oncoming = false}) {
  final count = oncoming ? s.oncomingLanes : s.lanes;
  if (count == 1) return 'rijstrook';
  if (lane == 0) return 'linkerrijstrook';
  if (lane == count - 1) return 'rechterrijstrook';
  return count == 3 ? 'middelste rijstrook' : '${lane == 1 ? 'tweede' : 'derde'} rijstrook van links';
}

String _count(int n) => '$n ${n == 1 ? 'rijstrook' : 'rijstroken'}';

String _lineText(LaneLine line, String left, String right) => switch (line) {
  LaneLine.onderbroken => 'een onderbroken streep',
  LaneLine.doorgetrokken => 'een doorgetrokken streep',
  LaneLine.dubbel => 'een dubbele doorgetrokken streep',
  LaneLine.linksDoorgetrokken => 'twee strepen, $left doorgetrokken en $right onderbroken',
  LaneLine.rechtsDoorgetrokken => 'twee strepen, $left onderbroken en $right doorgetrokken',
};

Iterable<String> _road(Scene s, SignLabel signLabel) sync* {
  yield s.oncomingLanes == 0
      ? 'weg van bovenaf met ${_count(s.lanes)}${s.lanes > 1 ? ', allemaal' : ''} in jouw richting'
      : 'weg van bovenaf met ${_count(s.lanes)} in jouw richting en ${_count(s.oncomingLanes)} voor tegenliggers';
  if (s.yard) {
    yield 'de weg ligt in een erf, zonder stoepranden of strepen';
  } else {
    if (s.oncomingLanes > 0) {
      yield 'tussen de rijrichtingen ligt ${_lineText(s.centerLine, 'aan de kant van tegenliggers', 'aan jouw kant')}';
    }
    if (s.lanes > 1) yield 'tussen jouw rijstroken ligt ${_lineText(s.line, 'links', 'rechts')}';
  }
  if (s.shoulder) yield 'rechts ligt een vluchtstrook achter een doorgetrokken streep';
  if (s.cycleLane) yield 'rechts ligt een rode strook met fietssymbolen en een onderbroken streep';
  if (s.suggestionLane) yield 'rechts ligt een rode strook met een onderbroken streep, zonder fietssymbolen';
  if (s.laneEnds case final side?) yield 'de ${side.name == 'links' ? 'linker' : 'rechter'}rijstrook houdt verderop op';
  if (s.exit) yield 'verderop gaat rechts een afrit weg';
  for (final kind in {for (final m in s.markings) m.kind}) {
    yield kind == MarkingKind.zebra ? 'verderop ligt een zebrapad' : 'op jouw weghelft: ${kind.name}';
  }
  if (s.lights.isNotEmpty) yield 'voor jou: ${_join(s.lights.map((l) => _light(l.color, l.arrow)))}';
  bool left(Arm arm) => arm == Arm.n || arm == Arm.w;
  for (final (side, codes) in [
    ('rechts', s.signs.where((x) => !left(x.arm))),
    ('links', s.signs.where((x) => left(x.arm))),
  ]) {
    if (codes.isNotEmpty) yield '$side langs de weg: ${_join(codes.map((x) => signLabel(x.code)))}';
  }
}

Iterable<String> _onRoad(Scene s, SceneActor a) sync* {
  final zebra = s.markings.any((m) => m.kind == MarkingKind.zebra);
  if (a.kind == ActorKind.voetganger) {
    final (side, other) = a.leftSide ? ('links', 'rechts') : ('rechts', 'links');
    bool same(SceneActor o) => o.kind == ActorKind.voetganger && o.leftSide == a.leftSide;
    final rank = _rank(s, a, same, (o) => o.pos);
    yield zebra
        ? (a.still ? 'wacht $rank$side bij het zebrapad' : 'steekt ${rank}over op het zebrapad, van $side naar $other')
        : 'loopt $rank$side ${s.yard ? 'op' : 'naast'} de weg';
    return;
  }

  final slim = a.kind == ActorKind.fiets || a.kind == ActorKind.bromfiets;
  if (a.oncoming) yield 'tegenligger';
  if (slim) {
    yield s.cycleLane || s.suggestionLane ? 'op de rode strook' : 'aan de kant van de weg';
  } else if ((a.oncoming ? s.oncomingLanes : s.lanes) > 1) {
    yield 'op de ${_laneName(s, a.lane!, oncoming: a.oncoming)}';
  }
  yield _besideYou(s, a);

  if (a.still) return;
  if (a.toLane != null && a.toLane != a.lane) {
    yield 'gaat naar de ${_laneName(s, a.toLane!, oncoming: a.oncoming)}';
  } else if (!a.oncoming && s.exit && a.to == Arm.o && a.lane == s.lanes - 1) {
    yield 'neemt de afrit';
  } else if (a.to == (a.oncoming ? Arm.o : Arm.w)) {
    yield 'gaat inhalen over de middenstreep';
  }
}

String _besideYou(Scene s, SceneActor a) {
  final you = _learner(s);
  if (you == null || a.id == 'jij') {
    if (a.id == 'jij') return '';
    bool same(SceneActor o) => o.lane == a.lane && o.oncoming == a.oncoming;
    return 'rijdt ${_rank(s, a, same, (o) => -o.pos)}in de rij';
  }
  String place(SceneActor o) {
    final ahead = o.pos - you.pos;
    if (o.oncoming != you.oncoming) return ahead > 0 ? 'nog voor je' : 'je al voorbij';
    final slim = o.kind == ActorKind.fiets || o.kind == ActorKind.bromfiets;
    final side = o.lane! < you.lane!
        ? 'links'
        : o.lane! > you.lane! || slim
        ? 'rechts'
        : '';
    if (side.isEmpty) return ahead > 0 ? 'voor je' : 'achter je';
    if (ahead.abs() < .1) return '$side naast je';
    return 'schuin $side ${ahead > 0 ? 'voor' : 'achter'} je';
  }

  final mine = place(a);
  bool same(SceneActor o) => o.id != 'jij' && o.kind != ActorKind.voetganger && place(o) == mine;
  return '${_rank(s, a, same, (o) => (o.pos - you.pos).abs())}$mine';
}
