import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'content_repository.dart';
import 'models.dart';
import 'strings.dart';
import 'vocab_models.dart';
import 'vocab_repository.dart';
import 'words_store.dart';

String _safeFileName(String raw) {
  final cleaned = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\u0400-\u04ff\u0100-\u017f]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  if (cleaned.isEmpty) return 'english_trainer_export';
  return cleaned.length > 64 ? cleaned.substring(0, 64) : cleaned;
}

String buildChapterMarkdown({
  required Lesson chapter,
  required ContentRepository repo,
  required String lang,
}) {
  final heading = chapter.isAppendix || chapter.isDoc
      ? chapter.topicFor(lang)
      : '${chapter.number}. ${chapter.topicFor(lang)}';
  final partTitle =
      chapter.part.isNotEmpty ? repo.partNameFor(chapter, lang) : '';
  final buf = StringBuffer();
  buf.writeln('# $heading');
  if (partTitle.isNotEmpty) {
    buf.writeln();
    buf.writeln('_${partTitle}_');
  }
  buf.writeln();
  buf.writeln(chapter.grammarFor(lang).trim());
  buf.writeln();
  return buf.toString();
}

String buildBookMarkdown({
  required BookInfo book,
  required ContentRepository repo,
  required String lang,
}) {
  final buf = StringBuffer();
  buf.writeln('# ${book.titleFor(lang)}');
  final sub = book.subtitleFor(lang).trim();
  if (sub.isNotEmpty) {
    buf.writeln();
    buf.writeln('_${sub}_');
  }
  buf.writeln();
  String? currentPart;
  for (final ch in book.chapters) {
    if (ch.part.isNotEmpty && ch.part != currentPart) {
      currentPart = ch.part;
      buf.writeln('---');
      buf.writeln();
      buf.writeln('## ${repo.partNameFor(ch, lang)}');
      buf.writeln();
    }
    final heading = ch.isAppendix || ch.isDoc
        ? ch.topicFor(lang)
        : '${ch.number}. ${ch.topicFor(lang)}';
    buf.writeln('### $heading');
    buf.writeln();
    buf.writeln(ch.grammarFor(lang).trim());
    buf.writeln();
  }
  return buf.toString();
}

List<Directory> _exportDirCandidates() {
  final candidates = <Directory>[];
  final env = Platform.environment;

  if (Platform.isLinux || Platform.isMacOS) {
    final home = env['HOME'] ?? '';
    if (home.isNotEmpty) {
      candidates.add(Directory('$home/Downloads'));
      candidates.add(Directory('$home/Documents'));
      candidates.add(Directory(home));
    }
  } else if (Platform.isWindows) {
    final home = env['USERPROFILE'] ?? '';
    if (home.isNotEmpty) {
      candidates.add(Directory('$home\\Downloads'));
      candidates.add(Directory('$home\\Documents'));
      candidates.add(Directory(home));
    }
  } else if (Platform.isAndroid) {
    candidates.add(Directory('/storage/emulated/0/Download'));
    candidates.add(Directory('/storage/emulated/0/Documents'));
  }
  candidates.add(Directory.systemTemp);
  return candidates;
}

Future<String?> _resolveExportPath(String fileName) async {
  if (kIsWeb) return null;
  final sep = Platform.pathSeparator;
  for (final dir in _exportDirCandidates()) {
    try {
      if (await dir.exists()) {
        return '${dir.path}$sep$fileName';
      }
      if (!Platform.isAndroid || !dir.path.startsWith('/storage/')) {
        return '${dir.path}$sep$fileName';
      }
    } catch (_) {}
  }
  return '${Directory.systemTemp.path}$sep$fileName';
}

Future<String?> _saveTextFile(String fileName, String text) async {
  if (kIsWeb) return null;
  final sep = Platform.pathSeparator;
  final bytes = utf8.encode(text);

  for (final dir in _exportDirCandidates()) {
    try {
      if (!await dir.exists()) {
        if (Platform.isAndroid && dir.path.startsWith('/storage/')) {
          continue;
        }
        await dir.create(recursive: true);
      }
      final file = File('${dir.path}$sep$fileName');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      // Try next writable folder
    }
  }
  return null;
}

