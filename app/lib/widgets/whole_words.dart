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

/// How wide [text] is on one line, in [style] at the app's text size - or
/// at [scaler]'s.
double textWidth(BuildContext context, String text, TextStyle? style,
    [TextScaler? scaler]) {
  final painter = TextPainter(
      text: TextSpan(
          text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: scaler ?? MediaQuery.textScalerOf(context),
      maxLines: 1)
    ..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// How wide the widest word of [text] is - the narrowest it can wrap to.
double widestWord(BuildContext context, String text, TextStyle? style,
    [TextScaler? scaler]) {
  var widest = 0.0;
  // a line may also end after a hyphen: "Upper- / Intermediate"
  for (final word in text.split(RegExp(r'\s+|(?<=-)'))) {
    if (word.isNotEmpty) {
      widest = math.max(widest, textWidth(context, word, style, scaler));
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
  final now = scaler.scale(size) / size;
  final asIfAllGrew = now * width / widest * 0.98;
  // the letters grow with the text size, and the room a style puts between
  // them does not ("Противоположное" in bodyLarge, half a pixel a letter):
  // the word at half the size tells the two apart. Made smaller as if all
  // of it grew, the word came out a little wider than its room, and broke
  final half = widestWord(context, text, style, TextScaler.linear(now / 2));
  final grows = (widest - half) / (now / 2);
  final fit = grows > 0 ? (width * 0.98 - (widest - grows * now)) / grows : 0.0;
  return TextScaler.linear(fit > 0 ? fit : asIfAllGrew);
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

/// [text] as spans in [style], each word with a stress mark inside it - a
/// transcription's "/ˌfəʊtəˈɡræfɪk/", "/ˈvedʒtəbəl/" - drawn whole, as one
/// piece on one line, the way a dictionary keeps its pronunciations
/// (white-space: nowrap).
///
/// Unicode lets a line break before ˈ and ˌ, so that a dictionary's
/// columns can, and Flutter breaks a transcription there - "/ˌfəʊtə" at the
/// end of one line and "ˈɡræfɪk/" on the next, or its "/" left behind -
/// whatever joiner is put before the mark. Its other words, and one whose
/// mark is its first letter ("ˈonlooker"), wrap as words do.
List<InlineSpan> unbrokenSpans(String text, TextStyle? style) {
  if (!text.contains(_stressMark)) return [TextSpan(text: text, style: style)];
  final out = <InlineSpan>[];
  var last = 0;
  for (final m in stressedWord.allMatches(text)) {
    if (m.start > last) {
      out.add(TextSpan(text: text.substring(last, m.start), style: style));
    }
    out.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        // at the text's own size: Flutter scales a widget in a line of text
        // by the text size itself, and a word scaled again was twice as
        // large as the line around it
        child: Text(m[0]!,
            style: style, softWrap: false, textScaler: TextScaler.noScaling)));
    last = m.end;
  }
  if (last < text.length) {
    out.add(TextSpan(text: text.substring(last), style: style));
  }
  return out;
}

/// A word - no space in it - with a stress mark after its first letter.
final stressedWord = RegExp('\\S*\\S[\u02C8\u02CC]\\S*');
final _stressMark = RegExp('[\u02C8\u02CC]');
