import 'dart:math' as math;

import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../list_header.dart';
import '../locale_store.dart';
import '../polish_pack.dart';
import '../progress_backup.dart';
import '../progress_store.dart';
import '../strings.dart';
import '../text_scale_store.dart';
import '../tts_service.dart';
import '../widgets/size_slider.dart';
import '../theme_store.dart';
import '../words_store.dart';
import '../window_pin_store.dart';
import '../widgets/whole_list.dart';
import '../widgets/side_scrollbar.dart';
import '../widgets/whole_words.dart';
import '../version.dart';
import '../widgets/page_width.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// Each language named in itself, so it can be found whatever the app is
  /// set to.
  static const _languages = {
    'en': 'English',
    'ru': 'Русский',
    'pl': 'Polski',
  };

  // "Yes" looks like the selected segment of the theme and text-size switches
  // above it - the theme's soft secondary fill in a pill - and "No" a soft red.
  // Each follows the theme: on a dark dialog the secondary container and a
  // light red with white text; on a light one the container is nearly the
  // dialog's own colour, so "Yes" takes the fixed, slightly deeper tone, and
  // "No" a pink-red with dark red text.
  static const _redOnDark = Color(0xFFE5645C);
  static const _redOnLight = Color(0xFFF2B8B5);
  static const _redTextOnLight = Color(0xFF601410);

  static Widget _dialogButton(
          String label, Color color, Color text, VoidCallback onTap) =>
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: text,
          minimumSize: const Size.fromHeight(56),
          // "Yes" has a third of the dialog: with the theme's wide padding
          // its word broke in two ("Ye / s") from 120% text up
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
        ),
        onPressed: onTap,
        child: OneLine(label),
      );

  /// Another language: a word on screen that it is coming, before the app
  /// is drawn anew in it - the moment that takes stood still otherwise, and
  /// looked like a freeze.
  static Future<void> _switchLanguage(
      BuildContext context, LocaleStore locale, String lang) async {
    final navigator = Navigator.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(tr(lang, 'loading_language')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    // the word drawn before the work starts, and taken away after it
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    await locale.setLang(lang);
    await WidgetsBinding.instance.endOfFrame;
    navigator.pop();
  }

  /// Asks before wiping progress: a reset cannot be undone, and the rows sit
  /// where a stray tap lands. True only for an explicit yes.
  static Future<bool> _confirm(BuildContext context, String lang,
      String titleKey, String messageKey) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) {
        final scheme = Theme.of(dialog).colorScheme;
        final dark = Theme.of(dialog).brightness == Brightness.dark;
        return AlertDialog(
          title: Text(tr(lang, titleKey)),
          content: Text(tr(lang, messageKey)),
          // Two solid buttons of one height, as the design has them: a blue
          // "Yes" and a red "No" twice its width - the safe answer is the one a
          // quick tap lands on.
          actions: [
            Row(
              children: [
                Expanded(
                  child: _dialogButton(
                      tr(lang, 'yes'),
                      dark
                          ? scheme.secondaryContainer
                          : scheme.secondaryFixedDim,
                      dark
                          ? scheme.onSecondaryContainer
                          : scheme.onSecondaryFixed,
                      () => Navigator.of(dialog).pop(true)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: _dialogButton(
                      tr(lang, 'no'),
                      dark ? _redOnDark : _redOnLight,
                      dark ? Colors.white : _redTextOnLight,
                      () => Navigator.of(dialog).pop(false)),
                ),
              ],
            ),
          ],
        );
      },
    );
    return yes ?? false;
  }

  /// What is read out to hear the volume by.
  static const volumeSample = 'Hello! This is how loud I will read to you.';

  static void _readSample() => TtsService.shared.speak(volumeSample);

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
      body: PageList(
          builder: (c, sides) => ListView(
                controller: c,
                padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom) + sides,
                scrollCacheExtent:
                    wholeList, // a still scrollbar (whole_list.dart)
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
                        child: SideScrolled(
                            builder: (c) => SingleChildScrollView(
                                controller: c,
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
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .primary)
                                              : null,
                                          selected: e.key == lang,
                                          onTap: () {
                                            Navigator.of(sheet).pop();
                                            if (e.key != lang) {
                                              _switchLanguage(
                                                  context, locale, e.key);
                                            }
                                          },
                                        ),
                                    const SizedBox(height: 8),
                                  ],
                                ))),
                      ),
                    ),
                  ),
                  // Theme: follow the system, or force light / dark. The name
                  // and the switch side by side, or the switch under the name
                  // when they do not fit (a large text size): squeezed
                  // beside it, the name broke in two ("The / me")
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 8,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.brightness_6_outlined),
                            const SizedBox(width: 16),
                            Text(tr(lang, 'theme'),
                                style: Theme.of(context).textTheme.titleMedium),
                          ],
                        ),
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(
                                value: 'system',
                                icon: const Icon(Icons.brightness_auto),
                                tooltip: tr(lang, 'theme_system')),
                            ButtonSegment(
                                value: 'light',
                                icon: const Icon(Icons.light_mode_outlined),
                                tooltip: tr(lang, 'theme_light')),
                            ButtonSegment(
                                value: 'dark',
                                icon: const Icon(Icons.dark_mode_outlined),
                                tooltip: tr(lang, 'theme_dark')),
                          ],
                          selected: {themeStore.name},
                          onSelectionChanged: (s) =>
                              themeStore.setMode(s.first),
                        ),
                      ],
                    ),
                  ),
                  // Text size (accessibility): a slider, with a smaller and a larger
                  // "A" either side and the size in per cent.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Row(
                      children: [
                        const Icon(Icons.format_size),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(tr(lang, 'text_size'),
                              style: Theme.of(context).textTheme.titleMedium),
                        ),
                      ],
                    ),
                  ),
                  // any size from 80% to as large as the window's width
                  // allows - 200% on a phone, 400% on a computer - shown as
                  // it is here: a larger one chosen in a wider window is
                  // kept for when the window is wide again
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 12, 8),
                    child: SizeSlider(
                      value: math.min(
                          textScale.scale,
                          TextScaleStore.maxFor(
                              MediaQuery.sizeOf(context).width)),
                      min: TextScaleStore.min,
                      max: TextScaleStore.maxFor(
                          MediaQuery.sizeOf(context).width),
                      step: TextScaleStore.step,
                      onChanged: textScale.setScale,
                    ),
                  ),
                  // Speech volume: how loud the app reads out - from silent to
                  // the voice's own loudness, slid or typed. Moving it is
                  // silent: the speaker beside it reads a sentence at the
                  // volume, when it is pressed.
                  ValueListenableBuilder<int>(
                    valueListenable: TtsService.shared.volume,
                    builder: (context, volume, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Row(
                            children: [
                              Icon(volume == 0
                                  ? Icons.voice_over_off_outlined
                                  : Icons.record_voice_over_outlined),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Text(tr(lang, 'speech_volume'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 12, 8),
                          child: SizeSlider(
                            name: 'volume',
                            value: volume / 100,
                            min: 0,
                            max: 1,
                            step: 0.1,
                            action: IconButton(
                              key: const ValueKey('volume-sample'),
                              tooltip: tr(lang, 'listen'),
                              onPressed: volume == 0 ? null : _readSample,
                              icon: Icon(volume == 0
                                  ? Icons.volume_off
                                  : Icons.volume_up),
                            ),
                            onChanged: (v) =>
                                TtsService.shared.setVolume((v * 100).round()),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Listen beside Copy on selected text - on, or turned off
                  // here; the speakers stay either way. Its check mark is an
                  // icon, at the icons' size: a check box keeps its own 18
                  // pixels, the smallest thing on the screen at 300%.
                  ValueListenableBuilder<bool>(
                    valueListenable: TtsService.shared.listenInMenu,
                    builder: (context, on, _) => MergeSemantics(
                      child: ListTile(
                        key: const ValueKey('listen-in-menu'),
                        leading: const Icon(Icons.content_copy_outlined),
                        // between the two icons on a phone at 200%,
                        // «Прослушать» broke in two: a little smaller instead
                        title: WholeWords(tr(lang, 'listen_in_menu')),
                        subtitle: WholeWords(tr(lang, 'listen_in_menu_sub')),
                        trailing: Semantics(
                          checked: on,
                          child: Icon(
                              on
                                  ? Icons.check_box
                                  : Icons.check_box_outline_blank,
                              color: on
                                  ? Theme.of(context).colorScheme.primary
                                  : null),
                        ),
                        onTap: () => TtsService.shared.setListenInMenu(!on),
                      ),
                    ),
                  ),
                  // a word list's search and filters: kept over it, or the
                  // top of its page, scrolled away with it
                  ValueListenableBuilder<bool>(
                    valueListenable: ListHeader.instance.stays,
                    builder: (context, on, _) => MergeSemantics(
                      child: ListTile(
                        key: const ValueKey('list-header-stays'),
                        leading: const Icon(Icons.push_pin_outlined),
                        title: WholeWords(tr(lang, 'list_header_stays')),
                        subtitle: WholeWords(tr(lang, 'list_header_stays_sub')),
                        trailing: Semantics(
                          checked: on,
                          child: Icon(
                              on
                                  ? Icons.check_box
                                  : Icons.check_box_outline_blank,
                              color: on
                                  ? Theme.of(context).colorScheme.primary
                                  : null),
                        ),
                        onTap: () => ListHeader.instance.setStays(!on),
                      ),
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
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(tr(lang, 'grammar_reset_done'))));
                      }
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.restart_alt),
                    title: Text(tr(lang, 'reset_words')),
                    subtitle: Text(tr(lang, 'reset_words_sub')),
                    onTap: () async {
                      if (!await _confirm(context, lang, 'reset_words',
                          'confirm_reset_words')) {
                        return;
                      }
                      await words.reset();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(tr(lang, 'words_reset_done'))));
                      }
                    },
                  ),
                  if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS))
                    Builder(builder: (context) {
                      final pin = context.watch<WindowPinStore>();
                      return Column(
                        children: [
                          SwitchListTile(
                            secondary: const Icon(Icons.push_pin_outlined),
                            title: Text(tr3(
                              lang,
                              'Always on Top (Ctrl+T)',
                              'Поверх всех окон (Ctrl+T)',
                              'Zawsze na wierzchu (Ctrl+T)',
                            )),
                            subtitle: Text(tr3(
                              lang,
                              'Keep this window pinned in front of other windows',
                              'Закрепляет окно поверх остальных окон',
                              'Utrzymuje to okno nad pozostałymi oknami',
                            )),
                            value: pin.alwaysOnTop,
                            onChanged: (v) => pin.setAlwaysOnTop(v),
                          ),
                          const Divider(),
                        ],
                      );
                    }),
                  ListTile(
                    leading: const Icon(Icons.upload_file_outlined),
                    title: Text(tr3(
                      lang,
                      'Export progress (JSON)',
                      'Экспорт прогресса (JSON)',
                      'Eksportuj postęp (JSON)',
                    )),
                    subtitle: Text(tr3(
                      lang,
                      'Save or copy completed lessons, practice counters, and known words',
                      'Сохранить или скопировать пройденные уроки, практику и изученные слова',
                      'Zapisz lub skopiuj ukończone lekcje, ćwiczenia i znane słowa',
                    )),
                    onTap: () => showExportProgressDialog(
                      context,
                      progress: context.read<ProgressStore>(),
                      words: context.read<WordsStore>(),
                      lang: lang,
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.download_for_offline_outlined),
                    title: Text(tr3(
                      lang,
                      'Import progress (JSON)',
                      'Импорт прогресса (JSON)',
                      'Importuj postęp (JSON)',
                    )),
                    subtitle: Text(tr3(
                      lang,
                      'Restore or merge lessons & words progress from a backup file or JSON',
                      'Восстановить или объединить прогресс из файла резервной копии или JSON',
                      'Przywróć lub połącz postęp z pliku kopii zapasowej lub JSON',
                    )),
                    onTap: () => showImportProgressDialog(
                      context,
                      progress: context.read<ProgressStore>(),
                      words: context.read<WordsStore>(),
                      lang: lang,
                    ),
                  ),
                  Builder(builder: (context) {
                    final loc = context.watch<LocaleStore>();
                    return Column(
                      children: [
                        SwitchListTile(
                          secondary: const Icon(Icons.download_outlined),
                          title: Text(tr3(
                            lang,
                            'Show download buttons',
                            'Кнопки скачивания',
                            'Przyciski pobierania',
                          )),
                          subtitle: Text(tr3(
                            lang,
                            'Enable or hide download buttons in Books, Lessons, and Vocabulary',
                            'Включить или скрыть кнопки скачивания в Книгах, Уроках и Словаре',
                            'Włącz lub ukryj przyciski pobierania w Książkach, Lekcjach i Słowniku',
                          )),
                          value: loc.downloadsEnabled,
                          onChanged: (v) => loc.setDownloadsEnabled(v),
                        ),
                        SwitchListTile(
                          secondary: const Icon(Icons.school_outlined),
                          title: Text(tr3(
                            lang,
                            '"Mark as known" in Next/Prev bar',
                            '«Знаю слово» в панели Назад/Дальше',
                            '«Znam słowo» na pasku Poprz./Nast.',
                          )),
                          subtitle: Text(tr3(
                            lang,
                            'Show a smaller "Mark as known" button first, before equal-sized Prev and Next buttons',
                            'Показать уменьшенную кнопку «Знаю слово» слева перед равными кнопками Назад и Дальше',
                            'Pokaż mniejszy przycisk «Znam słowo» po lewej przed równymi przyciskami Poprz. i Nast.',
                          )),
                          value: loc.knownInBottomBar,
                          onChanged: (v) => loc.setKnownInBottomBar(v),
                        ),
                        SwitchListTile(
                          secondary: const Icon(Icons.help_outline),
                          title: Text(tr3(
                            lang,
                            'Disable Yes/No for "Mark as known"',
                            'Отключить «Да/Нет» для «Знаю слово»',
                            'Wyłącz Tak/Nie dla «Znam słowo»',
                          )),
                          subtitle: Text(tr3(
                            lang,
                            'Skip Yes/No confirmation when marking words as known (only for Mark as known)',
                            'Не спрашивать «Да/Нет» при отметке слова изученным (только для «Знаю слово»)',
                            'Pomiń pytanie Tak/Nie przy oznaczaniu słowa jako znanego (tylko dla «Znam słowo»)',
                          )),
                          value: loc.disableKnownConfirm,
                          onChanged: (v) => loc.setDisableKnownConfirm(v),
                        ),
                        SwitchListTile(
                          secondary: const Icon(Icons.search),
                          title: Text(tr3(
                            lang,
                            'Search bar in Lessons & Books',
                            'Поиск в Уроках и Книгах',
                            'Wyszukiwanie w Lekcjach i Książkach',
                          )),
                          subtitle: Text(tr3(
                            lang,
                            'Show the top search bar on the Lessons and Books screens (off by default)',
                            'Показывать строку поиска на главных экранах Уроков и Книг (по умолчанию выкл.)',
                            'Pokaż pasek wyszukiwania na głównych ekranach Lekcji i Książek (domyślnie wył.)',
                          )),
                          value: loc.topSearchInLessonsAndBooks,
                          onChanged: (v) => loc.setTopSearchInLessonsAndBooks(v),
                        ),
                      ],
                    );
                  }),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: Text(tr3(
                      lang,
                      'About English Trainer',
                      'О программе English Trainer',
                      'O aplikacji English Trainer',
                    )),
                    subtitle: const Text(appVersion),
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('English Trainer'),
                        content: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr3(
                                    lang,
                                    'Version $appVersion',
                                    'Версия $appVersion',
                                    'Wersja $appVersion',
                                  ),
                                  style: Theme.of(ctx).textTheme.titleSmall,
                                ),
                                const SizedBox(height: 12),
                                Text(tr3(
                                  lang,
                                  'Offline English learning app with lessons, interactive practice, vocabulary, book chapters, and guides.',
                                  'Офлайн-приложение для изучения английского языка: уроки, практика, словарь, книга и руководства.',
                                  'Aplikacja offline do nauki języka angielskiego: lekcje, ćwiczenia, słownictwo, książka i poradniki.',
                                )),
                              ],
                            ),
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              showLicensePage(
                                context: context,
                                applicationName: 'English Trainer',
                                applicationVersion: appVersion,
                              );
                            },
                            child: Text(tr3(lang, 'View licenses', 'Лицензии', 'Licencje')),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(tr3(lang, 'Close', 'Закрыть', 'Zamknij')),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              )),
    );
  }
}
