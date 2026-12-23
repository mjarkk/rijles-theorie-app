import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Reference frame for the [Glide]s inside, so scrolling does not move them.
class GlideArea extends SingleChildRenderObjectWidget {
  const GlideArea({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGlideArea();
}

class _RenderGlideArea extends RenderProxyBox {}

/// Slides its child to its new place when a rebuild puts it somewhere else in
/// the [GlideArea]. Needs a key that travels along.
class Glide extends StatefulWidget {
  const Glide({super.key, required this.child});
  final Widget child;

  @override
  State<Glide> createState() => _GlideState();
}

class _GlideState extends State<Glide> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);

  void _restart() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _GlideBox(
    progress: _controller,
    onMoved: MediaQuery.disableAnimationsOf(context) ? null : _restart,
    child: widget.child,
  );
}

class _GlideBox extends SingleChildRenderObjectWidget {
  const _GlideBox({required this.progress, required this.onMoved, required super.child});
  final Animation<double> progress;
  final VoidCallback? onMoved;

  @override
  _RenderGlide createRenderObject(BuildContext context) => _RenderGlide(progress, onMoved);

  @override
  void updateRenderObject(BuildContext context, _RenderGlide renderObject) => renderObject.onMoved = onMoved;
}

class _RenderGlide extends RenderProxyBox {
  _RenderGlide(this.progress, this.onMoved);
  final Animation<double> progress;
  VoidCallback? onMoved;

  Offset? _place;
  Offset _shift = Offset.zero;

  /// The controller restarts after the frame that shows the move, as painting
  /// may not trigger a repaint; until then the child is held in its old place.
  var _waiting = false;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    progress.addListener(_tick);
  }

  @override
  void detach() {
    progress.removeListener(_tick);
    super.detach();
  }

  void _tick() {
    _waiting = false;
    markNeedsPaint();
  }

  Offset get _delta => _waiting ? _shift : _shift * (1 - Curves.easeInOutCubic.transform(progress.value));

  @override
  void paint(PaintingContext context, Offset offset) {
    RenderObject? area = parent;
    while (area != null && area is! _RenderGlideArea) {
      area = area.parent;
    }
    final place = localToGlobal(Offset.zero, ancestor: area);
    final before = _place;
    if (before != null && before != place && onMoved != null) {
      _shift = before + _delta - place;
      _waiting = true;
      onMoved!();
    }
    _place = place;
    super.paint(context, offset + _delta);
  }
}
