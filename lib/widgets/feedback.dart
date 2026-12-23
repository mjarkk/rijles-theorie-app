import 'package:flutter/material.dart';

import '../theme.dart';

enum Verdict { good, bad, almost }

/// What the learner reads after checking an answer.
class AnswerFeedback extends StatefulWidget {
  const AnswerFeedback({
    super.key,
    required this.verdict,
    required this.title,
    required this.spokenAnswer,
    required this.showAnswer,
    required this.explanation,
    this.source,
    this.onTips,
  });
  final Verdict verdict;
  final String title;

  /// The right answer, always read out but only shown with [showAnswer]:
  /// mostly the marked options above already say it.
  final String spokenAnswer;
  final bool showAnswer;
  final String explanation;
  final String? source;
  final VoidCallback? onTips;

  static Color fill(BuildContext context, Verdict verdict) {
    final c = RoadColors.of(context);
    return switch (verdict) {
      Verdict.good => c.goodSoft,
      Verdict.bad => c.badSoft,
      Verdict.almost => c.warnSoft,
    };
  }

  @override
  State<AnswerFeedback> createState() => _AnswerFeedbackState();
}

class _AnswerFeedbackState extends State<AnswerFeedback> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    final (ink, icon) = switch (widget.verdict) {
      Verdict.good => (c.goodText, Icons.check_circle),
      Verdict.bad => (c.badText, Icons.cancel),
      Verdict.almost => (c.warnText, Icons.error),
    };
    final screen = MediaQuery.sizeOf(context).height;
    final maxLines = screen >= 700 ? 5 : 3;
    final body = TextSpan(
      text: widget.explanation,
      style: DefaultTextStyle.of(context).style.merge(TextStyle(color: ink, fontSize: 16, height: 1.4)),
      children: [if (widget.source != null) TextSpan(text: '  ${widget.source}', style: const TextStyle(fontSize: 13))],
    );
    return LayoutBuilder(
      builder: (context, box) {
        final long = (TextPainter(
          text: body,
          maxLines: maxLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: box.maxWidth)).didExceedMaxLines;
        final links = [
          if (long && !_open) _link('Meer', ink, () => setState(() => _open = true)),
          if (widget.onTips != null) _link('Uitleg bekijken', ink, widget.onTips!),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              liveRegion: true,
              header: true,
              excludeSemantics: true,
              label: [
                widget.title,
                if (widget.verdict != Verdict.good && widget.spokenAnswer.isNotEmpty)
                  'Juiste antwoord: ${widget.spokenAnswer}',
              ].join('. '),
              child: Row(
                children: [
                  Icon(icon, color: ink),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w800, height: 1.2),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            if (widget.showAnswer)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: ExcludeSemantics(
                  child: Text(
                    'Juiste antwoord: ${widget.spokenAnswer}',
                    style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            if (_open)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: screen * 0.42),
                child: SingleChildScrollView(child: Text.rich(body)),
              )
            else
              Text.rich(body, maxLines: maxLines, overflow: TextOverflow.ellipsis),
            if (links.isNotEmpty) Wrap(spacing: 20, children: links),
          ],
        );
      },
    );
  }

  Widget _link(String label, Color color, VoidCallback onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: color,
      padding: EdgeInsets.zero,
      textStyle: const TextStyle(
        fontFamily: 'Overpass',
        fontSize: 15,
        fontWeight: FontWeight.w800,
        decoration: TextDecoration.underline,
      ),
    ),
    child: Text(label),
  );
}
