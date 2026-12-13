import 'dart:typed_data';
import 'package:flutter/foundation.dart';

import 'app_config.dart';
import 'asset_json.dart';
import 'json_index.dart';
import 'models.dart';

class ContentRepository extends ChangeNotifier {
  final List<Lesson> _baseLessons;
  final List<Lesson> _baseDocs;
  final List<BookInfo> initialCustomBooks;
  final List<Lesson> initialExtraDocs;
  final List<LessonGroup> initialCustomLessonGroups;
  final AppConfig config;
  final Map<String, String> partsRu;
  final Map<String, String> partsPl;

  List<Lesson> lessons;
  List<Lesson> docs;
  List<BookInfo> customBooks;
  List<Lesson> extraDocs;
  List<LessonGroup> customLessonGroups;
  Set<int> disabledLessonIds = const {};
  Map<String, Map<String, String>> _builtInMeta = const {};
  List<String> _bookOrderIds = const [];
  List<String> _lessonGroupOrderIds = const [];

  ContentRepository(
    this._baseLessons,
    this.config,
    this.partsRu, [
    this._baseDocs = const [],
    this.initialCustomBooks = const [],
    this.initialExtraDocs = const [],
    this.initialCustomLessonGroups = const [],
    this.partsPl = const {},
  ])  : lessons = List<Lesson>.from(_baseLessons),
        docs = [..._baseDocs, ...initialExtraDocs],
        customBooks = List<BookInfo>.from(initialCustomBooks),
        extraDocs = List<Lesson>.from(initialExtraDocs),
        customLessonGroups = List<LessonGroup>.from(initialCustomLessonGroups);

  String builtInMetaField(String key, String field, String fallback) {
    final v = _builtInMeta[key]?[field];
    return (v != null && v.trim().isNotEmpty) ? v.trim() : fallback;
  }

  void applyRuntimeCustomContent({
    required List<BookInfo> books,
    required List<Lesson> extraDocsList,
    required List<LessonGroup> groups,
    Map<int, Lesson> builtInOverrides = const {},
    Set<int> deletedBuiltInIds = const {},
    Set<int> disabledLessons = const {},
    List<Lesson> extraMainChapters = const [],
    List<Lesson> extraMainLessons = const [],
    Map<String, Map<String, String>> builtInMeta = const {},
    bool notify = true,
  }) {
    _builtInMeta = {
      for (final e in builtInMeta.entries) e.key: Map<String, String>.from(e.value),
    };
    disabledLessonIds = Set<int>.from(disabledLessons);

    final nextLessons = <Lesson>[];
    for (final l in _baseLessons) {
      if (deletedBuiltInIds.contains(l.id)) continue;
      nextLessons.add(builtInOverrides[l.id] ?? l);
    }
    for (final ch in extraMainChapters) {
      if (!deletedBuiltInIds.contains(ch.id)) {
        nextLessons.add(builtInOverrides[ch.id] ?? ch);
      }
    }
    for (final ml in extraMainLessons) {
      if (!deletedBuiltInIds.contains(ml.id)) {
        nextLessons.add(builtInOverrides[ml.id] ?? ml);
      }
    }
    lessons = nextLessons;

    final nextDocs = <Lesson>[];
    for (final d in _baseDocs) {
      if (deletedBuiltInIds.contains(d.id)) continue;
      nextDocs.add(builtInOverrides[d.id] ?? d);
    }
    nextDocs.addAll(extraDocsList);
    docs = nextDocs;

    customBooks = List<BookInfo>.from(books);
    extraDocs = List<Lesson>.from(extraDocsList);
    customLessonGroups = List<LessonGroup>.from(groups);
    if (notify) notifyListeners();
  }

  static Future<ContentRepository> load() => AssetJson.run(const [
        'assets/content.json',
        'assets/parts_ru.json',
        'assets/docs.json',
        'assets/custom_books.json',
        'assets/custom_lessons.json',
        'assets/studio_prefs.json',
        'assets/pl/parts_pl.json',
      ], _build);

