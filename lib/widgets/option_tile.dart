import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';

enum OptionState { idle, selected, right, wrong, missed }

enum OptionKind { radio, checkbox, order, pair }

/// One tappable answer.
class OptionTile extends StatelessWidget {
  const OptionTile({
    super.key,
    this.text,
    this.child,
    required this.state,
    required this.onTap,
    this.kind = OptionKind.radio,
    this.chosen = false,
    this.badge,
    this.tag,
    this.semantics,
    this.plate = false,
    this.compact = false,
  }) : assert((text == null) != (child == null));

  final String? text;
  final Widget? child;
  final OptionState state;
  final VoidCallback? onTap;
  final OptionKind kind;

  /// Whether the learner picked it, which stays true once the answer is shown.
  final bool chosen;

  /// Place in the order; empty while not picked yet.
  final String? badge;

  /// Short remark on the border, where it does not move the text.
  final String? tag;
  final String? semantics;

  /// Holds a sign, so it keeps its daytime colours at night.
  final bool plate;

  /// As wide as its text, to go several on a row.
  final bool compact;

  static String? _spoken(OptionState state) => switch (state) {
    OptionState.right => 'goed',
    OptionState.wrong => 'fout',
    OptionState.missed => 'gemist',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final c = plate ? RoadColors.light : RoadColors.of(context);
    final (fill, border) = switch (state) {
      OptionState.idle => (plate ? RoadColors.signPlate : c.card, c.line),
      OptionState.selected => (c.selected, c.selectedMark),
      OptionState.right => (c.goodSoft, c.goodMark),
      OptionState.wrong => (c.badSoft, c.badMark),
      OptionState.missed => (c.warnSoft, c.warn),
    };
    final mark = switch (state) {
      OptionState.right => Icon(Icons.check_circle, color: border),
      OptionState.wrong => Icon(Icons.cancel, color: border),
      OptionState.missed => Icon(Icons.error, color: border),
      _ => null,
    };
    final toggle = kind == OptionKind.radio || kind == OptionKind.checkbox;
    final spoken = [semantics, _spoken(state), tag].nonNulls.join(', ');
    final tile = Semantics(
      container: true,
      checked: toggle ? chosen : null,
      inMutuallyExclusiveGroup: kind == OptionKind.radio ? true : null,
      selected: toggle ? null : state == OptionState.selected,
      enabled: onTap != null,
      label: spoken.isEmpty ? null : spoken,
      child: RoadCard(
        color: fill,
        borderColor: border,
        button: !toggle,
        padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16, vertical: compact ? 9 : 14),
        onTap: onTap,
        child: child == null ? _row(context, c, border, mark) : _framed(mark),
      ),
    );
    if (tag == null) return tile;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        tile,
        Positioned(
          top: -9,
          // Clear of the tick, which sits in the right corner of a framed tile.
          left: child == null ? null : 10,
          right: child == null ? 14 : null,
          child: ExcludeSemantics(
            child: _Tag(tag!, border, fill, state == OptionState.missed ? c.warnText : c.badText),
          ),
        ),
      ],
    );
  }

  Widget _framed(Widget? mark) => Stack(
    clipBehavior: Clip.none,
    children: [
      child!,
      if (mark != null) Positioned(right: -10, top: -8, child: ExcludeSemantics(child: mark)),
    ],
  );

  Widget _row(BuildContext context, RoadColors c, Color border, Widget? mark) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(color: c.ink, fontSize: compact ? 16 : null);
    final label = Text(text!, style: style);
    // The tick has its own room from the start, so the text never rewraps.
    final slot = SizedBox(width: 24, height: 24, child: mark);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: compact ? 30 : 24),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        children: [
          if (badge != null) ...[_badge(c), const SizedBox(width: 10)],
          if (kind == OptionKind.checkbox) ...[
            Icon(chosen ? Icons.check_box : Icons.check_box_outline_blank, color: chosen ? border : c.muted),
            const SizedBox(width: 12),
          ],
          if (compact && badge == null) ...[
            mark ??
                Icon(
                  chosen ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: chosen ? border : c.muted,
                ),
            const SizedBox(width: 8),
          ],
          if (compact) Flexible(child: label) else Expanded(child: label),
          if (!compact) ...[const SizedBox(width: 8), slot],
        ],
      ),
    );
  }

  Widget _badge(RoadColors c) {
    final empty = badge!.isEmpty;
    final face = switch (state) {
      OptionState.right => c.good,
      OptionState.wrong => c.bad,
      _ => c.signBlue,
    };
    return SizedBox.square(
      dimension: compact ? 28 : 30,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: empty ? null : face,
          border: Border.all(color: empty ? c.muted : face, width: 2),
        ),
        child: Center(
          child: MediaQuery.withNoTextScaling(
            child: Text(
              badge!,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, height: 1.2),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.border, this.fill, this.ink);
  final String text;
  final Color border, fill, ink;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border, width: 1.5),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, height: 1.2, fontWeight: FontWeight.w800, color: ink),
      ),
    ),
  );
}
