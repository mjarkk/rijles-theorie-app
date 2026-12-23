import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';
import 'whole_words.dart';

/// Name, how much of it is known, and that same share as a stretch of road.
class TopicBar extends StatelessWidget {
  const TopicBar({super.key, required this.title, required this.count, required this.value});
  final String title, count;
  final double value;

  /// At this size a title needs the whole line.
  static bool stacked(BuildContext context) => MediaQuery.textScalerOf(context).scale(16) > 22;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    final complete = value >= 1;
    final name = WholeWords(title, style: Theme.of(context).textTheme.titleMedium);
    final known = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (complete) ...[Icon(Icons.check_circle, size: 18, color: c.goodMark), const SizedBox(width: 4)],
        Text(
          count,
          style: TextStyle(color: c.muted, fontWeight: FontWeight.w600),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stacked(context)) ...[
          name,
          known,
        ] else
          Row(
            children: [
              Expanded(child: name),
              const SizedBox(width: 10),
              known,
            ],
          ),
        const SizedBox(height: 6),
        ExcludeSemantics(child: RoadProgress(value, height: 10, color: complete ? c.goodMark : c.yellow)),
      ],
    );
  }
}