Future<bool> _confirmExportDialog(
  BuildContext context, {
  required String title,
  required String promptText,
  required String? targetPath,
  required String kb,
  required String lang,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(promptText),
              const SizedBox(height: 12),
              Text(
                tr3(
                  lang,
                  'File path ($kb KB):',
                  'Путь к файлу ($kb КБ):',
                  'Ścieżka pliku ($kb KB):',
                ),
                style: Theme.of(ctx).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  targetPath ??
                      tr3(
                        lang,
                        'Clipboard (web browser)',
                        'Буфер обмена (браузер)',
                        'Schowek (przeglądarka)',
                      ),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(tr3(lang, 'No', 'Нет', 'Nie')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(tr3(lang, 'Yes', 'Да', 'Tak')),
        ),
      ],
    ),
  );
  return res == true;
}

Future<void> _exportTextDialog(
  BuildContext context, {
  required String dialogTitle,
  required String confirmPrompt,
  required String copyLabel,
  required String copiedSnack,
  required String fileName,
  required String content,
  required String lang,
}) async {
  final kb = (utf8.encode(content).length / 1024.0).toStringAsFixed(1);
  final plannedPath = await _resolveExportPath(fileName);
  if (!context.mounted) return;

  final ok = await _confirmExportDialog(
    context,
    title: dialogTitle,
    promptText: confirmPrompt,
    targetPath: plannedPath,
    kb: kb,
    lang: lang,
  );
  if (!ok || !context.mounted) return;

  final savedPath = await _saveTextFile(fileName, content);
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(dialogTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (savedPath != null) ...[
                Text(
                  tr3(
                    lang,
                    'Saved file ($kb KB):',
                    'Файл сохранён ($kb КБ):',
                    'Zapisano plik ($kb KB):',
                  ),
                  style: Theme.of(ctx).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    savedPath,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ),
              ] else ...[
                Text(
                  tr3(
                    lang,
                    'Could not write directly to storage ($kb KB). Use "$copyLabel" below to paste or save it anywhere.',
                    'Не удалось сохранить файл напрямую ($kb КБ). Нажмите «$copyLabel», чтобы вставить или сохранить текст.',
                    'Nie można zapisać pliku bezpośrednio ($kb KB). Użyj «$copyLabel» poniżej, aby wkleić lub zapisać tekst.',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.copy_outlined),
          label: Text(copyLabel),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: content));
            if (ctx.mounted) Navigator.pop(ctx);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('$copiedSnack ($kb KB)')),
              );
            }
          },
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(tr3(lang, 'Close', 'Закрыть', 'Zamknij')),
        ),
      ],
    ),
  );
}

Future<void> exportBookAsMarkdown(
  BuildContext context, {
  required BookInfo book,
  required ContentRepository repo,
  required String lang,
}) async {
  final md = buildBookMarkdown(book: book, repo: repo, lang: lang);
  final fileName = '${_safeFileName(book.titleFor(lang))}_$lang.md';
  await _exportTextDialog(
    context,
    dialogTitle: tr3(
      lang,
      'Export as Markdown (.md)',
      'Экспорт в Markdown (.md)',
      'Eksport do Markdown (.md)',
    ),
    confirmPrompt: tr3(
      lang,
      'Export "${book.titleFor(lang)}" (${book.chapters.length} chapters)?',
      'Экспортировать «${book.titleFor(lang)}» (глав: ${book.chapters.length})?',
      'Eksportować «${book.titleFor(lang)}» (rozdziałów: ${book.chapters.length})?',
    ),
    copyLabel: tr3(lang, 'Copy Markdown', 'Копировать Markdown', 'Kopiuj Markdown'),
    copiedSnack: tr3(
      lang,
      'Markdown copied to clipboard',
      'Markdown скопирован в буфер обмена',
      'Skopiowano Markdown do schowka',
    ),
    fileName: fileName,
    content: md,
    lang: lang,
  );
}

