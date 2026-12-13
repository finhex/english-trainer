import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'progress_store.dart';
import 'strings.dart';
import 'words_store.dart';

List<Directory> _backupDirs() {
  if (kIsWeb) return const [];
  final dirs = <Directory>[];
  final env = Platform.environment;
  if (Platform.isLinux || Platform.isMacOS) {
    final home = env['HOME'] ?? '';
    if (home.isNotEmpty) {
      dirs.add(Directory('$home/Downloads'));
      dirs.add(Directory('$home/Documents'));
      dirs.add(Directory(home));
    }
  } else if (Platform.isWindows) {
    final home = env['USERPROFILE'] ?? '';
    if (home.isNotEmpty) {
      dirs.add(Directory('$home\\Downloads'));
      dirs.add(Directory('$home\\Documents'));
      dirs.add(Directory(home));
    }
  } else if (Platform.isAndroid) {
    dirs.add(Directory('/storage/emulated/0/Download'));
    dirs.add(Directory('/storage/emulated/0/Documents'));
  }
  dirs.add(Directory.systemTemp);
  return dirs;
}

Future<String?> _writeProgressFile(String fileName, String jsonStr) async {
  if (kIsWeb) return null;
  final sep = Platform.pathSeparator;
  final bytes = utf8.encode(jsonStr);
  for (final dir in _backupDirs()) {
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
    } catch (_) {}
  }
  return null;
}

Future<List<File>> _findSavedBackupFiles() async {
  if (kIsWeb) return const [];
  final found = <File>[];
  final seen = <String>{};
  for (final dir in _backupDirs()) {
    try {
      if (!await dir.exists()) continue;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.path.split(Platform.pathSeparator).last.toLowerCase();
        if (name.startsWith('english_trainer_progress') && name.endsWith('.json')) {
          if (seen.add(entity.path)) found.add(entity);
        }
      }
    } catch (_) {}
  }
  found.sort((a, b) {
    try {
      return b.lastModifiedSync().compareTo(a.lastModifiedSync());
    } catch (_) {
      return b.path.compareTo(a.path);
    }
  });
  return found.take(8).toList();
}

String buildProgressBackupJson({
  required ProgressStore progress,
  required WordsStore words,
}) {
  final payload = <String, dynamic>{
    'app': 'english_trainer',
    'formatVersion': 1,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'lessons': progress.exportData(),
    'words': words.exportData(),
  };
  return const JsonEncoder.withIndent('  ').convert(payload);
}

Future<void> showExportProgressDialog(
  BuildContext context, {
  required ProgressStore progress,
  required WordsStore words,
  required String lang,
}) async {
  final jsonStr = buildProgressBackupJson(progress: progress, words: words);
  final now = DateTime.now();
  final stamp =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  final fileName = 'english_trainer_progress_$stamp.json';
  final savedPath = await _writeProgressFile(fileName, jsonStr);
  final lessonsData = progress.exportData();
  final wordsData = words.exportData();
  final doneCnt = (lessonsData['completedPractices'] as List).length;
  final inProgCnt = (lessonsData['practiceProgress'] as Map).length;
  final knownCnt = (wordsData['knownWords'] as List).length;
  final histCnt = (wordsData['history'] as List).length;

  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr3(
        lang,
        'Export Progress',
        'Экспорт прогресса',
        'Eksport postępu',
      )),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr3(
                lang,
                'Included: $doneCnt completed practices, $inProgCnt saved counters, $knownCnt known words, $histCnt history entries.',
                'Сохранено: $doneCnt завершённых практик, $inProgCnt счётчиков прогресса, $knownCnt изученных слов, $histCnt в истории.',
                'Zapisano: $doneCnt ukończonych ćwiczeń, $inProgCnt liczników, $knownCnt znanych słów, $histCnt wpisów historii.',
              )),
              const SizedBox(height: 12),
              if (savedPath != null) ...[
                Text(
                  tr3(
                    lang,
                    'Saved backup file:',
                    'Файл резервной копии сохранён:',
                    'Zapisano plik kopii zapasowej:',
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
                    savedPath,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ),
              ] else ...[
                Text(tr3(
                  lang,
                  'Could not write file directly to storage. Tap "Copy JSON" below to save or transfer your progress.',
                  'Не удалось записать файл напрямую. Нажмите «Копировать JSON» ниже, чтобы сохранить или перенести прогресс.',
                  'Nie udało się zapisać pliku bezpośrednio. Kliknij «Kopiuj JSON» poniżej, aby zapisać lub przenieść postęp.',
                )),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.copy_outlined),
          label: Text(tr3(lang, 'Copy JSON', 'Копировать JSON', 'Kopiuj JSON')),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: jsonStr));
            if (ctx.mounted) Navigator.pop(ctx);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(tr3(
                    lang,
                    'Progress JSON copied to clipboard',
                    'Прогресс (JSON) скопирован в буфер обмена',
                    'Skopiowano JSON postępu do schowka',
                  )),
                ),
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

