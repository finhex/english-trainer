import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../text_scale_store.dart';

/// The app at the text size chosen in Settings, on whatever screen it is on:
/// the text at that size - as large as the window's width allows
/// ([TextScaleStore.maxFor]) - its icons with it, and its title bar and tabs
/// as far as the window's height leaves the page room ([barScaleFor]).
///
/// It was the text alone: Flutter holds an app bar's title to 134% and a
/// tab's name to 130%, and an icon at its own size, so at 200% a computer's
/// title, tabs and icons were the smallest things on the screen.
class ChosenSize extends StatelessWidget {
  /// The size chosen in Settings.
  final double chosen;
  final Widget child;
  const ChosenSize({super.key, required this.chosen, required this.child});

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    final text = math.min(chosen, TextScaleStore.maxFor(window.width));
    final bars = barScaleFor(text, window.height);
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: ChosenTextScaler(text, bars: bars)),
      child: Theme(
        data: sizedTheme(Theme.of(context), text: text, bars: bars),
        child: child,
      ),
    );
  }
}

/// The text size the app is at, with what the screen's bars may grow to.
///
/// A widget that holds its text down - Flutter's app bar its title to 134%,
/// the slider's bubble to 130% - is let grow as far as the bars may
/// ([bars]), never beyond the text itself.
class ChosenTextScaler extends TextScaler {
  final double factor;

  /// How large the title bar and the tabs are drawn ([barScaleFor]).
  final double bars;

  const ChosenTextScaler(this.factor, {double? bars}) : bars = bars ?? factor;

  @override
  double scale(double fontSize) => fontSize * factor;

  @override
  double get textScaleFactor => factor;

  @override
  TextScaler clamp(
      {double minScaleFactor = 0, double maxScaleFactor = double.infinity}) {
    final f =
        factor.clamp(minScaleFactor, math.max(maxScaleFactor, bars)).toDouble();
    return f == factor ? this : ChosenTextScaler(f, bars: math.min(bars, f));
  }

  @override
  bool operator ==(Object other) =>
      other is ChosenTextScaler && other.factor == factor && other.bars == bars;

  @override
  int get hashCode => Object.hash(factor, bars);

  @override
  String toString() => 'ChosenTextScaler(${factor}x, bars ${bars}x)';
}

/// How much larger an icon is drawn at the text size [text]: with the text,
/// from Material's own size up to twice it. Three times was too much: on a
/// phone a row's two icons left its title too little room - "Languag / e" -
/// and twice its size an icon already stands out beside the largest text.
double iconScaleFor(double text) => text.clamp(1.0, 2.0).toDouble();

/// How large the title bar and the tabs are drawn at the text size [text]
/// in a window [height] pixels tall: with the text, from Material's own
/// size, as far as leaves the page most of the window - the two at most
/// about a quarter of it. At twice their size on a phone on its side, 360
/// pixels tall, they took two thirds of it. In steps of 5%.
double barScaleFor(double text, double height) {
  final most = math.max(1.0, height / 480);
  return (text.clamp(1.0, most) * 20).floor() / 20;
}

/// How large the title bar and the tabs are drawn here ([barScaleFor]).
double barScaleOf(BuildContext context) {
  final scaler = MediaQuery.textScalerOf(context);
  return scaler is ChosenTextScaler
      ? scaler.bars
      : iconScaleFor(scaler.scale(1));
}

/// The size an app bar draws its title at here: Flutter asks for 134% at
/// most, and gets as much as the bars may grow (ChosenTextScaler.clamp).
double barTitleScaleOf(BuildContext context) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.34).scale(1);

/// How tall a title bar of two lines is drawn here - a lesson's name and
/// "Lesson 2" under it: both at the bars' title size, and the bar's margins.
/// In the bar's own height for one line the two were centred over its
/// edges, and the name was cut off at the top.
double twoLineBarHeight(BuildContext context) =>
    30 + 38 * barTitleScaleOf(context);

/// [size] at the app's text size: for an icon or a box that goes with the
/// text beside it, and was left behind at its own size as the text grew.
double atTextSize(BuildContext context, double size) =>
    MediaQuery.textScalerOf(context).scale(size);

