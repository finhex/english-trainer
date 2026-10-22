import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'side_scrollbar.dart';

/// Caps content width on large screens and centers it.
///
/// On a desktop window the text column, word tiles and markdown tables would
/// otherwise stretch across the whole 1900px width — unreadable line lengths
/// and absurdly wide table cells. Phones are narrower than [max], so this is a
/// no-op there.
class PageWidth extends StatelessWidget {
  final Widget child;
  final double max;
  const PageWidth({super.key, required this.child, this.max = 860});

  // centred across, as tall as what it holds: at the foot of a screen it took
  // the whole height, and the page above it had none
  @override
  Widget build(BuildContext context) => Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: max),
          child: child,
        ),
      );
}

/// The widest a screen's content is drawn: a list 900 pixels, a text to
/// read 760 - at the app's text size, wider with larger text, so a line
/// holds as much at any size. A phone is narrower: there it is the screen.
double pageWidth(BuildContext context, {bool reading = false}) =>
    (reading ? 760.0 : 900.0) * MediaQuery.textScalerOf(context).scale(14) / 14;

/// The room either side that keeps content at most [max] wide and centred
/// in [width]. Given to a list as its padding, the list still scrolls - and
/// shows its scrollbar - across the whole window.
EdgeInsets pageSides(double width, double max) =>
    EdgeInsets.symmetric(horizontal: math.max(0.0, (width - max) / 2));

/// A screen's list with its scrollbar ([SideScrolled]), and its content the
/// page's width, centred, on a wide screen: [builder] gets the controller
/// and the room to add either side.
class PageList extends StatelessWidget {
  final Widget Function(ScrollController controller, EdgeInsets sides) builder;
  const PageList({super.key, required this.builder});

  @override
  Widget build(BuildContext context) => SideScrolled(
      builder: (controller) => LayoutBuilder(
          builder: (context, box) => builder(
              controller, pageSides(box.maxWidth, pageWidth(context)))));
}
