import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const tutorPreferenceKey = 'tutor_preference';

Future<String> loadTutorPreference() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(tutorPreferenceKey) ?? 'auto';
}

Future<void> saveTutorPreference(String value) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(tutorPreferenceKey, value);
}

enum TutorSource { dify, xiaozhi, local }

class TutorTarget {
  const TutorTarget({required this.source, this.configId, required this.label});

  final TutorSource source;
  final String? configId;
  final String label;
}

/// Prefer a Dify app (it can already be a knowledge workflow), then Xiaozhi,
/// then the on-device document folder.
TutorTarget resolveTutor({
  required String preference,
  required List<String> difyIds,
  required List<String> xiaozhiIds,
  String? savedConfigId,
}) {
  String? pick(List<String> ids) {
    if (savedConfigId != null && ids.contains(savedConfigId)) {
      return savedConfigId;
    }
    if (ids.isEmpty) return null;
    return ids.first;
  }

  TutorTarget? from(String source) {
    switch (source) {
      case 'dify':
        final id = pick(difyIds);
        if (id == null) return null;
        return TutorTarget(source: TutorSource.dify, configId: id, label: 'Dify');
      case 'xiaozhi':
        final id = pick(xiaozhiIds);
        if (id == null) return null;
        return TutorTarget(
          source: TutorSource.xiaozhi,
          configId: id,
          label: '小智',
        );
      case 'local':
        return const TutorTarget(source: TutorSource.local, label: '本机知识库');
      default:
        return null;
    }
  }

  if (preference != 'auto') {
    final chosen = from(preference);
    if (chosen != null) return chosen;
  }
  return from('dify') ??
      from('xiaozhi') ??
      const TutorTarget(source: TutorSource.local, label: '本机知识库');
}

class KnowledgeDoc {
  const KnowledgeDoc({
    required this.id,
    required this.title,
    required this.body,
  });

  final String id;
  final String title;
  final String body;

  Map<String, String> toJson() => {'id': id, 'title': title, 'body': body};

  static KnowledgeDoc? tryParse(Map<String, dynamic> json) {
    final id = json['id'];
    final title = json['title'];
    final body = json['body'];
    if (id is! String || title is! String || body is! String) return null;
    if (title.trim().isEmpty || body.trim().isEmpty) return null;
    return KnowledgeDoc(id: id, title: title.trim(), body: body.trim());
  }
}

class KnowledgeSnippet {
  const KnowledgeSnippet({required this.title, required this.excerpt});

  final String title;
  final String excerpt;
}

/// Quote matching paragraphs from the local docs. This is not a model.
List<KnowledgeSnippet> searchKnowledge(
  String question,
  List<KnowledgeDoc> docs,
) {
  var core =
      question
          .replaceAll(RegExp(r'[。！？!?，,、\s]'), '')
          .replaceAll(RegExp(r'(请问|什么是|是什么|怎么|如何|为什么|吗|呢|啊)'), '');
  if (core.length < 2) {
    core = question.replaceAll(RegExp(r'[。！？!?，,、\s]'), '');
  }
  if (core.length < 2) return const [];

  final hits = <KnowledgeSnippet>[];
  for (final doc in docs) {
    final paragraphs =
        doc.body.split(RegExp(r'\n+')).map((line) => line.trim()).where(
          (line) => line.isNotEmpty,
        );
    for (final paragraph in paragraphs) {
      if (paragraph.contains(core) || doc.title.contains(core)) {
        hits.add(
          KnowledgeSnippet(
            title: doc.title,
            excerpt: paragraph.length > 280
                ? '${paragraph.substring(0, 280)}…'
                : paragraph,
          ),
        );
        if (hits.length >= 3) return hits;
      }
    }
  }
  return hits;
}

class KnowledgeStore {
  static const prefsKey = 'knowledge_docs';

  static Future<Directory> folder() async {
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory('${root.path}/knowledge');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  static Future<List<KnowledgeDoc>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((item) => KnowledgeDoc.tryParse(Map<String, dynamic>.from(item)))
          .whereType<KnowledgeDoc>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _write(List<KnowledgeDoc> docs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      prefsKey,
      jsonEncode(docs.map((doc) => doc.toJson()).toList()),
    );
    final dir = await folder();
    for (final entity in dir.listSync()) {
      if (entity is File && entity.path.endsWith('.md')) {
        entity.deleteSync();
      }
    }
    for (final doc in docs) {
      final file = File('${dir.path}/${doc.id}.md');
      await file.writeAsString('# ${doc.title}\n\n${doc.body}\n');
    }
  }

  static Future<void> add({required String title, required String body}) async {
    final docs = await load();
    final next = [
      ...docs,
      KnowledgeDoc(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        title: title.trim(),
        body: body.trim(),
      ),
    ];
    await _write(next);
  }

  static Future<void> remove(String id) async {
    final docs = await load();
    await _write(docs.where((doc) => doc.id != id).toList());
  }
}
