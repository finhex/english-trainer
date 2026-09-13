import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../locale_store.dart';
import '../polish_pack.dart';
import '../progress_store.dart';
import '../strings.dart';
import '../text_scale_store.dart';
import '../theme_store.dart';
import '../words_store.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// Each language named in itself, so it can be found whatever the app is
  /// set to.
  static const _languages = {
    'en': 'English',
    'ru': 'Русский',
    'pl': 'Polski',
  };

  /// Asks before wiping progress: a reset cannot be undone, and the rows sit
  /// where a stray tap lands. True only for an explicit yes.
  static Future<bool> _confirm(BuildContext context, String lang,
      String titleKey, String messageKey) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(tr(lang, titleKey)),
        content: Text(tr(lang, messageKey)),
        // "No" is the wide, tall, filled red button: it is the safe answer, so
        // it is the one a quick tap should land on. "Yes" is a real button
        // too, narrower, blue with a blue border.
        actions: [
          Row(
            children: [
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor:
                        Theme.of(dialog).colorScheme.onPrimaryContainer,
                    backgroundColor:
                        Theme.of(dialog).colorScheme.primaryContainer,
                    side: BorderSide(
                        color: Theme.of(dialog).colorScheme.primary, width: 1.5),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => Navigator.of(dialog).pop(true),
                  child: Text(tr(lang, 'yes_reset'),
                      textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: Theme.of(dialog).colorScheme.error,
                    foregroundColor: Theme.of(dialog).colorScheme.onError,
                    textStyle: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => Navigator.of(dialog).pop(false),
                  child: Text(tr(lang, 'no')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return yes ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final progress = context.read<ProgressStore>();
    final words = context.read<WordsStore>();
    final locale = context.watch<LocaleStore>();
    final textScale = context.watch<TextScaleStore>();
    final themeStore = context.watch<ThemeStore>();
    final lang = locale.lang;

    return Scaffold(
      appBar: AppBar(title: Text(tr(lang, 'nav_settings'))),
      body: ListView(
        children: [
          // Language: a row that opens a list. Three names in a segmented bar
          // ran off the side of a phone screen, and a list has room for more.
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            leading: const Icon(Icons.language),
            title: Text(tr(lang, 'language'),
                style: Theme.of(context).textTheme.titleMedium),
            subtitle: Text(_languages[lang] ?? lang),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (sheet) => SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final e in _languages.entries)
                      // Polish only while the assets/pl pack is installed
                      if (e.key != 'pl' || PolishPack.available)
                        ListTile(
                          title: Text(e.value),
                          trailing: e.key == lang
                              ? Icon(Icons.check,
                                  color: Theme.of(context).colorScheme.primary)
                              : null,
                          selected: e.key == lang,
                          onTap: () {
                            locale.setLang(e.key);
                            Navigator.of(sheet).pop();
                          },
                        ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
          // Theme: follow the system, or force light / dark.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.brightness_6_outlined),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(tr(lang, 'theme'),
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                        value: 'system',
                        icon: const Icon(Icons.brightness_auto, size: 18),
                        tooltip: tr(lang, 'theme_system')),
                    ButtonSegment(
                        value: 'light',
                        icon: const Icon(Icons.light_mode_outlined, size: 18),
                        tooltip: tr(lang, 'theme_light')),
                    ButtonSegment(
                        value: 'dark',
                        icon: const Icon(Icons.dark_mode_outlined, size: 18),
                        tooltip: tr(lang, 'theme_dark')),
                  ],
                  selected: {themeStore.name},
                  onSelectionChanged: (s) => themeStore.setMode(s.first),
                ),
              ],
            ),
          ),
          // Text size (accessibility): Normal / Large / Extra-large.
          // Labels are "A" at three sizes, and are NOT themselves scaled so the
          // control always shows the relative sizes clearly.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.format_size),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(tr(lang, 'text_size'),
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                MediaQuery.withNoTextScaling(
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                          value: 'normal',
                          label: Text('A', style: TextStyle(fontSize: 13))),
                      ButtonSegment(
                          value: 'large',
                          label: Text('A', style: TextStyle(fontSize: 18))),
                      ButtonSegment(
                          value: 'xlarge',
                          label: Text('A', style: TextStyle(fontSize: 23))),
                    ],
                    selected: {textScale.mode},
                    onSelectionChanged: (s) => textScale.setMode(s.first),
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: Text(tr(lang, 'reset_grammar')),
            subtitle: Text(tr(lang, 'reset_grammar_sub')),
            onTap: () async {
              if (!await _confirm(context, lang, 'reset_grammar',
                  'confirm_reset_grammar')) {
                return;
              }
              await progress.reset();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr(lang, 'grammar_reset_done'))));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: Text(tr(lang, 'reset_words')),
            subtitle: Text(tr(lang, 'reset_words_sub')),
            onTap: () async {
              if (!await _confirm(
                  context, lang, 'reset_words', 'confirm_reset_words')) {
                return;
              }
              await words.reset();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr(lang, 'words_reset_done'))));
              }
            },
          ),
          const AboutListTile(
            icon: Icon(Icons.info_outline),
            applicationName: 'English Trainer',
            applicationVersion: '0.1.0',
          ),
        ],
      ),
    );
  }
}