Future<void> exportChapterAsMarkdown(
  BuildContext context, {
  required Lesson chapter,
  required ContentRepository repo,
  required String lang,
}) async {
  final md = buildChapterMarkdown(chapter: chapter, repo: repo, lang: lang);
  final prefix = chapter.isAppendix || chapter.isDoc ? '' : 'ch${chapter.number}_';
  final fileName = '${prefix}${_safeFileName(chapter.topicFor(lang))}_$lang.md';
  await _exportTextDialog(
    context,
    dialogTitle: tr3(
      lang,
      'Export as Markdown (.md)',
      'Экспорт в Markdown (.md)',
      'Eksport do Markdown (.md)',
    ),
    confirmPrompt: tr3(
      lang,
      'Export chapter "${chapter.topicFor(lang)}"?',
      'Экспортировать главу «${chapter.topicFor(lang)}»?',
      'Eksportować rozdział «${chapter.topicFor(lang)}»?',
    ),
    copyLabel: tr3(lang, 'Copy Markdown', 'Копировать Markdown', 'Kopiuj Markdown'),
    copiedSnack: tr3(
      lang,
      'Markdown copied to clipboard',
      'Markdown скопирован в буфер обмена',
      'Skopiowano Markdown do schowka',
    ),
    fileName: fileName,
    content: md,
    lang: lang,
  );
}

String _decodeHtmlEntities(String s) {
  return s
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&mdash;', '—')
      .replaceAll('&ndash;', '–')
      .replaceAll('&hellip;', '…')
      .replaceAll('&laquo;', '«')
      .replaceAll('&raquo;', '»');
}

String _htmlPiecesToMarkdown(List<String> pieces) {
  var s = pieces.join('\n\n');
  s = s.replaceAll(RegExp(r'<style\b[^>]*>[\s\S]*?</style>', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'<script\b[^>]*>[\s\S]*?</script>', caseSensitive: false), '');
  s = s.replaceAllMapped(
    RegExp(r'<h([1-4])\b[^>]*>([\s\S]*?)</h\1>', caseSensitive: false),
    (m) => '\n\n${'#' * int.parse(m.group(1)!)} ${m.group(2)!.replaceAll(RegExp(r'<[^>]+>'), '').trim()}\n\n',
  );
  s = s.replaceAllMapped(
    RegExp(r'<(?:strong|b)\b[^>]*>([\s\S]*?)</(?:strong|b)>', caseSensitive: false),
    (m) => '**${m.group(1)!.trim()}**',
  );
  s = s.replaceAllMapped(
    RegExp(r'<(?:em|i)\b[^>]*>([\s\S]*?)</(?:em|i)>', caseSensitive: false),
    (m) => '*${m.group(1)!.trim()}*',
  );
  s = s.replaceAllMapped(
    RegExp(r'<tr\b[^>]*>([\s\S]*?)</tr>', caseSensitive: false),
    (m) {
      final cells = RegExp(r'<t[hd]\b[^>]*>([\s\S]*?)</t[hd]>', caseSensitive: false)
          .allMatches(m.group(1)!)
          .map((c) => c.group(1)!.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim())
          .toList();
      if (cells.isEmpty) return '';
      return '\n| ${cells.join(' | ')} |';
    },
  );
  s = s.replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n- ');
  s = s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  s = s.replaceAll(RegExp(r'</(?:p|div|li|ul|ol|table|blockquote|section)>', caseSensitive: false), '\n\n');
  s = s.replaceAll(RegExp(r'<[^>]+>'), '');
  s = _decodeHtmlEntities(s);
  s = s.replaceAll(RegExp(r'[ \t]+\n'), '\n');
  s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return s.trim();
}

