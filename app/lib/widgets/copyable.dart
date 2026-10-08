import 'package:flutter/material.dart';

/// Text that can be selected and copied - a long press on the phone, a drag
/// with the mouse, then the usual Copy / Select all.
///
/// It goes around what is there to be READ: a chapter, a lesson's text, a
/// word's page, a practice sentence. Not around a whole screen: a list of
/// lessons or chapters is for finding one, and a button, a tile or a chip is
/// for pressing - selecting their labels only got in the way (and a long
/// press on a tile selected its word instead of doing nothing). Inside a
/// Copyable, wrap anything that is pressed in [NotCopyable].
///
/// One area per screen's content, and never one around the whole app: a
/// pushed route does not replace the page under it, both stay mounted, and a
/// single selection spanning them reached for the text of the page underneath
/// (test/selection_test.dart).
class Copyable extends StatelessWidget {
  final Widget child;
  const Copyable({super.key, required this.child});

  @override
  Widget build(BuildContext context) => SelectionArea(child: child);
}

/// A button, chip or tile inside a [Copyable]: pressed, never selected.
class NotCopyable extends StatelessWidget {
  final Widget child;
  const NotCopyable({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      SelectionContainer.disabled(child: child);
}
