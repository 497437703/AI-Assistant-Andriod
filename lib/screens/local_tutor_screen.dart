import 'package:flutter/material.dart';
import 'package:ai_assistant/services/tutor.dart';

/// Local tutor. It only quotes the knowledge documents saved on this tablet.
class LocalTutorScreen extends StatefulWidget {
  const LocalTutorScreen({super.key});

  @override
  State<LocalTutorScreen> createState() => _LocalTutorScreenState();
}

class _LocalTutorScreenState extends State<LocalTutorScreen> {
  final _question = TextEditingController();
  List<KnowledgeDoc> _docs = const [];
  List<KnowledgeSnippet> _hits = const [];
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final docs = await KnowledgeStore.load();
    if (!mounted) return;
    setState(() => _docs = docs);
  }

  void _ask() {
    setState(() {
      _asked = true;
      _hits = searchKnowledge(_question.text, _docs);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1116),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E1116),
        foregroundColor: const Color(0xFFF4F1EA),
        title: const Text('家教'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
        children: [
          const Text(
            '没有可用的 Dify 或小智配置，所以这一页只从本机知识文档里摘句子，不另外请求模型。',
            style: TextStyle(color: Color(0xFFB7BCC4), fontSize: 16),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _question,
            style: const TextStyle(color: Color(0xFFF4F1EA)),
            decoration: const InputDecoration(
              hintText: '想问的内容',
              hintStyle: TextStyle(color: Color(0xFF8B919A)),
            ),
            onSubmitted: (_) => _ask(),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: ElevatedButton(
              onPressed: _ask,
              child: const Text('查知识库'),
            ),
          ),
          const SizedBox(height: 16),
          if (_asked && _hits.isEmpty)
            const Text(
              '知识库里没有这段。可以在设置 → 通用 → 家教里加一篇文档。',
              style: TextStyle(color: Color(0xFFF4F1EA), fontSize: 18),
            ),
          for (final hit in _hits)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '${hit.title}\n${hit.excerpt}',
                style: const TextStyle(color: Color(0xFFF4F1EA), fontSize: 18),
              ),
            ),
          if (_docs.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '已有 ${_docs.length} 篇：${_docs.map((doc) => doc.title).join('、')}',
              style: const TextStyle(color: Color(0xFF8B919A), fontSize: 14),
            ),
          ],
        ],
      ),
    );
  }
}
