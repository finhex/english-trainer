import 'dart:typed_data';
import 'app_config.dart';
import 'asset_json.dart';
import 'json_index.dart';
import 'models.dart';

/// Loads the bundled, pre-built content once at startup. Identical on
/// Android / Windows / Linux — plain JSON asset, no native dependencies.
class ContentRepository {
  final List<Lesson> lessons;
  final AppConfig config;
  final Map<String, String> partsRu; // english Part name -> russian

  /// The illustrated guides of the Docs tab, each Part a chapter
  /// (assets/docs.json, made by content_pipeline/build_docs.py).
  final List<Lesson> docs;
  ContentRepository(this.lessons, this.config, this.partsRu,
      [this.docs = const []]);

  /// The lessons, the book and the guides, made on a thread of their own
  /// (AssetJson): at the start of the app the screen keeps moving and taking
  /// taps while their 20 MB are read.
  static Future<ContentRepository> load() => AssetJson.run(const [
        'assets/content.json',
        'assets/parts_ru.json',
        'assets/docs.json',
      ], _build);

  static ContentRepository _build(List<Uint8List?> files) {
    final raw = files[0], partsRaw = files[1], docsRaw = files[2];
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
            .map((k, v) => MapEntry(k, v as String));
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
        // a guide's name in Russian, as a Part's is
        (d['partsRu'] as Map<String, dynamic>)
            .forEach((en, ru) => partsRu[en] = ru as String);
      }
    } catch (_) {}
    return ContentRepository(lessons, config, partsRu, docs);
  }

  /// Part name in the given UI language (Russian when available).
  String partName(String part, String lang) =>
      lang == 'ru' ? (partsRu[part] ?? part) : part;

  Lesson byId(int id) => lessons.firstWhere((l) => l.id == id);

  /// Practice grammar lessons, ordered beginner → advanced.
  List<Lesson> get grammarLessons =>
      lessons.where((l) => l.section == 'grammar').toList()
        ..sort((a, b) => a.ord.compareTo(b.ord));

  /// The imported sentence course (Russian-taught lessons whose practice is
  /// building the English sentence from tiles), in course order.
  List<Lesson> get courseLessons =>
      lessons.where((l) => l.section == 'course').toList()
        ..sort((a, b) => a.ord.compareTo(b.ord));

  /// Read-only reference chapters (phonetics, morphology, skills, …) in book order.
  List<Lesson> get guideLessons =>
      lessons.where((l) => l.section == 'other').toList()
        ..sort((a, b) => a.id.compareTo(b.id));

  /// EVERY book chapter in original book order (chapter id; appendices last).
  /// The imported course is a separate track, so it stays out of the book.
  List<Lesson> get bookOrder =>
      lessons.where((l) => l.section != 'course').toList()
        ..sort((a, b) => a.id.compareTo(b.id));

  /// The guides' Parts in reading order: guide by guide, Part by Part.
  List<Lesson> get docsOrder => docs;

  /// The whole book grouped by Part, Parts and chapters in book order.
  Map<String, List<Lesson>> get bookByPart {
    final m = <String, List<Lesson>>{};
    for (final l in bookOrder) {
      m.putIfAbsent(l.part.isEmpty ? 'Reference' : l.part, () => []).add(l);
    }
    return m;
  }
}
