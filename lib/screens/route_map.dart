import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../models/course.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/landscape.dart';
import '../widgets/today_card.dart';
import '../widgets/whole_words.dart';
import 'rounds.dart';

const _markerSize = 76.0;
const _labelGap = 10.0;
const _edge = 12.0;
const _boardTop = 14.0;

/// Between the middle of the parked car and the stop it waits for.
const _parkingGap = 66.0;

// Measured apart from the theme, so nothing may be left for it to fill in.
const _titleStyle = TextStyle(
  fontFamily: 'Overpass',
  fontSize: 15,
  fontWeight: FontWeight.w600,
  height: 1.2,
  letterSpacing: 0,
);
const _captionStyle = TextStyle(fontFamily: 'Overpass', fontSize: 13, height: 1.3, letterSpacing: 0);
const _labelPadding = EdgeInsets.symmetric(horizontal: 10, vertical: 6);

class RouteMapScreen extends StatefulWidget {
  const RouteMapScreen({super.key, required this.onOpenExam});
  final VoidCallback onOpenExam;

  @override
  State<RouteMapScreen> createState() => _RouteMapScreenState();
}

class _RouteMapScreenState extends State<RouteMapScreen> with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  final _headerKey = GlobalKey();
  final _targetKey = GlobalKey();

  /// -1 above the screen, 1 below it, 0 in view.
  final _targetSide = ValueNotifier(0);
  late final _drive = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
  late final Animation<double> _driven = CurvedAnimation(
    parent: _drive,
    // Waits for the finish screen to slide away.
    curve: const Interval(.2, 1, curve: Curves.easeInOut),
  );

  /// Index over all lessons; the number of lessons stands for the finish.
  int? _parkedAt;
  double _from = 0, _to = 0;

  _RouteLayout? _layout;
  var _headerHeight = 0.0;
  var _placed = false;

  /// The car has just set off and the map still has to scroll along.
  var _follow = false;

  double get _carAt => _from + (_to - _from) * _driven.value;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateSide);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    final next = app.nextLesson;
    final lessons = app.content.units.expand((u) => u.lessons).toList();
    final target = next == null ? lessons.length : lessons.indexOf(next);
    if (_parkedAt == target) return;
    if (_parkedAt == null || target < _parkedAt! || MediaQuery.disableAnimationsOf(context)) {
      _drive.value = 1;
      _from = _to = target.toDouble();
      _placed = false;
      _parkedAt = target;
    } else if (ModalRoute.isCurrentOf(context) ?? true) {
      _from = _parkedAt!.toDouble();
      _to = target.toDouble();
      _parkedAt = target;
      _drive.forward(from: 0);
      _follow = true;
    }
  }

  @override
  void dispose() {
    _drive.dispose();
    _scroll.dispose();
    _targetSide.dispose();
    super.dispose();
  }

  /// Top and height of the current stop inside the scrolled landscape.
  (double, double)? get _target {
    final box = _targetKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !_scroll.hasClients) return null;
    return (RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset, box.size.height);
  }

  double? get _targetScroll {
    if (_target case (final top, final height)) {
      final position = _scroll.position;
      // The first chapter's signboard belongs in view when it fits.
      if (_parkedAt == 0 && top + height < position.viewportDimension) return 0;
      final room = position.viewportDimension - _headerHeight - height;
      return (top - _headerHeight - room * .4).clamp(0, position.maxScrollExtent);
    }
    return null;
  }

  void _scrollToTarget(Duration duration) {
    final to = mounted ? _targetScroll : null;
    if (to == null) return;
    MediaQuery.disableAnimationsOf(context)
        ? _scroll.jumpTo(to)
        : _scroll.animateTo(to, duration: duration, curve: Curves.easeInOut);
  }

  void _updateSide() {
    if (_target case (final top, final height)) {
      final position = _scroll.position;
      _targetSide.value = top + height < position.pixels + _headerHeight + 20
          ? -1
          : top > position.pixels + position.viewportDimension - 40
          ? 1
          : 0;
    }
  }

  void _afterLayout(Duration _) {
    if (!mounted) return;
    final header = _headerKey.currentContext?.size?.height ?? 0;
    final grown = header - _headerHeight;
    if (grown.abs() > .5) {
      // The road starts below the card, so it would jump along with it.
      if (_placed && _scroll.offset > 0) _scroll.jumpTo(max(0, _scroll.offset + grown));
      setState(() => _headerHeight = header);
      return;
    }
    if (!_placed) {
      final to = _targetScroll;
      if (to == null) return;
      _scroll.jumpTo(to);
      setState(() => _placed = true);
    } else if (_follow) {
      _scrollToTarget(_drive.duration!);
    }
    _follow = false;
    _updateSide();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final units = app.content.units;
    final colors = LandscapeColors.of(context);
    WidgetsBinding.instance.addPostFrameCallback(_afterLayout);
    return ColoredBox(
      color: colors.grass,
      child: LayoutBuilder(
        builder: (context, box) {
          final scaler = MediaQuery.textScalerOf(context);
          var layout = _layout;
          if (layout == null || layout.width != box.maxWidth || layout.scaler != scaler) {
            layout = _layout = _RouteLayout(units, box.maxWidth, scaler);
            _placed = false;
          }
          return Stack(
            children: [
              // Shown once it stands at the current lesson, so it never flashes past.
              Opacity(
                opacity: _placed ? 1 : 0,
                child: SingleChildScrollView(
                  controller: _scroll,
                  child: Column(
                    children: [
                      for (final (i, unit) in units.indexed)
                        _UnitStretch(
                          number: i + 1,
                          unit: unit,
                          stretch: layout.stretches[i],
                          above: i == 0 ? _headerHeight : 0,
                          targetKey: _targetKey,
                          car: _driven,
                          carAt: () => _carAt,
                        ),
                      _Finish(
                        stretch: layout.finish,
                        targetKey: app.nextLesson == null ? _targetKey : null,
                        car: _driven,
                        carAt: () => _carAt,
                        onOpenExam: widget.onOpenExam,
                      ),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  key: _headerKey,
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                    child: TodayCard(onOpenExam: widget.onOpenExam, compact: box.maxHeight / scaler.scale(1) < 380),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: Center(
                  child: ValueListenableBuilder(
                    valueListenable: _targetSide,
                    builder: (context, side, _) => side == 0
                        ? const SizedBox()
                        : IntrinsicWidth(
                            child: RoadButton(
                              app.nextLesson == null ? 'Naar de finish' : 'Naar je les',
                              icon: side < 0 ? Icons.arrow_upward : Icons.arrow_downward,
                              onPressed: () => _scrollToTarget(const Duration(milliseconds: 600)),
                            ),
                          ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Where everything stands. Depends on the width and the text size only, so
/// finishing a lesson never moves the road.
class _RouteLayout {
  _RouteLayout(List<Unit> units, this.width, this.scaler) {
    final column = min(width, 560.0);
    final swing = min(column / 2 - _markerSize / 2 - _edge, 120.0);
    final longestWord = units
        .expand((u) => u.lessons)
        .map((l) => _measure(l.title, _titleStyle, double.infinity).minIntrinsicWidth)
        .reduce(max);
    final beside = longestWord + _labelPadding.horizontal <= _labelRoom(column, swing - _wobble.reduce(max));
    var index = 0;
    for (final unit in units) {
      stretches.add(beside ? _beside(unit, index, column, swing) : _below(unit, index, column));
      index += unit.lessons.length;
    }
    finish = _Stretch(first: index, x: width / 2, stops: [Offset(width / 2, 150)], labels: const [], height: 170);
  }

  final double width;
  final TextScaler scaler;
  final stretches = <_Stretch>[];
  late final _Stretch finish;

  static const _wobble = [0.0, 16.0, 6.0, 20.0, 10.0];

  double _labelRoom(double column, double swing) => column / 2 + swing - _markerSize / 2 - _labelGap - _edge;

  TextPainter _measure(String text, TextStyle style, double maxWidth) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout(maxWidth: maxWidth);

  /// Always counts the caption, which comes and goes.
  double _labelHeight(String title, double maxWidth) =>
      _measure(title, _titleStyle, maxWidth - _labelPadding.horizontal).height +
      _measure('B', _captionStyle, maxWidth).height +
      _labelPadding.vertical;

  /// Hairpins, with every label in the open side of its bend.
  _Stretch _beside(Unit unit, int first, double column, double swing) {
    final stops = <Offset>[];
    final labels = <Rect>[];
    var y = 0.0;
    var previous = 0.0;
    for (final (i, lesson) in unit.lessons.indexed) {
      final left = (first + i).isEven;
      final s = swing - _wobble[(first + i) % _wobble.length];
      final x = width / 2 + (left ? -s : s);
      final room = _labelRoom(column, s);
      final height = max(_labelHeight(lesson.title, room), _markerSize);
      y += i == 0 ? max(120, height / 2 + 84) : max(132, (previous + height) / 2 + 60);
      previous = height;
      stops.add(Offset(x, y));
      final from = x + (left ? 1 : -1) * (_markerSize / 2 + _labelGap);
      labels.add(Rect.fromLTRB(left ? from : from - room, y - height / 2, left ? from + room : from, y + height / 2));
    }
    return _Stretch(first: first, x: width / 2, stops: stops, labels: labels, height: y + max(84, previous / 2 + 30));
  }

  /// For large text: labels over the full width, under their stop.
  _Stretch _below(Unit unit, int first, double column) {
    final stops = <Offset>[];
    final labels = <Rect>[];
    var y = 120.0;
    for (final (i, lesson) in unit.lessons.indexed) {
      stops.add(Offset(width / 2 + ((first + i).isEven ? -44 : 44), y));
      final height = _labelHeight(lesson.title, column - 2 * _edge);
      labels.add(Rect.fromLTWH((width - column) / 2 + _edge, y + _markerSize / 2 + 6, column - 2 * _edge, height));
      y += _markerSize + height + 72;
    }
    return _Stretch(
      first: first,
      x: width / 2,
      stops: stops,
      labels: labels,
      height: labels.last.bottom + 30,
      below: true,
    );
  }
}

/// The road of one chapter, measured from the bottom of its signboard.
class _Stretch {
  _Stretch({
    required this.first,
    required this.x,
    required this.stops,
    required this.labels,
    required this.height,
    this.below = false,
  });

  /// Index over all lessons of the first stop.
  final int first;
  final double x;
  final List<Offset> stops;
  final List<Rect> labels;
  final double height;
  final bool below;

  RoadPath? _road;
  var _boardHeight = -1.0;

  RoadPath road(double boardHeight) {
    if (_road == null || _boardHeight != boardHeight) {
      _boardHeight = boardHeight;
      _road = RoadPath(
        x: x,
        straight: boardHeight,
        stops: [for (final s in stops) s.translate(0, boardHeight)],
        height: boardHeight + height,
      );
    }
    return _road!;
  }

  /// Where the car is on this stretch, or null when it is on another one.
  double? carDistance(RoadPath road, double at) {
    final lesson = at.floor(), part = at - lesson;
    double? parked(int i) => i >= first && i < first + stops.length ? road.stopAt[i - first] - _parkingGap : null;
    switch ((parked(lesson), parked(lesson + 1))) {
      case (final here?, _) when part == 0:
        return here;
      case (final here?, final next?):
        return here + (next - here) * part;
      case (final here?, null) when part < .5:
        return here + (road.length - here) * part * 2;
      case (null, final next?) when part >= .5:
        return next * (part - .5) * 2;
      default:
        return null;
    }
  }
}

class _GroundPainter extends CustomPainter {
  _GroundPainter(this.stretch, this.colors, this.scenery, {this.finish = false});
  final _Stretch stretch;
  final LandscapeColors colors;
  final Scenery scenery;
  final bool finish;

  @override
  void paint(Canvas canvas, Size size) {
    final board = size.height - stretch.height;
    final road = stretch.road(board);
    LandscapePainter(
      road: road,
      colors: colors,
      seed: stretch.first + 7,
      scenery: scenery,
      keepClear: [
        for (final l in stretch.labels) l.translate(0, board),
        if (!finish)
          for (final s in stretch.stops) Rect.fromCircle(center: s.translate(0, board), radius: _markerSize / 2),
      ],
      ditchAt: scenery == Scenery.polder || scenery == Scenery.bulbs ? board + 26 : null,
      finishAt: finish ? road.stopAt.last - 26 : null,
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_GroundPainter old) => old.stretch != stretch || old.colors != colors;
}

class _CarPainter extends CustomPainter {
  _CarPainter(this.stretch, this.at, {required this.night, required super.repaint});
  final _Stretch stretch;
  final double Function() at;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    final board = size.height - stretch.height;
    final road = stretch.road(board);
    final distance = stretch.carDistance(road, at());
    if (distance == null) return;
    // Under the signboard the car is out of sight.
    canvas.clipRect(Rect.fromLTRB(0, board, size.width, size.height));
    final place = road.at(distance);
    paintLearnerCar(canvas, place.position, place.angle, lights: night);
  }

  @override
  bool shouldRepaint(_CarPainter old) => old.stretch != stretch || old.night != night;
}

class _UnitStretch extends StatelessWidget {
  const _UnitStretch({
    required this.number,
    required this.unit,
    required this.stretch,
    required this.above,
    required this.targetKey,
    required this.car,
    required this.carAt,
  });
  final int number;
  final Unit unit;
  final _Stretch stretch;

  /// Room for what floats over the top of the map.
  final double above;
  final GlobalKey targetKey;
  final Listenable car;
  final double Function() carAt;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final next = app.nextLesson;
    final colors = LandscapeColors.of(context);
    final done = unit.lessons.where(app.lessonDone).length;
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _GroundPainter(stretch, colors, Scenery.values[(number - 1) % Scenery.values.length]),
            ),
          ),
        ),
        Column(
          children: [
            SizedBox(height: above),
            Centered(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(_edge, _boardTop, _edge, 0),
                child: _ChapterBoard(number: number, unit: unit, done: done),
              ),
            ),
            SizedBox(
              height: stretch.height,
              child: Stack(
                children: [
                  for (final (i, lesson) in unit.lessons.indexed)
                    _place(
                      i,
                      _LessonStop(
                        lesson: lesson,
                        state: _stateOf(app, i, isNext: lesson == next),
                        score: app.progress.lessons[lesson.id],
                        opener: i == 0 ? null : unit.lessons[i - 1],
                        side: stretch.below
                            ? _LabelSide.below
                            : stretch.stops[i].dx < stretch.x
                            ? _LabelSide.right
                            : _LabelSide.left,
                        markerX: stretch.stops[i].dx - stretch.labels[i].left,
                      ),
                      key: lesson == next ? targetKey : null,
                    ),
                ],
              ),
            ),
          ],
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _CarPainter(stretch, carAt, night: colors.night, repaint: car),
              ),
            ),
          ),
        ),
      ],
    );
  }

  _StopState _stateOf(AppState app, int i, {required bool isNext}) {
    final score = app.progress.lessons[unit.lessons[i].id];
    if (score != null) return score == 100 ? _StopState.perfect : _StopState.done;
    if (isNext) return _StopState.next;
    return app.lessonOpen(unit, i) ? _StopState.open : _StopState.locked;
  }

  Widget _place(int i, Widget child, {Key? key}) {
    final stop = stretch.stops[i];
    final label = stretch.labels[i];
    if (stretch.below) {
      return Positioned(
        left: label.left,
        width: label.width,
        top: stop.dy - _markerSize / 2,
        child: KeyedSubtree(key: key, child: child),
      );
    }
    return Positioned(
      left: min(stop.dx - _markerSize / 2, label.left),
      width: label.width + _labelGap + _markerSize,
      top: label.top - 20,
      height: label.height + 40,
      child: Align(
        alignment: stop.dx < stretch.x ? Alignment.centerLeft : Alignment.centerRight,
        child: KeyedSubtree(key: key, child: child),
      ),
    );
  }
}

class _ChapterBoard extends StatelessWidget {
  const _ChapterBoard({required this.number, required this.unit, required this.done});
  final int number;
  final Unit unit;
  final int done;

  static const _title = TextStyle(
    fontFamily: 'Overpass',
    color: Colors.white,
    fontSize: 19,
    fontWeight: FontWeight.w800,
    height: 1.25,
    letterSpacing: 0,
  );

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    container: true,
    label: 'Hoofdstuk $number: ${unit.title}. $done van ${unit.lessons.length} lessen gedaan.',
    excludeSemantics: true,
    child: SignBoard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LargeText(child: WholeWords('$number  ${unit.title}', style: _title)),
          const SizedBox(height: 2),
          DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.3, letterSpacing: 0),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [Text(unit.subtitle), Text('$done/${unit.lessons.length}')],
            ),
          ),
        ],
      ),
    ),
  );
}