String _lessonBodyMarkdown(Lesson lesson, String lang) {
  if (lang == 'pl') {
    if (lesson.grammarMdPl.trim().isNotEmpty) return lesson.grammarMdPl.trim();
    final plHtml = lesson.htmlFor(false, lang: 'pl');
    if (plHtml.isNotEmpty) {
      final converted = _htmlPiecesToMarkdown(plHtml);
      if (converted.isNotEmpty) return converted;
    }
  }
  final md = lesson.grammarFor(lang).trim();
  if (md.isNotEmpty) return md;
  final html = lesson.htmlFor(false, lang: lang);
  if (html.isNotEmpty) return _htmlPiecesToMarkdown(html);
  return '';
}

String buildLessonMarkdown({
  required Lesson lesson,
  required ContentRepository repo,
  required String lang,
}) {
  final buf = StringBuffer();
  buf.writeln('# ${tr(lang, 'lesson')} ${lesson.displayNo}. ${lesson.topicFor(lang)}');
  if (lesson.part.trim().isNotEmpty) {
    buf.writeln();
    buf.writeln('_${repo.partNameFor(lesson, lang)}_');
  }
  final body = _lessonBodyMarkdown(lesson, lang);
  if (body.isNotEmpty) {
    buf.writeln();
    buf.writeln(body);
  }
  buf.writeln();
  return buf.toString();
}

String buildLessonGroupMarkdown({
  required LessonGroup group,
  required ContentRepository repo,
  required String lang,
}) {
  final buf = StringBuffer();
  buf.writeln('# ${group.titleFor(lang)}');
  final sub = group.descriptionFor(lang).trim();
  if (sub.isNotEmpty) {
    buf.writeln();
    buf.writeln('_${sub}_');
  }
  buf.writeln();
  for (final lesson in group.lessons) {
    buf.writeln('---');
    buf.writeln();
    buf.writeln('## ${tr(lang, 'lesson')} ${lesson.displayNo}. ${lesson.topicFor(lang)}');
    buf.writeln();
    final body = _lessonBodyMarkdown(lesson, lang);
    if (body.isNotEmpty) {
      buf.writeln(body);
      buf.writeln();
    }
  }
  return buf.toString();
}

Future<void> exportLessonAsMarkdown(
  BuildContext context, {
  required Lesson lesson,
  required ContentRepository repo,
  required String lang,
}) async {
  final md = buildLessonMarkdown(lesson: lesson, repo: repo, lang: lang);
  final fileName = 'lesson${lesson.displayNo}_${_safeFileName(lesson.topicFor(lang))}_$lang.md';
  await _exportTextDialog(
    context,
    dialogTitle: tr3(
      lang,
      'Export as Markdown (.md)',
      'Экспорт в Markdown (.md)',
      'Eksport do Markdown (.md)',
    ),
    confirmPrompt: tr3(
      lang,
      'Export lesson "${lesson.topicFor(lang)}"?',
      'Экспортировать урок «${lesson.topicFor(lang)}»?',
      'Eksportować lekcję «${lesson.topicFor(lang)}»?',
    ),
    copyLabel: tr3(lang, 'Copy Markdown', 'Копировать Markdown', 'Kopiuj Markdown'),
    copiedSnack: tr3(
      lang,
      'Markdown copied to clipboard',
      'Markdown скопирован в буфер обмена',
      'Skopiowano Markdown do schowka',
    ),
    fileName: fileName,
    content: md,
    lang: lang,
  );
}

