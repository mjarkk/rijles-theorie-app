/// Compass arm of a junction, seen from above with north at the top.
enum Arm {
  n,
  o,
  z,
  w;

  static Arm parse(Object? v) =>
      values.firstWhere((a) => a.name == v, orElse: () => throw FormatException('Onbekende tak "$v" (n/o/z/w)'));

  Arm get opposite => values[(index + 2) % 4];
}

enum ActorKind {
  auto,
  bestelbus,
  vrachtwagen,
  bus,
  tram,
  motor,
  bromfiets,
  fiets,
  voetganger,
  ambulance,
  politie,
  tractor,
}

enum SceneType { kruising, rotonde, weg }

enum MarkingKind { haaientanden, stopstreep, zebra }

enum LightColor { rood, geel, groen }

enum LightArrow { links, rechtdoor, rechts }

enum RoadSide { links, rechts }

enum LaneLine { onderbroken, doorgetrokken, dubbel, linksDoorgetrokken, rechtsDoorgetrokken }

T _enumOf<T extends Enum>(List<T> values, Object? v, String what) => values.firstWhere(
  (e) => e.name == v,
  orElse: () => throw FormatException('Onbekend(e) $what "$v", kies uit ${values.map((e) => e.name).join('/')}'),
);

void checkKeys(Map<String, dynamic> j, Set<String> allowed, String where) {
  final extra = j.keys.toSet().difference(allowed);
  if (extra.isNotEmpty) throw FormatException('$where: onbekende velden ${extra.join(', ')}');
}

class SceneActor {
  SceneActor({
    required this.id,
    required this.kind,
    this.from,
    this.to,
    this.ring,
    this.leftSide = false,
    this.lane,
    this.pos = 0.5,
    this.toLane,
    this.oncoming = false,
    this.still = false,
  });

  /// Shown as a label on the vehicle; "jij" marks the learner's own car.
  final String id;
  final ActorKind kind;

  /// Arm the actor approaches from. Null when [ring] or [lane] places it.
  final Arm? from;
  final Arm? to;

  /// Roundabout only: already driving on the ring, currently passing this arm.
  final Arm? ring;

  /// Pedestrians and cyclists only: uses the left-hand side of the arm it comes from.
  final bool leftSide;

  /// Straight road only: lane index counted from the left, per driving direction.
  final int? lane;

  /// Straight road only: 0 = bottom of the picture, 1 = top.
  final double pos;
  final int? toLane;
  final bool oncoming;

  /// Stands still: drawn without a route arrow.
  final bool still;

  factory SceneActor.fromJson(Map<String, dynamic> j, SceneType type) {
    checkKeys(j, {'id', 'kind', 'from', 'to', 'ring', 'side', 'lane', 'pos', 'toLane', 'oncoming', 'stil'}, 'actor');
    final a = SceneActor(
      id: j['id'] as String,
      kind: _enumOf(ActorKind.values, j['kind'], 'actor kind'),
      from: j['from'] == null ? null : Arm.parse(j['from']),
      to: j['to'] == null ? null : Arm.parse(j['to']),
      ring: j['ring'] == null ? null : Arm.parse(j['ring']),
      leftSide: j['side'] == 'links',
      lane: j['lane'] as int?,
      pos: (j['pos'] as num?)?.toDouble() ?? 0.5,
      toLane: j['toLane'] as int?,
      oncoming: j['oncoming'] as bool? ?? false,
      still: j['stil'] as bool? ?? false,
    );
    switch (type) {
      case SceneType.weg:
        if (a.lane == null) throw FormatException('actor ${a.id}: "lane" verplicht bij weg');
      case SceneType.kruising:
        if (a.from == null || a.to == null) throw FormatException('actor ${a.id}: from en to verplicht');
      case SceneType.rotonde:
        if ((a.from == null) == (a.ring == null)) throw FormatException('actor ${a.id}: precies één van from/ring');
        if (a.to == null) throw FormatException('actor ${a.id}: to verplicht');
    }
    if (a.id.isEmpty || a.id.length > 3) throw FormatException('actor id "${a.id}" moet 1-3 tekens zijn');
    return a;
  }
}

