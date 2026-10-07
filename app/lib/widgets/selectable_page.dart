import 'package:flutter/material.dart';

/// A screen whose text can be selected and copied - a long press on the
/// phone, a drag with the mouse, then the usual Copy / Select all.
///
/// Every screen is wrapped in one of these, rather than one SelectionArea
/// around the whole app. A pushed route does not replace the page under it:
/// both stay mounted, and a single selection spanning them reaches for the
/// text of the page underneath at the same spot, so a word on the page in
/// front of you refuses to select. One area per screen keeps each page's
/// text to itself (test/selection_test.dart holds both halves of this).
///
/// Wrapping the screens, and not each Text in a SelectableText, also keeps
/// the words that open their own page tappable.
class SelectablePage extends StatelessWidget {
  final Widget child;
  const SelectablePage({super.key, required this.child});

  @override
  Widget build(BuildContext context) => SelectionArea(child: child);
}