Future<void> exportLessonGroupAsMarkdown(
  BuildContext context, {
  required LessonGroup group,
  required ContentRepository repo,
  required String lang,
}) async {
  final md = buildLessonGroupMarkdown(group: group, repo: repo, lang: lang);
  final fileName = '${_safeFileName(group.titleFor(lang))}_$lang.md';
  await _exportTextDialog(
    context,
    dialogTitle: tr3(
      lang,
      'Export as Markdown (.md)',
      'Экспорт в Markdown (.md)',
      'Eksport do Markdown (.md)',
    ),
    confirmPrompt: tr3(
      lang,
      'Export "${group.titleFor(lang)}" (${group.lessons.length} lessons)?',
      'Экспортировать «${group.titleFor(lang)}» (уроков: ${group.lessons.length})?',
      'Eksportować «${group.titleFor(lang)}» (lekcji: ${group.lessons.length})?',
    ),
    copyLabel: tr3(lang, 'Copy Markdown', 'Копировать Markdown', 'Kopiuj Markdown'),
    copiedSnack: tr3(
      lang,
      'Markdown copied to clipboard',
      'Markdown скопирован в буфер обмена',
      'Skopiowano Markdown do schowka',
    ),
    fileName: fileName,
    content: md,
    lang: lang,
  );
}

String buildWordsListJson({
  required List<Word> words,
  required VocabRepository vocab,
  required WordsStore store,
  required String lang,
  String? listTitle,
}) {
  final sorted = List<Word>.from(words)
    ..sort((a, b) => a.word.toLowerCase().compareTo(b.word.toLowerCase()));
  var knownCount = 0;
  final wordItems = <Map<String, dynamic>>[];
  for (final w in sorted) {
    final isKnown = store.isKnown(w.word);
    if (isKnown) knownCount++;
    final lvl = levelLabel(lang, vocab.levelNames[w.level] ?? w.levelName);
    final pl = w.translationsFor('pl');
    final entry = <String, dynamic>{
      'word': w.word,
      'known': isKnown,
      'level': w.level,
      'levelName': lvl,
      'pos': w.pos,
      'translations': w.translationsFor(lang),
      'ru': w.ru,
      'pl': pl,
    };
    if (w.extraTranslations.isNotEmpty) {
      entry['extraTranslations'] = w.extraTranslations;
    }
    wordItems.add(entry);
  }
  final title = listTitle ??
      tr3(
        lang,
        'English Trainer — All Words',
        'English Trainer — Все слова',
        'English Trainer — Wszystkie słowa',
      );
  final payload = <String, dynamic>{
    'title': title,
    'language': lang,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'totalWords': sorted.length,
    'knownWords': knownCount,
    'words': wordItems,
  };
  return '${const JsonEncoder.withIndent('  ').convert(payload)}\n';
}

Future<void> exportAllWordsList(
  BuildContext context, {
  required VocabRepository vocab,
  required WordsStore store,
  required String lang,
  List<Word>? words,
  String? listTitle,
}) async {
  final list = words ?? vocab.words;
  final jsonContent = buildWordsListJson(
    words: list,
    vocab: vocab,
    store: store,
    lang: lang,
    listTitle: listTitle,
  );
  final base = listTitle != null && listTitle.trim().isNotEmpty
      ? _safeFileName(listTitle)
      : 'all_words';
  final fileName = '${base}_$lang.json';
  final label = listTitle ??
      tr3(lang, 'All words', 'Все слова', 'Wszystkie słowa');
  await _exportTextDialog(
    context,
    dialogTitle: tr3(
      lang,
      'Export Words List (.json)',
      'Экспорт списка слов (.json)',
      'Eksport listy słów (.json)',
    ),
    confirmPrompt: tr3(
      lang,
      'Do you want to export "$label" (${list.length} words) as JSON?',
      'Экспортировать «$label» (слов: ${list.length}) в JSON?',
      'Czy chcesz wyeksportować «$label» (słów: ${list.length}) jako JSON?',
    ),
    copyLabel: tr3(lang, 'Copy JSON', 'Копировать JSON', 'Kopiuj JSON'),
    copiedSnack: tr3(
      lang,
      'Word list JSON copied to clipboard',
      'JSON списка слов скопирован в буфер обмена',
      'JSON listy słów skopiowany do schowka',
    ),
    fileName: fileName,
    content: jsonContent,
    lang: lang,
  );
}