enum _StopState { done, perfect, next, open, locked }

enum _LabelSide { left, right, below }

class _LessonStop extends StatefulWidget {
  const _LessonStop({
    required this.lesson,
    required this.state,
    required this.score,
    required this.opener,
    required this.side,
    required this.markerX,
  });
  final Lesson lesson;
  final _StopState state;
  final int? score;
  final Lesson? opener;
  final _LabelSide side;

  /// Middle of the marker, for labels below it.
  final double markerX;

  @override
  State<_LessonStop> createState() => _LessonStopState();
}

class _LessonStopState extends State<_LessonStop> {
  var _down = false;

  void _tap() {
    if (widget.state != _StopState.locked) return openLesson(context, widget.lesson);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Doe eerst "${widget.opener!.title}", dan gaat deze les open.')));
  }

  @override
  Widget build(BuildContext context) {
    final caption = switch (widget.state) {
      _StopState.done || _StopState.perfect => 'Beste score ${widget.score}%',
      _StopState.next => 'Volgende les',
      _ => null,
    };
    final marker = AnimatedScale(
      scale: _down ? .92 : 1,
      duration: const Duration(milliseconds: 80),
      child: _Marker(widget.state),
    );
    final label = _Label(widget.lesson.title, caption, strong: widget.state == _StopState.next);
    return Semantics(
      container: true,
      button: true,
      label:
          '${widget.lesson.title}, ${switch (widget.state) {
            _StopState.locked => 'op slot tot je "${widget.opener!.title}" hebt gedaan',
            _StopState.open => 'open',
            _ => caption!.toLowerCase(),
          }}',
      onTap: _tap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _tap())},
        child: GestureDetector(
          onTap: _tap,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: FocusRing(
            child: switch (widget.side) {
              _LabelSide.right => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  marker,
                  const SizedBox(width: _labelGap),
                  Flexible(child: label),
                ],
              ),
              _LabelSide.left => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: label),
                  const SizedBox(width: _labelGap),
                  marker,
                ],
              ),
              _LabelSide.below => Column(
                children: [
                  LayoutBuilder(
                    builder: (context, box) => Align(
                      alignment: Alignment((widget.markerX * 2 - box.maxWidth) / (box.maxWidth - _markerSize), 0),
                      child: marker,
                    ),
                  ),
                  const SizedBox(height: 6),
                  label,
                ],
              ),
            },
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.title, this.caption, {required this.strong});
  final String title;
  final String? caption;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    return Container(
      padding: _labelPadding,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(10),
        border: strong ? Border.all(color: c.ink, width: 2, strokeAlign: BorderSide.strokeAlignOutside) : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            textWidthBasis: TextWidthBasis.longestLine,
            style: _titleStyle.copyWith(color: c.ink),
          ),
          if (caption != null) Text(caption!, style: _captionStyle.copyWith(color: c.muted)),
        ],
      ),
    );
  }
}

