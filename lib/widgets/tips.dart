import 'package:flutter/material.dart';

import '../data/content.dart';
import '../models/course.dart';
import '../scene/scene_view.dart';
import '../theme.dart';
import 'common.dart';

/// One explanation card: title, pictures with their names, text.
class TipCard extends StatelessWidget {
  const TipCard(this.tip, {super.key, required this.signs});
  final Tip tip;
  final Map<String, SignInfo> signs;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: LargeText(child: Text(tip.title, style: text.headlineMedium)),
        ),
        const SizedBox(height: 14),
        if (tip.signs.isNotEmpty) ...[
          SignPlate(
            child: LayoutBuilder(
              builder: (context, box) {
                final perRow = tip.signs.length == 1 ? 1 : 2;
                return Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 14,
                  children: [
                    for (final code in tip.signs)
                      SizedBox(
                        width: (box.maxWidth - 12 * (perRow - 1)) / perRow,
                        child: _CaptionedSign(code, signs[code], size: perRow == 1 ? 120 : 84),
                      ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (tip.scene case final scene?) ...[
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 400, maxHeight: MediaQuery.sizeOf(context).height * 0.4),
              child: SceneView(scene: scene, signLabel: signs.lookOf),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Text(tip.text, style: text.bodyLarge?.copyWith(fontSize: 19, height: 1.45)),
      ],
    );
  }
}

class _CaptionedSign extends StatelessWidget {
  const _CaptionedSign(this.code, this.sign, {required this.size});
  final String code;
  final SignInfo? sign;
  final double size;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      children: [
        SignImage(code, size: size, label: (sign?.look ?? '').isEmpty ? null : sign!.look),
        const SizedBox(height: 6),
        // On the white plate, so daytime ink at night too.
        LargeText(
          child: Text(
            sign?.short ?? code,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, height: 1.2, fontWeight: FontWeight.w600, color: RoadColors.light.ink),
          ),
        ),
      ],
    ),
  );
}

/// Where the learner is in the tips.
class TipDots extends StatelessWidget {
  const TipDots(this.index, this.count, {super.key});
  final int index, count;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    return Semantics(
      label: 'Uitleg ${index + 1} van $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == index ? 26 : 9,
              height: 9,
              decoration: BoxDecoration(
                color: i == index ? c.selectedMark : c.control,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
        ],
      ),
    );
  }
}

/// All tips of a lesson below each other, to look something up mid-round.
Future<void> showTips(BuildContext context, List<Tip> tips, Map<String, SignInfo> signs) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (context) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, tip) in tips.indexed) ...[
                  if (i > 0) const Divider(height: 48),
                  TipCard(tip, signs: signs),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: RoadButton('Terug naar de vraag', onPressed: () => Navigator.pop(context)),
        ),
      ],
    ),
  ),
);
