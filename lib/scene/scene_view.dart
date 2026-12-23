import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/scene.dart';
import '../widgets/common.dart';
import 'actor_painter.dart';
import 'ground_painter.dart';
import 'scene_colors.dart';
import 'scene_geometry.dart';
import 'scene_text.dart';

export 'scene_text.dart';

/// Loads the sign pictures of a coming question, so they do not pop up after the drawing.
Future<void> precacheScene(BuildContext context, Scene? scene) => Future.wait([
  for (final code in {...?scene?.signs.map((s) => s.code)})
    precacheImage(_signImage(code), context, onError: (_, _) {}),
]);

AssetImage _signImage(String code) => AssetImage('assets/signs/$code.png');

/// A traffic situation from above. Takes the full width it is offered, or less when the height is limited.
class SceneView extends StatefulWidget {
  const SceneView({
    super.key,
    required this.scene,
    this.onActorTap,
    this.selectedActor,
    this.correctActor,
    this.wrongActor,
    this.signLabel,
  });

  final Scene scene;
  final void Function(String actorId)? onActorTap;
  final String? selectedActor;
  final String? correctActor;
  final String? wrongActor;

  /// Words for a sign code, for screen readers.
  final SignLabel? signLabel;

  @override
  State<SceneView> createState() => _SceneViewState();
}

class _SceneViewState extends State<SceneView> with TickerProviderStateMixin {
  static const _minTap = 48.0;

