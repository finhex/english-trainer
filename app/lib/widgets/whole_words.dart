import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A text that wraps between its words and never inside one.
///
/// Flutter breaks a word that is wider than its line where the line ends -
/// "Vocabular / y", "Повелительн / ое" - which at a large text size on a
/// narrow phone a long word in a small place is. Here such a word makes the
/// whole text just small enough for it to fit, and the text wraps as text
/// does, between words.
class WholeWords extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  const WholeWords(this.data,
      {super.key, this.style, this.maxLines, this.overflow, this.textAlign});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, box) => Text(data,
          style: style,
          maxLines: maxLines,
          overflow: overflow,
          textAlign: textAlign,
          textScaler: wordsFit(context, data, style, box.maxWidth)));
}

/// How wide [text] is on one line, in [style] at the app's text size.
double textWidth(BuildContext context, String text, TextStyle? style) {
  final painter = TextPainter(
      text: TextSpan(
          text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1)
    ..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// How wide the widest word of [text] is - the narrowest it can wrap to.
double widestWord(BuildContext context, String text, TextStyle? style) {
  var widest = 0.0;
  // a line may also end after a hyphen: "Upper- / Intermediate"
  for (final word in text.split(RegExp(r'\s+|(?<=-)'))) {
    if (word.isNotEmpty) {
      widest = math.max(widest, textWidth(context, word, style));
    }
  }
  return widest;
}

/// The text size at which every word of [text] fits [width]: the app's own,
/// or as much smaller as the widest word needs.
TextScaler wordsFit(
    BuildContext context, String text, TextStyle? style, double width) {
  final scaler = MediaQuery.textScalerOf(context);
  if (!width.isFinite || width <= 0) return scaler;
  final widest = widestWord(context, text, style);
  if (widest <= width) return scaler;
  final size = DefaultTextStyle.of(context).style.merge(style).fontSize ?? 14;
  return TextScaler.linear(scaler.scale(size) / size * width / widest * 0.98);
}

/// A button's or a segment's name on one line, whole: too wide for its room,
/// it is drawn a little smaller instead of breaking.
class OneLine extends StatelessWidget {
  final String data;
  final TextStyle? style;
  const OneLine(this.data, {super.key, this.style});

  @override
  Widget build(BuildContext context) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(data, style: style, maxLines: 1, softWrap: false));
}
