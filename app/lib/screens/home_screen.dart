import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../locale_store.dart';
import '../strings.dart';
import 'lessons_screen.dart';
import 'words_screen.dart';
import 'book_screen.dart';
import 'settings_screen.dart';

/// Bottom navigation shell: Lessons / Vocabulary / Book / Docs / Settings.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  static const _screens = [
    LessonsScreen(),
    WordsScreen(),
    BookScreen(),
    BookScreen(docs: true),
    SettingsScreen(),
  ];

  // A tab is built the first time it is opened and kept from then on, so
  // going back to it is instant and finds it as it was left - the book at
  // the same place, the search still typed. Built afresh on every switch,
  // the Book tab paid its whole set-up again each time it was tapped.
  final _opened = <int>{0};
  String? _lang;

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LocaleStore>().lang;
    // Another language: only the tab on screen is drawn in it now. The
    // others, kept open, were all laid out again behind it - the book's
    // three thousand rows measured anew - and the app stood still for a
    // second or two; each is built in the new language when it is opened.
    if (_lang != null && _lang != lang) _opened.retainAll({_index});
    _lang = lang;
    _opened.add(_index);
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          for (var i = 0; i < _screens.length; i++)
            _opened.contains(i) ? _screens[i] : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: LayoutBuilder(
        builder: (context, box) {
          final tabs = [
            for (final (key, icon, selected) in _tabs)
              NavigationDestination(
                  icon: Icon(icon),
                  selectedIcon: Icon(selected),
                  label: tr(lang, key)),
          ];
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: _labelScale(
                    context, [for (final t in tabs) t.label], box.maxWidth)),
            child: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: tabs,
            ),
          );
        },
      ),
    );
  }

  static const _tabs = [
    ('nav_lessons', Icons.menu_book_outlined, Icons.menu_book),
    ('nav_vocab', Icons.style_outlined, Icons.style),
    ('nav_book', Icons.auto_stories_outlined, Icons.auto_stories),
    ('nav_docs', Icons.description_outlined, Icons.description),
    ('nav_settings', Icons.settings_outlined, Icons.settings),
  ];

  /// The tabs' names each on one line, whole. Flutter's bar draws a name at
  /// up to 130% of its size and breaks a word too wide for its tab -
  /// "Vocabular / y" - so its text is no larger than lets the widest name
  /// fit, all five the same size.
  static TextScaler _labelScale(
      BuildContext context, List<String> labels, double width) {
    final style = Theme.of(context).textTheme.labelMedium ??
        const TextStyle(fontSize: 12);
    final size = style.fontSize ?? 12;
    final insets = MediaQuery.paddingOf(context);
    // a tab's width, less a little on each side
    final room = (width - insets.horizontal) / labels.length - 8;
    var widest = 0.0;
    for (final label in labels) {
      final painter = TextPainter(
          text: TextSpan(text: label, style: style),
          textDirection: TextDirection.ltr,
          maxLines: 1)
        ..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    final asked = MediaQuery.textScalerOf(context).scale(size) / size;
    final fits = widest > 0 ? room / widest : asked;
    return TextScaler.linear(math.min(asked, math.min(1.3, fits)));
  }
}
