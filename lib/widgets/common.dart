import 'package:flutter/material.dart';

import '../theme.dart';

class SignImage extends StatelessWidget {
  const SignImage(this.code, {super.key, this.size = 96, this.label});
  final String code;
  final double size;

  /// Read out by screen readers. Leave null when the name is the answer.
  final String? label;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/signs/$code.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.medium,
    semanticLabel: label ?? 'Verkeersbord $code',
    errorBuilder: (_, _, _) => SizedBox.square(dimension: size, child: SignFallback(code)),
  );
}

/// Stands in for a sign whose picture is missing.
class SignFallback extends StatelessWidget {
  const SignFallback(this.code, {super.key});
  final String code;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: RoadColors.signPlate,
      border: Border.all(color: RoadColors.onYellow, width: 2),
      borderRadius: BorderRadius.circular(6),
    ),
    child: FittedBox(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Text(
          code,
          style: const TextStyle(color: RoadColors.onYellow, fontWeight: FontWeight.w800),
        ),
      ),
    ),
  );
}

/// White card behind one or more signs.
class SignPlate extends StatelessWidget {
  const SignPlate({super.key, required this.child, this.padding = const EdgeInsets.all(12), this.radius = 16});
  final Widget child;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: RoadColors.signPlate,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: RoadColors.of(context).line, width: 2),
    ),
    child: child,
  );
}

/// Ring around [child] while something in it has keyboard focus. Drawn outside
/// the child, so nothing shifts.
class FocusRing extends StatefulWidget {
  const FocusRing({super.key, required this.child, this.radius = 16});
  final Widget child;
  final double radius;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  var _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_modeChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_modeChanged);
    super.dispose();
  }

  void _modeChanged(FocusHighlightMode _) {
    if (_focused) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final show = _focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (v) => setState(() => _focused = v),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          boxShadow: [
            if (show) ...[
              BoxShadow(color: RoadColors.of(context).ink, spreadRadius: 5),
              BoxShadow(color: Theme.of(context).colorScheme.surface, spreadRadius: 2),
            ],
          ],
        ),
        child: widget.child,
      ),
    );
  }
}

enum ButtonTone { blue, good, bad, yellow, plain, danger }

/// Chunky button that sinks onto its edge when pressed.
class RoadButton extends StatefulWidget {
  const RoadButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.tone = ButtonTone.blue,
    this.icon,
    this.autofocus = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final ButtonTone tone;
  final IconData? icon;
  final bool autofocus;

  @override
  State<RoadButton> createState() => _RoadButtonState();
}

class _RoadButtonState extends State<RoadButton> {
  var _down = false;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // InkWell.autofocus loses out when this button replaces a focused one: that
    // one still holds the focus while this is being built.
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    final enabled = widget.onPressed != null;
    final outlined = widget.tone == ButtonTone.plain || widget.tone == ButtonTone.danger;
    final (face, edge, text) = !enabled
        ? (c.line, c.line, c.muted)
        : switch (widget.tone) {
            ButtonTone.blue => (c.signBlue, c.signBlueEdge, Colors.white),
            ButtonTone.good => (c.good, c.goodEdge, Colors.white),
            ButtonTone.bad => (c.bad, c.badEdge, Colors.white),
            ButtonTone.yellow => (c.yellow, c.yellowEdge, RoadColors.onYellow),
            ButtonTone.plain => (c.card, c.line, c.ink),
            ButtonTone.danger => (c.card, c.badMark, c.badText),
          };
    const depth = 4.0;
    final label = Text(
      widget.label,
      textAlign: TextAlign.center,
      style: TextStyle(color: text, fontSize: 17, fontWeight: FontWeight.w800, height: 1.2),
    );
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      child: FocusRing(
        radius: 14,
        child: Padding(
          padding: EdgeInsets.only(top: _down ? depth : 0, bottom: _down ? 0 : depth),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: face,
              borderRadius: BorderRadius.circular(14),
              border: outlined ? Border.all(color: edge, width: 2) : null,
              boxShadow: [if (enabled && !_down) BoxShadow(color: edge, offset: const Offset(0, depth))],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                focusNode: _focus,
                borderRadius: BorderRadius.circular(14),
                onTap: widget.onPressed,
                onHighlightChanged: (v) => setState(() => _down = v),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.icon != null) ...[Icon(widget.icon, color: text), const SizedBox(width: 10)],
                      // A single word shrinks: it could only wrap in the middle.
                      Flexible(
                        child: widget.label.contains(' ') ? label : FittedBox(fit: BoxFit.scaleDown, child: label),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RoadCard extends StatelessWidget {
  const RoadCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderColor,
    this.onTap,
    this.button = true,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  /// False when the caller announces another role, such as a checkbox.
  final bool button;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    final card = Material(
      color: color ?? c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor ?? c.line, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
    if (onTap == null) return card;
    return Semantics(
      button: button ? true : null,
      child: FocusRing(child: card),
    );
  }
}

/// Keeps phone proportions on tablets and desktops.
class Centered extends StatelessWidget {
  const Centered({super.key, required this.child, this.maxWidth = 560});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Progress drawn as a stretch of road with a dashed centre line.
class RoadProgress extends StatelessWidget {
  const RoadProgress(this.value, {super.key, this.color, this.height = 16});
  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    return Semantics(
      label: 'Voortgang ${(value * 100).round()}%',
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0, 1)),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        builder: (_, v, _) => SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(painter: _RoadProgressPainter(v, c.asphalt, color ?? c.yellow)),
        ),
      ),
    );
  }
}

class _RoadProgressPainter extends CustomPainter {
  _RoadProgressPainter(this.value, this.road, this.fill);
  final double value;
  final Color road, fill;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, radius));
    canvas.drawRect(Offset.zero & size, Paint()..color = road);
    final dash = Paint()
      ..color = Colors.white70
      ..strokeWidth = 2;
    for (var x = 8.0; x < size.width; x += 20) {
      canvas.drawLine(Offset(x, size.height / 2), Offset(x + 9, size.height / 2), dash);
    }
    if (value > 0) {
      final w = (size.width * value).clamp(size.height, size.width);
      canvas.drawRect(Rect.fromLTWH(0, 0, w, size.height), Paint()..color = fill);
      // The stop line keeps the end readable for fills that are close to asphalt.
      if (w < size.width) canvas.drawRect(Rect.fromLTWH(w - 3, 0, 3, size.height), Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_RoadProgressPainter old) => old.value != value || old.road != road || old.fill != fill;
}

String dagen(int n) => n == 1 ? '1 dag' : '$n dagen';

/// For text that starts out large or stands in a narrow column: beyond this the
/// long Dutch compounds no longer fit on a line and break halfway.
class LargeText extends StatelessWidget {
  const LargeText({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.6, child: child);
}

/// Signpost: coloured board with a contrasting inner line.
class SignBoard extends StatelessWidget {
  const SignBoard({super.key, required this.child, this.color, this.line = Colors.white});
  final Widget child;
  final Color? color;
  final Color line;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: color ?? RoadColors.of(context).signBlue, borderRadius: BorderRadius.circular(14)),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: line, width: 3),
      ),
      child: child,
    ),
  );
}
