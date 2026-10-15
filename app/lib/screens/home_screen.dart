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

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LocaleStore>().lang;
    _opened.add(_index);
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          for (var i = 0; i < _screens.length; i++)
            _opened.contains(i) ? _screens[i] : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.menu_book_outlined),
              selectedIcon: const Icon(Icons.menu_book),
              label: tr(lang, 'nav_lessons')),
          NavigationDestination(
              icon: const Icon(Icons.style_outlined),
              selectedIcon: const Icon(Icons.style),
              label: tr(lang, 'nav_vocab')),
          NavigationDestination(
              icon: const Icon(Icons.auto_stories_outlined),
              selectedIcon: const Icon(Icons.auto_stories),
              label: tr(lang, 'nav_book')),
          NavigationDestination(
              icon: const Icon(Icons.description_outlined),
              selectedIcon: const Icon(Icons.description),
              label: tr(lang, 'nav_docs')),
          NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings),
              label: tr(lang, 'nav_settings')),
        ],
      ),
    );
  }
}
