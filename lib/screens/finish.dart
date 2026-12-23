import 'dart:math';

import 'package:flutter/material.dart';

import '../scene/scene_colors.dart' as scene;
import '../state/app_state.dart';
import '../state/streak.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/question_view.dart';
import 'lesson.dart';

class FinishScreen extends StatefulWidget {
  const FinishScreen({
    super.key,
    required this.title,
    required this.isLesson,
    required this.reward,
    required this.correct,
    required this.total,
  });

  /// Name of the lesson or practice round.
  final String title;
  final bool isLesson;
  final Reward reward;
  final int correct;
  final int total;

  @override
  State<FinishScreen> createState() => _FinishScreenState();
}

class _FinishScreenState extends State<FinishScreen> with SingleTickerProviderStateMixin {
  late final _show = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));
  late final Animation<double> _drive = _part(0, 0.42, Curves.easeOutCubic);
  late final Animation<double> _count = _part(0.32, 0.62, Curves.easeOut);

  Animation<double> _part(double from, double to, [Curve curve = Curves.easeOut]) =>
      _show.drive(CurveTween(curve: Interval(from, min(1, to), curve: curve)));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _show.value = 1;
    } else if (_show.isDismissed) {
      _show.forward();
    }
  }

  @override
  void dispose() {
    _show.dispose();
    super.dispose();
  }

  void _again() {
    final questions = AppScope.read(context).dueQuestions();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => LessonScreen(title: 'Slim herhalen', questions: questions),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final due = app.dueCount;
    final reviewNext = due > 0 && app.nextStep == NextStep.review;
    // After a lesson the route goes on, unless the backlog comes first.
    final offerRound = due > 0 && (reviewNext || !widget.isLesson);
    final done = Navigator.of(context).pop;
    final parts = [
      _Appear(_part(0.28, 0.42), child: _headline(context)),
      _Appear(_part(0.32, 0.46), child: _km(context, app)),
      _Appear(_part(0.52, 0.66), child: _streak(context, app)),
      for (final (i, notice) in _notices(context, offerRound ? due : 0).indexed)
        _Appear(_part(0.64 + i * 0.12, 0.78 + i * 0.12), child: notice),
    ];
    final road = ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: 3.3,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: CustomPaint(painter: _FinishLine(_drive, party: widget.correct == widget.total ? _count : null)),
        ),
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: isLowAndWide(context)
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _column([road, parts.first])),
                        Expanded(child: _column(parts.skip(1).toList())),
                      ],
                    )
                  : Center(child: Centered(child: _column([road, ...parts]))),
            ),
            BottomBar(
              child: Row(
                children: [
                  if (offerRound) ...[
                    Expanded(
                      flex: 3,
                      child: RoadButton(
                        'Nog een ronde',
                        tone: reviewNext ? ButtonTone.blue : ButtonTone.plain,
                        autofocus: reviewNext,
                        onPressed: _again,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: RoadButton(
                      'Verder',
                      tone: reviewNext ? ButtonTone.plain : ButtonTone.blue,
                      autofocus: !reviewNext,
                      onPressed: done,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _column(List<Widget> children) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, child) in children.indexed) ...[if (i > 0) const SizedBox(height: 14), child],
      ],
    ),
  );

  Widget _headline(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final perfect = widget.correct == widget.total;
    return Semantics(
      container: true,
      liveRegion: true,
      header: true,
      child: Column(
        children: [
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: TextStyle(color: RoadColors.of(context).muted, fontSize: 15, fontWeight: FontWeight.w600),
          ),
          Text(
            perfect ? 'Foutloos gereden!' : (widget.isLesson ? 'Les gehaald' : 'Ronde klaar'),
            textAlign: TextAlign.center,
            style: text.headlineMedium,
          ),
          const SizedBox(height: 2),
          Text(
            '${widget.correct} van de ${widget.total} in één keer goed',
            textAlign: TextAlign.center,
            style: text.bodyLarge,
          ),
        ],
      ),
    );
  }

  Widget _km(BuildContext context, AppState app) {
    final km = widget.reward.km;
    final goal = app.progress.dailyGoal;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$km kilometer erbij. ${app.kmToday} van $goal kilometer vandaag.',
      child: AnimatedBuilder(
        animation: _count,
        builder: (context, _) {
          final shown = (km * _count.value).round();
          final today = max(0, app.kmToday - km + shown);
          return Column(
            children: [
              Text(
                '+$shown km',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontSize: 34, height: 1.1, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
              const SizedBox(height: 4),
              RoadProgress(today / goal, color: today >= goal ? RoadColors.of(context).good : null),
              const SizedBox(height: 4),
              Text(
                '$today van $goal km vandaag',
                style: TextStyle(color: RoadColors.of(context).muted, fontWeight: FontWeight.w600),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _streak(BuildContext context, AppState app) => Column(
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.local_fire_department, size: 30, color: RoadColors.flame),
          const SizedBox(width: 6),
          Flexible(child: Text('${dagen(widget.reward.streak)} op rij', style: Theme.of(context).textTheme.titleLarge)),
        ],
      ),
      const SizedBox(height: 8),
      WeekStrip(app: app, pop: widget.reward.firstToday ? _part(0.6, 0.8, Curves.elasticOut) : null),
    ],
  );

  List<Widget> _notices(BuildContext context, int due) {
    final c = RoadColors.of(context);
    return [
      if (widget.reward.goalReached) _Notice(Icons.flag, 'Dagdoel gehaald', c.goodMark),
      if (widget.reward.freezeEarned)
        _Notice(Icons.build_circle, 'Pechhulp verdiend: die redt je streak als je een dag mist', c.selectedMark),
      if (due > 0)
        Text(
          due == 1 ? 'Er staat nog 1 vraag klaar om te herhalen.' : 'Er staan nog $due vragen klaar om te herhalen.',
          textAlign: TextAlign.center,
          style: TextStyle(color: c.muted),
        ),
    ];
  }
}

/// The last seven days, today last.
class WeekStrip extends StatelessWidget {
  const WeekStrip({super.key, required this.app, this.pop});
  final AppState app;

  /// Scales today's mark in.
  final Animation<double>? pop;

  static const _letters = ['m', 'd', 'w', 'd', 'v', 'z', 'z'];

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    final days = [for (var i = 6; i >= 0; i--) addDays(app.today, -i)];
    final active = days.where(app.progress.kmByDay.containsKey).length;
    final frozen = days.where(app.progress.frozenDays.contains).length;
    return Semantics(
      excludeSemantics: true,
      label:
          'Afgelopen 7 dagen: $active geoefend'
          '${frozen == 0 ? '' : ', $frozen gered door pechhulp'}',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final day in days)
            Column(
              children: [
                Text(
                  _letters[DateTime.parse(day).weekday - 1],
                  style: TextStyle(
                    fontSize: 13,
                    color: day == app.today ? c.ink : c.muted,
                    fontWeight: day == app.today ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                switch (pop) {
                  final pop? when day == app.today => ScaleTransition(scale: pop, child: _mark(c, day)),
                  _ => _mark(c, day),
                },
              ],
            ),
        ],
      ),
    );
  }

  Widget _mark(RoadColors c, String day) {
    final active = app.progress.kmByDay.containsKey(day);
    final frozen = app.progress.frozenDays.contains(day);
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active
            ? c.yellow
            : frozen
            ? c.signBlue
            : null,
        border: active || frozen ? null : Border.all(color: c.control, width: 2),
      ),
      child: active
          ? const Icon(Icons.check_rounded, size: 22, color: RoadColors.onYellow)
          : frozen
          ? const Icon(Icons.build_rounded, size: 17, color: Colors.white)
          : null,
    );
  }
}