/// [size] at the app's icon size (see [iconScaleFor]).
double atIconSize(BuildContext context, double size) =>
    size * iconScaleFor(MediaQuery.textScalerOf(context).scale(1));

/// An icon the size of the text beside it: [size] at the app's text size.
/// For an icon given a size of its own - or one Flutter gives a size, as a
/// search field does - which the theme's icon size does not reach.
class TextSizedIcon extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color? color;
  const TextSizedIcon(this.icon, {super.key, required this.size, this.color});

  @override
  Widget build(BuildContext context) =>
      Icon(icon, size: atTextSize(context, size), color: color);
}

/// A search field's magnifier: as large as the field's text, with room
/// either side of it as large. A dense field gives its icon a 48-pixel box
/// whatever the icon's size, so at 200% the icon filled the box, against
/// the field's edge, and at 400% it ran over it.
Widget searchIcon(BuildContext context) => Padding(
      padding: EdgeInsetsDirectional.only(
          start: atTextSize(context, 10), end: atTextSize(context, 6)),
      child: const TextSizedIcon(Icons.search, size: 18),
    );

/// The box a search field gives [searchIcon]: its own size.
const searchIconBox = BoxConstraints();

/// [base] with its icons at the text size [text] and its title bar at the
/// bars' size [bars]: at 200% a 24-pixel icon sat beside text twice its
/// size, and the title bar was the height its title had outgrown.
ThemeData sizedTheme(ThemeData base,
    {required double text, required double bars}) {
  final icons = iconScaleFor(text);
  if (icons == 1 && bars == 1) return base;
  final icon = 24 * icons, small = 18 * icons;
  final scheme = base.colorScheme;
  // the title bar's buttons, and the bar as tall as they and its title
  // need, 12 pixels above and below them: Material's 56 holds a 48-pixel
  // button and a 19-pixel title at 134%
  final barIcon = math.min(icons, bars) * 24;
  final title = math.min(text, math.max(1.34, bars));
  final barHeight =
      math.max(kToolbarHeight, math.max(barIcon + 24, 22.3 * title + 24));
  WidgetStatePropertyAll<double> size(double v) => WidgetStatePropertyAll(v);
  return base.copyWith(
    iconTheme: base.iconTheme.copyWith(size: icon),
    appBarTheme: base.appBarTheme.copyWith(
      toolbarHeight: barHeight,
      leadingWidth: math.max(kToolbarHeight, barIcon + 24),
      iconTheme: IconThemeData(color: scheme.onSurface, size: barIcon),
      actionsIconTheme:
          IconThemeData(color: scheme.onSurfaceVariant, size: barIcon),
    ),
    iconButtonTheme: IconButtonThemeData(
        style: (base.iconButtonTheme.style ?? const ButtonStyle())
            .copyWith(iconSize: size(icon))),
    segmentedButtonTheme: SegmentedButtonThemeData(
        style: (base.segmentedButtonTheme.style ?? const ButtonStyle())
            .copyWith(iconSize: size(small))),
    filledButtonTheme: FilledButtonThemeData(
        style: (base.filledButtonTheme.style ?? const ButtonStyle())
            .copyWith(iconSize: size(small))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: (base.outlinedButtonTheme.style ?? const ButtonStyle())
            .copyWith(iconSize: size(small))),
    textButtonTheme: TextButtonThemeData(
        style: (base.textButtonTheme.style ?? const ButtonStyle())
            .copyWith(iconSize: size(small))),
    elevatedButtonTheme: ElevatedButtonThemeData(
        style: (base.elevatedButtonTheme.style ?? const ButtonStyle())
            .copyWith(iconSize: size(small))),
    // "Random word"
    floatingActionButtonTheme:
        base.floatingActionButtonTheme.copyWith(iconSize: icon),
    // a button's tooltip below it, not on it: Flutter puts it 24 pixels
    // below the button's middle - the bottom of a 48-pixel button - and at
    // twice the icons' size an icon button is 64 pixels tall, so "Back" came
    // up over the lower part of its arrow. Below an icon button - the icon
    // and 8 pixels either side - with Material's 4 pixels between them, at
    // the icons' size.
    tooltipTheme:
        base.tooltipTheme.copyWith(verticalOffset: (icon + 16) / 2 + 4 * icons),
  );
}