class Scene {
  Scene({
    required this.type,
    required this.arms,
    required this.actors,
    required this.signs,
    required this.markings,
    required this.lights,
    required this.unpaved,
    required this.cyclePaths,
    required this.lanes,
    required this.oncomingLanes,
    required this.line,
    required this.centerLine,
    required this.shoulder,
    required this.cycleLane,
    required this.suggestionLane,
    required this.driveways,
    required this.yard,
    required this.laneEnds,
    required this.exit,
    required this.play,
  });

  final SceneType type;
  final Set<Arm> arms;
  final List<SceneActor> actors;

  /// Signs face the traffic approaching over that arm and stand on its right.
  final List<({Arm arm, String code})> signs;
  final List<({Arm arm, MarkingKind kind})> markings;

  /// With [arrow] the light only applies to that direction.
  final List<({Arm arm, LightColor color, LightArrow? arrow})> lights;
  final Set<Arm> unpaved;

  /// Arms with a separate cycle path on both sides of the carriageway.
  final Set<Arm> cyclePaths;

  final int lanes;
  final int oncomingLanes;

  /// Between lanes in our direction.
  final LaneLine line;

  /// Between the two driving directions, "links"/"rechts" as seen by us.
  final LaneLine centerLine;
  final bool shoulder;

  /// Fietsstrook: red with bicycle symbols, which is what gives it legal meaning.
  final bool cycleLane;

  /// Suggestiestrook: dashed, without symbols, no legal meaning.
  final bool suggestionLane;

  /// Arms that are an uitrit: they cross the pavement to reach the road.
  final Set<Arm> driveways;

  /// Erf: paved over the full width, no lines or kerbs.
  final bool yard;

  /// Straight road only: the outer lane on this side ends ahead.
  final RoadSide? laneEnds;

  /// Straight road only: an exit leaves on the right near the top.
  final bool exit;

  /// Null for a still picture. Otherwise everybody drives this part (0-1) of
  /// their route and the picture then freezes, for "wat gebeurt er zo?".
  final double? play;

  factory Scene.fromJson(Map<String, dynamic> j) {
    checkKeys(j, {
      'type', 'arms', 'actors', 'signs', 'markings', 'lights', 'unpaved', 'cyclePaths', //
      'lanes', 'oncomingLanes', 'line', 'centerLine', 'shoulder', 'cycleLane',
      'suggestionLane', 'driveways', 'erf', 'laneEnds', 'exit', 'play',
    }, 'scene');
    final type = _enumOf(SceneType.values, j['type'], 'scene type');
    List<Map<String, dynamic>> maps(String k) => (j[k] as List? ?? const []).cast<Map<String, dynamic>>();
    Set<Arm> armSet(String k) => (j[k] as List? ?? const []).map(Arm.parse).toSet();
    final arms = j['arms'] == null ? Arm.values.toSet() : armSet('arms');
    final s = Scene(
      type: type,
      arms: arms,
      actors: [for (final a in maps('actors')) SceneActor.fromJson(a, type)],
      signs: [for (final m in maps('signs')) (arm: Arm.parse(m['arm']), code: m['code'] as String)],
      markings: [
        for (final m in maps('markings'))
          (arm: Arm.parse(m['arm']), kind: _enumOf(MarkingKind.values, m['kind'], 'markering')),
      ],
      lights: [
        for (final m in maps('lights'))
          (
            arm: Arm.parse(m['arm']),
            color: _enumOf(LightColor.values, m['color'], 'lichtkleur'),
            arrow: m['arrow'] == null ? null : _enumOf(LightArrow.values, m['arrow'], 'lichtpijl'),
          ),
      ],
      unpaved: armSet('unpaved'),
      cyclePaths: armSet('cyclePaths'),
      lanes: j['lanes'] as int? ?? 1,
      oncomingLanes: j['oncomingLanes'] as int? ?? 0,
      line: j['line'] == null ? LaneLine.onderbroken : _enumOf(LaneLine.values, j['line'], 'lijn'),
      centerLine: j['centerLine'] == null ? LaneLine.onderbroken : _enumOf(LaneLine.values, j['centerLine'], 'lijn'),
      shoulder: j['shoulder'] as bool? ?? false,
      cycleLane: j['cycleLane'] as bool? ?? false,
      suggestionLane: j['suggestionLane'] as bool? ?? false,
      driveways: armSet('driveways'),
      yard: j['erf'] as bool? ?? false,
      laneEnds: j['laneEnds'] == null ? null : _enumOf(RoadSide.values, j['laneEnds'], 'kant'),
      exit: j['exit'] as bool? ?? false,
      play: (j['play'] as num?)?.toDouble(),
    );
    s._check();
    return s;
  }

