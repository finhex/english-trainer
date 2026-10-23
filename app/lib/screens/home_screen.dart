import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../locale_store.dart';
import '../strings.dart';
import 'lessons_screen.dart';
import 'words_screen.dart';
import 'book_screen.dart';
import 'settings_screen.dart';
import '../widgets/chosen_size.dart';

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
              // no tooltip: it said the tab's name, which is under its icon
              // already, and in a bar drawn larger (below) Flutter put it
              // over the icon, at the bar's own small size
              NavigationDestination(
                  icon: Icon(icon),
                  selectedIcon: Icon(selected),
                  label: tr(lang, key),
                  tooltip: ''),
          ];
          // The whole bar at the text size - its icons, the mark behind the
          // open tab, the names - laid out that much narrower and drawn that
          // much larger. Flutter holds a tab's name to 130% and its icon and
          // mark to their own size: at 200% the tabs were the smallest thing
          // on the screen.
          final f =
              _barScale(context, [for (final t in tabs) t.label], box.maxWidth);
          final media = MediaQuery.of(context);
          // The tabs at [f], and Material's own margins above and below them
          // - not those grown too: at 200% they were 30 empty pixels each.
          final height = _tabsHeight + _tabsMargins / f;
          return SizedBox(
            height: height * f + media.padding.bottom,
            child: FittedBox(
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: box.maxWidth / f,
                child: MediaQuery(
                  data: media.copyWith(
                    textScaler: TextScaler.noScaling,
                    padding: media.padding / f,
                    viewPadding: media.viewPadding / f,
                  ),
                  child: NavigationBar(
                    height: height,
                    selectedIndex: _index,
                    onDestinationSelected: (i) => setState(() => _index = i),
                    destinations: tabs,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // Material's bar is 80 pixels: a tab's mark and name, 52, and 14 above
  // and below them
  static const _tabsHeight = 52.0, _tabsMargins = 28.0;

  static const _tabs = [
    ('nav_lessons', Icons.menu_book_outlined, Icons.menu_book),
    ('nav_vocab', Icons.style_outlined, Icons.style),
    ('nav_book', Icons.auto_stories_outlined, Icons.auto_stories),
    ('nav_docs', Icons.description_outlined, Icons.description),
    ('nav_settings', Icons.settings_outlined, Icons.settings),
  ];

  /// How large the tab bar is drawn: at the text size, as far as the
  /// window's height leaves the page room (barScaleFor), or as large as lets
  /// every tab's name fit its tab on one line, whole, all five alike.
  /// Flutter breaks a name too wide for its tab: "Vocabular / y".
  static double _barScale(
      BuildContext context, List<String> labels, double width) {
    final style = Theme.of(context).textTheme.labelMedium ??
        const TextStyle(fontSize: 12);
    final insets = MediaQuery.paddingOf(context);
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
    final asked = barScaleOf(context);
    // a tab's width, less a little on each side, drawn at [f]: its name
    // fits while (width / tabs) / f is at least the name and that
    if (widest <= 0) return asked;
    final fits = (width - insets.horizontal) / labels.length / (widest + 8);
    return math.min(asked, fits);
  }
}