class _Appear extends StatelessWidget {
  const _Appear(this.animation, {required this.child});
  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: animation,
    alwaysIncludeSemantics: true,
    child: SlideTransition(
      position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(animation),
      child: child,
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.icon, this.text, this.color);
  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => RoadCard(
    borderColor: color,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
      ],
    ),
  );
}

/// The learner's car crossing a finish line, seen from above like the drawings.
class _FinishLine extends CustomPainter {
  _FinishLine(this.drive, {this.party}) : super(repaint: Listenable.merge([drive, party]));
  final Animation<double> drive;

  /// Paper scraps, for a round without mistakes.
  final Animation<double>? party;

  static const _scraps = [scene.learner, Color(0xFFFFC917), Color(0xFF0B57B0), Color(0xFFC8202B), Colors.white];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final road = Rect.fromLTWH(0, h * 0.2, w, h * 0.6);
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = scene.grass)
      ..drawRect(road, Paint()..color = scene.asphalt);
    final white = Paint()..color = Colors.white;
    for (final y in [road.top + 3, road.bottom - 5]) {
      canvas.drawRect(Rect.fromLTWH(0, y, w, 2), white);
    }
    final finish = w * 0.6;
    for (var x = 8.0; x < w; x += 34) {
      if (x + 18 < finish - 4 || x > finish + 28) {
        canvas.drawRect(Rect.fromLTWH(x, road.center.dy - 1.5, 18, 3), white);
      }
    }
    final square = (road.height - 12) / 6;
    final black = Paint()..color = scene.ink;
    for (var row = 0; row < 6; row++) {
      for (var col = 0; col < 2; col++) {
        canvas.drawRect(
          Rect.fromLTWH(finish + col * square, road.top + 6 + row * square, square, square),
          (row + col).isEven ? black : white,
        );
      }
    }
    _car(canvas, Offset(-0.2 * w + drive.value * w * 1.05, road.center.dy + road.height * 0.22), road.height * 0.32);
    final scraps = party?.value ?? 0;
    if (scraps > 0) _confetti(canvas, Offset(finish, road.center.dy), size, scraps);
  }

  void _car(Canvas canvas, Offset center, double width) {
    final length = width * 2;
    RRect part(double from, double to, double inset, double radius) => RRect.fromLTRBR(
      center.dx - length / 2 + from * length,
      center.dy - width / 2 + inset * width,
      center.dx - length / 2 + to * length,
      center.dy + width / 2 - inset * width,
      Radius.circular(radius),
    );
    final glass = Paint()..color = scene.ink;
    canvas
      ..drawRRect(part(0, 1, 0, width * 0.3).shift(const Offset(0, 2)), Paint()..color = Colors.black26)
      ..drawRRect(part(0, 1, 0, width * 0.3), Paint()..color = scene.learner)
      ..drawRRect(part(0.1, 0.22, 0.14, 2), glass)
      ..drawRRect(part(0.6, 0.75, 0.1, 3), glass);
    final lamp = Paint()..color = const Color(0xFFFFF3B0);
    for (final side in [-1, 1]) {
      canvas.drawCircle(center + Offset(length * 0.47, side * width * 0.32), width * 0.08, lamp);
    }
  }

  void _confetti(Canvas canvas, Offset from, Size size, double t) {
    final random = Random(3);
    for (var i = 0; i < 26; i++) {
      final angle = random.nextDouble() * 2 * pi;
      final reach = size.width * (0.12 + random.nextDouble() * 0.3);
      final at = from + Offset(cos(angle) * reach * t, sin(angle) * reach * 0.45 * t + size.height * 0.15 * t * t);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(angle + t * 4)
        ..drawRect(const Rect.fromLTWH(-3, -2, 6, 4), Paint()..color = _scraps[i % _scraps.length])
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_FinishLine old) => old.drive != drive || old.party != party;
}