  void _check() {
    if (play != null && (play! <= 0 || play! > 1)) throw const FormatException('play moet tussen 0 en 1 liggen');
    if ((laneEnds != null || exit) && type != SceneType.weg) {
      throw const FormatException('laneEnds en exit horen bij type weg');
    }
    if (laneEnds != null && lanes < 2) throw const FormatException('laneEnds vraagt minstens 2 lanes');
    if ((cycleLane || suggestionLane) && type != SceneType.weg) {
      throw const FormatException('cycleLane en suggestionLane horen bij type weg, gebruik anders cyclePaths');
    }
    if (cycleLane && suggestionLane) throw const FormatException('kies cycleLane of suggestionLane');
    if (exit && (cycleLane || suggestionLane || laneEnds == RoadSide.rechts)) {
      throw const FormatException('exit gaat niet samen met een fietsstrook of laneEnds rechts');
    }
    if (exit && actors.any((a) => a.to == Arm.o && !a.oncoming && a.lane == lanes - 1 && a.pos > .3)) {
      throw const FormatException('wie de afrit neemt heeft pos 0.3 of lager nodig');
    }
    if (driveways.isNotEmpty) {
      if (type != SceneType.kruising || yard) {
        throw const FormatException('driveways horen bij type kruising zonder erf');
      }
      if (markings.any((m) => driveways.contains(m.arm)) || lights.any((l) => driveways.contains(l.arm))) {
        throw const FormatException('een uitrit heeft geen markering of verkeerslicht');
      }
      if (arms.difference(driveways).length < 2) throw const FormatException('naast de uitrit zijn 2 takken weg nodig');
    }
    if (yard && type == SceneType.rotonde) throw const FormatException('erf hoort bij type kruising of weg');
    if (type != SceneType.weg && arms.length < 2) throw const FormatException('scene heeft minstens 2 takken nodig');
    if (lanes < 1 || lanes > 4 || oncomingLanes < 0 || oncomingLanes > 2) {
      throw const FormatException('lanes 1-4, oncomingLanes 0-2');
    }
    final ids = actors.map((a) => a.id).toList();
    if (ids.toSet().length != ids.length) throw const FormatException('dubbele actor id');
    for (final a in actors) {
      for (final arm in [a.from, a.to, a.ring]) {
        if (arm != null && !arms.contains(arm)) throw FormatException('actor ${a.id}: tak ${arm.name} bestaat niet');
      }
      final ending = laneEnds == RoadSide.links ? 0 : lanes - 1;
      if (laneEnds != null && !a.oncoming && a.lane == ending && a.pos > .65) {
        throw FormatException('actor ${a.id}: de strook is daar al opgehouden, pos is hooguit 0.65');
      }
      final max = a.oncoming ? oncomingLanes : lanes;
      if (a.lane != null && (a.lane! < 0 || a.lane! >= max)) {
        throw FormatException('actor ${a.id}: lane bestaat niet');
      }
      if (a.toLane != null && (a.toLane! < 0 || a.toLane! >= max)) {
        throw FormatException('actor ${a.id}: toLane bestaat niet');
      }
    }
    final onArms = [
      ...signs.map((s) => s.arm),
      ...markings.map((m) => m.arm),
      ...lights.map((l) => l.arm),
      ...unpaved,
      ...cyclePaths,
      ...driveways,
    ];
    if (type != SceneType.weg && onArms.any((a) => !arms.contains(a))) {
      throw const FormatException('bord/markering/licht op een niet-bestaande tak');
    }
  }
}