class _Marker extends StatelessWidget {
  const _Marker(this.state);
  final _StopState state;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    if (state == _StopState.next) {
      return const SizedBox.square(
        dimension: _markerSize,
        child: CustomPaint(
          painter: PriorityDiamond(),
          child: Icon(Icons.play_arrow_rounded, size: 34, color: RoadColors.onYellow),
        ),
      );
    }
    final (fill, icon, color) = switch (state) {
      _StopState.done => (c.good, Icons.check_rounded, Colors.white),
      _StopState.perfect => (c.good, Icons.star_rounded, Colors.white),
      _StopState.open => (c.signBlue, Icons.play_arrow_rounded, Colors.white),
      _ => (c.line, Icons.lock_rounded, c.muted),
    };
    return Container(
      width: _markerSize,
      height: _markerSize,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(shape: BoxShape.circle, color: c.card),
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
        child: Icon(icon, size: 34, color: color),
      ),
    );
  }
}

/// Sign B1, voorrangsweg.
class PriorityDiamond extends CustomPainter {
  const PriorityDiamond();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..rotate(pi / 4);
    final side = size.shortestSide * .74;
    for (final (inset, radius, color) in [
      (0.0, 9.0, RoadColors.onYellow),
      (1.5, 8.0, Colors.white),
      (7.0, 4.0, const Color(0xFFFFC917)),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: side - 2 * inset, height: side - 2 * inset),
          Radius.circular(radius),
        ),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(PriorityDiamond old) => false;
}