Future<void> showImportProgressDialog(
  BuildContext context, {
  required ProgressStore progress,
  required WordsStore words,
  required String lang,
}) async {
  final savedFiles = await _findSavedBackupFiles();
  if (!context.mounted) return;

  final pathCtrl = TextEditingController(
    text: savedFiles.isNotEmpty ? savedFiles.first.path : '',
  );
  final jsonCtrl = TextEditingController();
  var replaceExisting = false;
  String? errorMsg;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        Future<void> applyRawJson(String raw) async {
          try {
            final parsed = jsonDecode(raw);
            if (parsed is! Map<String, dynamic>) {
              throw const FormatException('Root JSON must be an object');
            }
            final lessonsObj = parsed['lessons'] is Map<String, dynamic>
                ? parsed['lessons'] as Map<String, dynamic>
                : parsed;
            final wordsObj = parsed['words'] is Map<String, dynamic>
                ? parsed['words'] as Map<String, dynamic>
                : null;

            final lRes = await progress.importData(
              lessonsObj,
              replace: replaceExisting,
            );
            ({int known, int history})? wRes;
            if (wordsObj != null) {
              wRes = await words.importData(
                wordsObj,
                replace: replaceExisting,
              );
            }
            if (ctx.mounted) Navigator.pop(ctx);
            if (context.mounted) {
              final msg = tr3(
                lang,
                'Imported: ${lRes.completed} completed practices, ${lRes.inProgress} counters'
                    '${wRes != null ? ', ${wRes.known} known words' : ''}.',
                'Импортировано: ${lRes.completed} завершённых практик, ${lRes.inProgress} счётчиков'
                    '${wRes != null ? ', ${wRes.known} изученных слов' : ''}.',
                'Zaimportowano: ${lRes.completed} ukończonych ćwiczeń, ${lRes.inProgress} liczników'
                    '${wRes != null ? ', ${wRes.known} znanych słów' : ''}.',
              );
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(msg)));
            }
          } catch (e) {
            setState(() {
              errorMsg = tr3(
                lang,
                'Invalid progress JSON: $e',
                'Некорректный JSON прогресса: $e',
                'Nieprawidłowy JSON postępu: $e',
              );
            });
          }
        }

        Future<void> loadFromPath() async {
          final p = pathCtrl.text.trim();
          if (p.isEmpty) {
            setState(() {
              errorMsg = tr3(
                lang,
                'Enter a backup file path or paste JSON below.',
                'Укажите путь к файлу или вставьте JSON ниже.',
                'Podaj ścieżkę pliku lub wklej JSON poniżej.',
              );
            });
            return;
          }
          try {
            final f = File(p);
            if (!await f.exists()) {
              setState(() {
                errorMsg = tr3(
                  lang,
                  'File not found: $p',
                  'Файл не найден: $p',
                  'Nie znaleziono pliku: $p',
                );
              });
              return;
            }
            final raw = await f.readAsString();
            await applyRawJson(raw);
          } catch (e) {
            setState(() {
              errorMsg = tr3(
                lang,
                'Cannot read file: $e',
                'Не удалось прочитать файл: $e',
                'Nie można odczytać pliku: $e',
              );
            });
          }
        }

        return AlertDialog(
          title: Text(tr3(
            lang,
            'Import Progress',
            'Импорт прогресса',
            'Import postępu',
          )),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (savedFiles.isNotEmpty) ...[
                    Text(
                      tr3(
                        lang,
                        'Detected backup files (tap to select):',
                        'Найденные файлы резервных копий (нажмите):',
                        'Wykryte pliki kopii (dotknij, aby wybrać):',
                      ),
                      style: Theme.of(ctx).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final f in savedFiles)
                          ActionChip(
                            avatar: const Icon(Icons.description_outlined, size: 16),
                            label: Text(
                              f.path.split(Platform.pathSeparator).last,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: () {
                              setState(() {
                                pathCtrl.text = f.path;
                                errorMsg = null;
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (!kIsWeb) ...[
                    Text(
                      tr3(
                        lang,
                        'Backup file path (.json):',
                        'Путь к файлу (.json):',
                        'Ścieżka pliku (.json):',
                      ),
                      style: Theme.of(ctx).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: pathCtrl,
                      decoration: InputDecoration(
                        isDense: true,
                        border: const OutlineInputBorder(),
                        hintText: '/path/to/english_trainer_progress.json',
                        suffixIcon: IconButton(
                          tooltip: tr3(lang, 'Import file', 'Импорт из файла', 'Importuj z pliku'),
                          icon: const Icon(Icons.file_open_outlined),
                          onPressed: loadFromPath,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr3(
                            lang,
                            'Or paste progress JSON:',
                            'Или вставьте JSON прогресса:',
                            'Lub wklej JSON postępu:',
                          ),
                          style: Theme.of(ctx).textTheme.labelLarge,
                        ),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.paste_outlined, size: 16),
                        label: Text(tr3(lang, 'Paste', 'Вставить', 'Wklej')),
                        onPressed: () async {
                          final clip = await Clipboard.getData(Clipboard.kTextPlain);
                          if (clip?.text != null) {
                            setState(() {
                              jsonCtrl.text = clip!.text!;
                              errorMsg = null;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  TextField(
                    controller: jsonCtrl,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                      hintText: '{"app": "english_trainer", "lessons": {...}}',
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr3(
                      lang,
                      'Replace current progress',
                      'Заменить текущий прогресс',
                      'Zastąp bieżący postęp',
                    )),
                    subtitle: Text(tr3(
                      lang,
                      'Off = safely merge with existing progress',
                      'Выкл. = объединить с текущим прогрессом',
                      'Wył. = bezpiecznie połącz z bieżącym postępem',
                    )),
                    value: replaceExisting,
                    onChanged: (v) => setState(() => replaceExisting = v),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      errorMsg!,
                      style: Theme.of(ctx)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: Theme.of(ctx).colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr3(lang, 'Cancel', 'Отмена', 'Anuluj')),
            ),
            FilledButton(
              onPressed: () async {
                final pasted = jsonCtrl.text.trim();
                if (pasted.isNotEmpty) {
                  await applyRawJson(pasted);
                } else {
                  await loadFromPath();
                }
              },
              child: Text(tr3(lang, 'Import', 'Импортировать', 'Importuj')),
            ),
          ],
        );
      },
    ),
  );

  pathCtrl.dispose();
  jsonCtrl.dispose();
}
