import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ai_assistant/providers/config_provider.dart';
import 'package:ai_assistant/services/tutor.dart';

class TutorSettingsTile extends StatefulWidget {
  const TutorSettingsTile({super.key});

  @override
  State<TutorSettingsTile> createState() => _TutorSettingsTileState();
}

class _TutorSettingsTileState extends State<TutorSettingsTile> {
  String _preference = 'auto';
  List<KnowledgeDoc> _docs = const [];
  String _folder = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final preference = await loadTutorPreference();
    final docs = await KnowledgeStore.load();
    final folder = await KnowledgeStore.folder();
    if (!mounted) return;
    setState(() {
      _preference = preference;
      _docs = docs;
      _folder = folder.path;
      _loading = false;
    });
  }

  Future<void> _addDoc() async {
    final title = TextEditingController();
    final body = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('添加知识文档'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: '标题'),
                ),
                TextField(
                  controller: body,
                  minLines: 3,
                  maxLines: 8,
                  decoration: const InputDecoration(labelText: '正文'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                if (title.text.trim().isEmpty || body.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
    if (saved == true) {
      await KnowledgeStore.add(title: title.text, body: body.text);
      await _load();
    }
    title.dispose();
    body.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final configs = Provider.of<ConfigProvider>(context);
    final target = resolveTutor(
      preference: _preference,
      difyIds: configs.difyConfigs.map((config) => config.id).toList(),
      xiaozhiIds: configs.xiaozhiConfigs.map((config) => config.id).toList(),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('时钟上的「家教」现在会打开：${target.label}'),
          const SizedBox(height: 8),
          DropdownButton<String>(
            value: _preference,
            items: const [
              DropdownMenuItem(
                value: 'auto',
                child: Text('自动：Dify，否则小智，否则本机'),
              ),
              DropdownMenuItem(value: 'dify', child: Text('Dify')),
              DropdownMenuItem(value: 'xiaozhi', child: Text('小智')),
              DropdownMenuItem(value: 'local', child: Text('本机知识库')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              await saveTutorPreference(value);
              if (!mounted) return;
              setState(() => _preference = value);
            },
          ),
          const SizedBox(height: 8),
          Text(
            '本机文档目录：$_folder',
            style: const TextStyle(fontSize: 12, color: Color(0xFF666666)),
          ),
          const SizedBox(height: 8),
          if (_docs.isEmpty)
            const Text('还没有知识文档')
          else
            for (final doc in _docs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(doc.title),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await KnowledgeStore.remove(doc.id);
                    await _load();
                  },
                ),
              ),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _addDoc,
              icon: const Icon(Icons.add, size: 18, color: Colors.white),
              label: const Text('添加文档'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF222222),
                foregroundColor: Colors.white,
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
