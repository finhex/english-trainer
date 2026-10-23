import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../locale_store.dart';
import '../strings.dart';
import '../tts_service.dart';

/// Text that can be selected and copied - a long press on the phone, a drag
/// with the mouse, then Copy - and heard: Listen reads the selection out, in
/// the voice of the language it is written in.
/// A word, a sentence, a lesson's whole example - wherever there is text to
/// select, the book and the guides as much as a lesson, a practice and a
/// word's page; unless it is turned off in the settings
/// (TtsService.listenInMenu).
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
class Copyable extends StatefulWidget {
  final Widget child;
  const Copyable({super.key, required this.child});

  @override
  State<Copyable> createState() => _CopyableState();
}

class _CopyableState extends State<Copyable> {
  // what is selected, for Listen to read
  String _selected = '';

  @override
  Widget build(BuildContext context) => SelectionArea(
        onSelectionChanged: (content) => _selected = content?.plainText ?? '',
        contextMenuBuilder: (context, region) {
          // no Select all: a whole chapter or page selected was no use to
          // anyone, and it took the menu's room (Ctrl+A still does it)
          final items = [
            for (final i in region.contextMenuButtonItems)
              if (i.type != ContextMenuButtonType.selectAll) i
          ];
          // Listen right after Copy, and only where Copy is - where something
          // is selected: a right-click on a computer with nothing selected
          // had a menu of Listen alone, with nothing to read. And right
          // after it: a phone's toolbar shows what fits and puts the rest
          // under "more", and as the last item Listen was hidden there. The
          // selection is read when it is pressed: the menu can be built
          // before the selection is told.
          final copy =
              items.indexWhere((i) => i.type == ContextMenuButtonType.copy);
          if (copy >= 0 && TtsService.shared.listenInMenu.value) {
            items.insert(
                copy + 1,
                ContextMenuButtonItem(
                  label: tr(_lang(context), 'listen'),
                  onPressed: () {
                    final text = _selected;
                    region.hideToolbar();
                    TtsService.shared.speak(text, language: languageOf(text));
                  },
                ));
          }
          // nothing selected, nothing to do: no menu
          if (items.isEmpty) return const SizedBox.shrink();
          return AdaptiveTextSelectionToolbar.buttonItems(
              anchors: region.contextMenuAnchors, buttonItems: items);
        },
        child: widget.child,
      );

  static String _lang(BuildContext context) {
    try {
      return Provider.of<LocaleStore>(context, listen: false).lang;
    } on ProviderNotFoundException {
      return 'en';
    }
  }
}

/// A button, chip or tile inside a [Copyable]: pressed, never selected.
class NotCopyable extends StatelessWidget {
  final Widget child;
  const NotCopyable({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      SelectionContainer.disabled(child: child);
}