  /// Runs once from 0 to 1 while everybody drives; null for a still picture.
  AnimationController? _clock;
  SceneGeometry? _geometry;
  ScrollPosition? _scroll;
  var _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _startClock();
  }

  void _startClock() {
    _clock?.dispose();
    _clock = widget.scene.play == null
        ? null
        : (AnimationController(vsync: this, duration: const Duration(seconds: 3))
            ..addStatusListener((status) => setState(() {})));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_afterLayout);
      _scroll = scroll?..addListener(_afterLayout);
    }
    _afterLayout();
  }

  @override
  void didUpdateWidget(SceneView old) {
    super.didUpdateWidget(old);
    if (old.scene == widget.scene) return;
    _geometry = null;
    _startClock();
    _afterLayout();
  }

  @override
  void dispose() {
    _scroll?.removeListener(_afterLayout);
    _clock?.dispose();
    super.dispose();
  }

  void _afterLayout() {
    if (_clock != null) WidgetsBinding.instance.addPostFrameCallback((_) => _playWhenVisible());
  }

  void _playWhenVisible() {
    final clock = _clock;
    if (!mounted || clock == null || clock.isCompleted) return;
    if (_reducedMotion) {
      clock.value = 1;
    } else if (!_onScreen) {
      clock.stop();
    } else if (!clock.isAnimating) {
      clock.forward();
    }
  }

  bool get _onScreen {
    final box = context.findRenderObject();
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || viewport is! RenderBox) return true;
    final place = box.localToGlobal(Offset.zero, ancestor: viewport) & box.size;
    return place.overlaps(Offset.zero & viewport.size);
  }

  /// Small pictures get relatively larger labels and signs.
  SceneGeometry _geometryFor(double width) {
    final zoom = width < 290 ? 1.2 : 1.0;
    final known = _geometry;
    if (known != null && known.zoom == zoom) return known;
    return _geometry = SceneGeometry(widget.scene, zoom: zoom);
  }

  double get _time => _clock?.value ?? 1;

  @override
  Widget build(BuildContext context) {
    final size = (_geometry ?? _geometryFor(double.infinity)).size;
    return Align(
      heightFactor: 1,
      child: AspectRatio(
        aspectRatio: size.aspectRatio,
        child: LayoutBuilder(builder: (context, box) => _picture(context, _geometryFor(box.maxWidth), box.maxWidth)),
      ),
    );
  }

  Widget _picture(BuildContext context, SceneGeometry g, double width) {
    final k = width / g.size.width;
    final onTap = widget.onActorTap;
    Rect px(Rect r) => Rect.fromLTRB(r.left * k, r.top * k, r.right * k, r.bottom * k);
    final clock = _clock;
    return RepaintBoundary(
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        image: true,
        label: widget.signLabel == null ? describeScene(g.scene) : describeScene(g.scene, signLabel: widget.signLabel!),
        child: GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTapUp: onTap == null
              ? null
              : (d) {
                  final id = actorAt(g.actorsAt(_time), d.localPosition / k, minTap: _minTap / k);
                  if (id != null) onTap(id);
                },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(child: CustomPaint(painter: _GroundPainter(g))),
                ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ActorsPainter(
                      g,
                      clock,
                      selected: widget.selectedActor,
                      correct: widget.correctActor,
                      wrong: widget.wrongActor,
                      fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                    ),
                  ),
                ),
                for (final s in g.signs) Positioned.fromRect(rect: px(s.rect), child: _Sign(s.code)),
                if (onTap != null)
                  for (final a in g.end.actors)
                    Positioned.fromRect(
                      rect: px(a.tapArea(_minTap / k)),
                      child: Semantics(
                        container: true,
                        button: true,
                        selected: a.actor.id == widget.selectedActor,
                        label: describeActor(g.scene, a.actor),
                        onTap: () => onTap(a.actor.id),
                      ),
                    ),
                if (clock != null && clock.isCompleted && !_reducedMotion)
                  Align(
                    alignment: _quietCorner(g),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: IconButton.filled(
                        onPressed: () => clock.forward(from: 0),
                        icon: const Icon(Icons.replay),
                        tooltip: 'Opnieuw afspelen',
                        style: ButtonStyle(
                          minimumSize: const WidgetStatePropertyAll(Size.square(_minTap)),
                          backgroundColor: const WidgetStatePropertyAll(ink),
                          foregroundColor: const WidgetStatePropertyAll(Colors.white),
                          side: WidgetStateProperty.resolveWith(
                            (states) => states.contains(WidgetState.focused)
                                ? const BorderSide(color: Color(0xFFFFC917), width: 4)
                                : const BorderSide(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The corner where the replay button hides least of the picture.
  static Alignment _quietCorner(SceneGeometry g) {
    const reach = 19.0;
    double hidden(Alignment corner) {
      final area = Rect.fromLTWH(
        corner.x < 0 ? 0 : g.size.width - reach,
        corner.y < 0 ? 0 : g.size.height - reach,
        reach,
        reach,
      );
      return [
        for (final s in g.signs) s.rect,
        for (final l in g.lights) l.rect,
        for (final a in g.end.actors) ...[a.bounds, a.label],
      ].where(area.overlaps).length.toDouble();
    }

    const corners = [Alignment.bottomRight, Alignment.bottomLeft, Alignment.topRight, Alignment.topLeft];
    return corners.reduce((a, b) => hidden(b) < hidden(a) ? b : a);
  }
}

class _Sign extends StatelessWidget {
  const _Sign(this.code);

  final String code;

  @override
  Widget build(BuildContext context) => Image(
    image: _signImage(code),
    fit: BoxFit.contain,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => SignFallback(code),
  );
}

class _GroundPainter extends CustomPainter {
  _GroundPainter(this.g);

  final SceneGeometry g;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..scale(size.width / g.size.width);
    paintGround(canvas, g);
    for (final a in g.actors) {
      paintRails(canvas, a.rails);
    }
  }

  @override
  bool shouldRepaint(_GroundPainter old) => old.g != g;
}

class _ActorsPainter extends CustomPainter {
  _ActorsPainter(this.g, this.clock, {this.selected, this.correct, this.wrong, this.fontFamily})
    : super(repaint: clock);

  final SceneGeometry g;
  final ValueListenable<double>? clock;
  final String? selected, correct, wrong, fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..scale(size.width / g.size.width);
    final colors = actorColors(g.scene);
    final actors = paintOrder(g.actorsAt(clock?.value ?? 1));
    for (final a in actors) {
      paintRoute(canvas, a, colors[a.actor.id]!, g.uiScale);
    }
    // All halos lie below all bodies, the right answer on top: neighbours must not cover it.
    for (final (id, color) in [(selected, haloSelected), (wrong, haloWrong), (correct, haloCorrect)]) {
      for (final a in actors.where((a) => a.actor.id == id)) {
        paintHalo(canvas, a, color);
      }
    }
    for (final a in actors) {
      paintActor(canvas, a, colors[a.actor.id]!);
    }
    for (final l in g.lights) {
      paintLight(canvas, l);
    }
    for (final a in actors) {
      paintLabel(canvas, a, colors[a.actor.id]!, g.uiScale, fontFamily);
    }
    for (final a in actors.where((a) => a.actor.id == correct || a.actor.id == wrong)) {
      paintBadge(canvas, g, actors, a, right: a.actor.id == correct);
    }
  }

  @override
  bool shouldRepaint(_ActorsPainter old) =>
      old.g != g ||
      old.clock != clock ||
      old.selected != selected ||
      old.correct != correct ||
      old.wrong != wrong ||
      old.fontFamily != fontFamily;
}
