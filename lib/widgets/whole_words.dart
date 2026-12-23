import 'package:flutter/material.dart';

/// Text that shrinks when its longest word is wider than the line, instead of
/// breaking the word. Dutch compounds hardly fit a phone at a large text size.
class WholeWords extends StatelessWidget {
  const WholeWords(this.text, {super.key, this.style, this.textWidthBasis});
  final String text;
  final TextStyle? style;
  final TextWidthBasis? textWidthBasis;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scaler = MediaQuery.textScalerOf(context);
      var full = DefaultTextStyle.of(context).style.merge(style);
      if (MediaQuery.boldTextOf(context)) full = full.copyWith(fontWeight: FontWeight.bold);
      final painter = TextPainter(
        text: TextSpan(text: text, style: full),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final word = painter.minIntrinsicWidth;
      painter.dispose();
      final size = full.fontSize!;
      return Text(
        text,
        style: style,
        textWidthBasis: textWidthBasis,
        textScaler: word <= box.maxWidth
            ? scaler
            : TextScaler.linear(scaler.scale(size) / size * box.maxWidth / word * .97),
      );
    },
  );
}