  static ContentRepository _build(List<Uint8List?> files) {
    final raw = files[0], partsRaw = files[1], docsRaw = files[2];
    final customBooksRaw = files[3], customLessonsRaw = files[4], prefsRaw = files[5];
    final partsPlRaw = files[6];
    if (raw == null) throw StateError('assets/content.json is not bundled');
    final data = jsonFromBytes.convert(raw) as Map<String, dynamic>;
    final lessons = (data['lessons'] as List)
        .map((e) => Lesson.fromJson(e as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => a.ord.compareTo(b.ord));
    final config = AppConfig.fromJson(data['config'] as Map<String, dynamic>?);
    var partsRu = <String, String>{};
    try {
      if (partsRaw != null) {
        partsRu = (jsonFromBytes.convert(partsRaw) as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString()));
      }
    } catch (_) {}
    var partsPl = <String, String>{};
    try {
      if (partsPlRaw != null) {
        partsPl = (jsonFromBytes.convert(partsPlRaw) as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString()));
      }
    } catch (_) {}
    var docs = <Lesson>[];
    try {
      if (docsRaw != null) {
        final d = jsonFromBytes.convert(docsRaw) as Map<String, dynamic>;
        docs = (d['lessons'] as List)
            .map((e) => Lesson.fromJson(e as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => a.ord.compareTo(b.ord));
        final pru = d['partsRu'];
        if (pru is Map) {
          pru.forEach((en, ru) => partsRu[en.toString()] = ru.toString());
        }
        final ppl = d['partsPl'];
        if (ppl is Map) {
          ppl.forEach((en, pl) => partsPl[en.toString()] = pl.toString());
        }
      }
    } catch (_) {}

    var cBooks = <BookInfo>[];
    var extraDocs = <Lesson>[];
    try {
      if (customBooksRaw != null) {
        final cb = jsonFromBytes.convert(customBooksRaw) as Map<String, dynamic>;
        cBooks = ((cb['books'] as List?) ?? const [])
            .map((e) => BookInfo.fromJson(e as Map<String, dynamic>))
            .toList();
        extraDocs = ((cb['extraDocs'] as List?) ?? const [])
            .map((e) => Lesson.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}

    var cGroups = <LessonGroup>[];
    try {
      if (customLessonsRaw != null) {
        final cl = jsonFromBytes.convert(customLessonsRaw) as Map<String, dynamic>;
        cGroups = ((cl['groups'] as List?) ?? const [])
            .map((e) => LessonGroup.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}

    final repo = ContentRepository(
        lessons, config, partsRu, docs, cBooks, extraDocs, cGroups, partsPl);

    // Load preferences written by the separate Python UI app (studio_ui.py)
    try {
      if (prefsRaw != null) {
        final prefs = jsonFromBytes.convert(prefsRaw) as Map<String, dynamic>;
        final dis = ((prefs['disabledLessonIds'] as List?) ?? const [])
            .map((e) => int.tryParse(e.toString()))
            .whereType<int>()
            .toSet();
        repo.disabledLessonIds = dis;
        final meta = prefs['builtInMeta'];
        if (meta is Map) {
          final parsedMeta = <String, Map<String, String>>{};
          for (final entry in meta.entries) {
            if (entry.value is Map) {
              parsedMeta[entry.key.toString()] = {
                for (final kv in (entry.value as Map).entries)
                  kv.key.toString(): kv.value?.toString() ?? '',
              };
            }
          }
          repo._builtInMeta = parsedMeta;
        }
        final bOrd = prefs['bookOrder'];
        if (bOrd is List) {
          repo._bookOrderIds = bOrd.map((e) => e.toString()).toList();
        }
        final gOrd = prefs['lessonGroupOrder'];
        if (gOrd is List) {
          repo._lessonGroupOrderIds = gOrd.map((e) => e.toString()).toList();
        }
      }
    } catch (_) {}

    return repo;
  }

  String partName(String part, String lang) {
    if (lang == 'ru') return partsRu[part] ?? part;
    if (lang == 'pl') return partsPl[part] ?? part;
    return part;
  }

  String partNameFor(Lesson ch, String lang) {
    if (lang == 'pl' && ch.partPl.trim().isNotEmpty) return ch.partPl.trim();
    if (lang == 'ru' && ch.partRu.trim().isNotEmpty) return ch.partRu.trim();
    return partName(ch.part, lang);
  }

  Lesson byId(int id) {
    for (final l in lessons) {
      if (l.id == id) return l;
    }
    for (final d in docs) {
      if (d.id == id) return d;
    }
    for (final b in customBooks) {
      for (final c in b.chapters) {
        if (c.id == id) return c;
      }
    }
    for (final g in customLessonGroups) {
      for (final l in g.lessons) {
        if (l.id == id) return l;
      }
    }
    return lessons.first;
  }

  List<Lesson> get grammarLessons =>
      lessons.where((l) => l.section == 'grammar').toList()
        ..sort((a, b) => a.ord.compareTo(b.ord));

  List<Lesson> get allMainLessons =>
      lessons.where((l) => l.section == 'course').toList()
        ..sort((a, b) => a.displayNo.compareTo(b.displayNo));

  List<Lesson> get courseLessons => allMainLessons
      .where((l) => !disabledLessonIds.contains(l.id))
      .toList();

  List<Lesson> get guideLessons =>
      lessons.where((l) => l.section == 'other').toList()
        ..sort((a, b) => a.id.compareTo(b.id));

  List<Lesson> get bookOrder =>
      lessons.where((l) => l.section != 'course').toList()
        ..sort((a, b) {
          final c = a.bookOrd.compareTo(b.bookOrd);
          return c != 0 ? c : a.id.compareTo(b.id);
        });

  List<Lesson> get docsOrder => docs;

  List<BookInfo> get books {
    final all = <BookInfo>[
      BookInfo(
        id: 'main_book',
        title: builtInMetaField('main_book', 'title', 'Main Book'),
        titleRu: builtInMetaField('main_book', 'titleRu', 'Основная книга'),
        titlePl: builtInMetaField('main_book', 'titlePl', 'Główna książka'),
        subtitle: builtInMetaField('main_book', 'subtitle',
            'Complete English Grammar & Sentence Structure'),
        subtitleRu: builtInMetaField('main_book', 'subtitleRu',
            'Полная грамматика английского языка и структура предложений'),
        subtitlePl: builtInMetaField('main_book', 'subtitlePl',
            'Pełna gramatyka języka angielskiego i budowa zdań'),
        isDocs: false,
        isCustom: false,
        chapters: bookOrder,
      ),
      BookInfo(
        id: 'docs_book',
        title: builtInMetaField('docs_book', 'title', 'Docs & Guides'),
        titleRu: builtInMetaField('docs_book', 'titleRu', 'Справочники и гайды'),
        titlePl: builtInMetaField('docs_book', 'titlePl', 'Poradniki i dokumentacja'),
        subtitle: builtInMetaField(
            'docs_book', 'subtitle', 'Visual Grammar Guides + Custom Docs'),
        subtitleRu: builtInMetaField('docs_book', 'subtitleRu',
            'Иллюстрированные справочники и гайды'),
        subtitlePl: builtInMetaField('docs_book', 'subtitlePl',
            'Ilustrowane poradniki gramatyczne i dokumentacja'),
        isDocs: true,
        isCustom: false,
        chapters: docsOrder,
      ),
      ...customBooks,
    ];
    if (_bookOrderIds.isEmpty) return all;
    final rank = <String, int>{
      for (var i = 0; i < _bookOrderIds.length; i++) _bookOrderIds[i]: i,
    };
    final indexed = all.asMap().entries.toList()
      ..sort((a, b) {
        final ra = rank[a.value.id] ?? (100000 + a.key);
        final rb = rank[b.value.id] ?? (100000 + b.key);
        return ra != rb ? ra.compareTo(rb) : a.key.compareTo(b.key);
      });
    return [for (final e in indexed) e.value];
  }

  List<LessonGroup> get lessonGroups {
    final all = <LessonGroup>[
      LessonGroup(
        id: 'main_lessons',
        title: builtInMetaField('main_lessons', 'title', 'Main Lessons'),
        titleRu: builtInMetaField('main_lessons', 'titleRu', 'Основные уроки'),
        titlePl: builtInMetaField('main_lessons', 'titlePl', 'Główne lekcje'),
        description: builtInMetaField('main_lessons', 'subtitle',
            'Core English grammar & practice course'),
        descriptionRu: builtInMetaField('main_lessons', 'subtitleRu',
            'Основной курс грамматики и практики'),
        descriptionPl: builtInMetaField('main_lessons', 'subtitlePl',
            'Podstawowy kurs gramatyki i ćwiczeń'),
        isMain: true,
        lessons: courseLessons,
      ),
      for (final g in customLessonGroups)
        LessonGroup(
          id: g.id,
          title: g.title,
          titleRu: g.titleRu,
          titlePl: g.titlePl,
          description: g.description,
          descriptionRu: g.descriptionRu,
          descriptionPl: g.descriptionPl,
          isMain: false,
          lessons: g.lessons
              .where((l) => !disabledLessonIds.contains(l.id))
              .toList(),
        ),
    ];
    if (_lessonGroupOrderIds.isEmpty) return all;
    final rank = <String, int>{
      for (var i = 0; i < _lessonGroupOrderIds.length; i++)
        _lessonGroupOrderIds[i]: i,
    };
    final indexed = all.asMap().entries.toList()
      ..sort((a, b) {
        final ra = rank[a.value.id] ?? (100000 + a.key);
        final rb = rank[b.value.id] ?? (100000 + b.key);
        return ra != rb ? ra.compareTo(rb) : a.key.compareTo(b.key);
      });
    return [for (final e in indexed) e.value];
  }

  Map<String, List<Lesson>> get bookByPart {
    final m = <String, List<Lesson>>{};
    for (final l in bookOrder) {
      m.putIfAbsent(l.part.isEmpty ? 'Reference' : l.part, () => []).add(l);
    }
    return m;
  }
}