class _Finish extends StatelessWidget {
  const _Finish({
    required this.stretch,
    required this.targetKey,
    required this.car,
    required this.carAt,
    required this.onOpenExam,
  });
  final _Stretch stretch;
  final GlobalKey? targetKey;
  final Listenable car;
  final double Function() carAt;
  final VoidCallback onOpenExam;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final colors = LandscapeColors.of(context);
    final left = app.content.units.expand((u) => u.lessons).where((l) => !app.lessonDone(l)).length;
    return ColoredBox(
      color: colors.grass,
      child: Column(
        key: targetKey,
        children: [
          SizedBox(
            height: stretch.height,
            width: double.infinity,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _GroundPainter(stretch, colors, Scenery.village, finish: true),
                foregroundPainter: _CarPainter(stretch, carAt, night: colors.night, repaint: car),
              ),
            ),
          ),
          Centered(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(_edge, 0, _edge, 0),
              child: RoadCard(
                onTap: onOpenExam,
                child: Row(
                  children: [
                    const Icon(Icons.sports_score, size: 40),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Finish: proefexamen',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            left == 0
                                ? 'Alle lessen gedaan. Kijk of je er klaar voor bent.'
                                : 'Nog $left ${left == 1 ? 'les' : 'lessen'} te gaan. Eerder proberen mag altijd.',
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 88),
        ],
      ),
    );
  }
}
