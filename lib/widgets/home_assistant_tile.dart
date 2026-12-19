import 'package:flutter/material.dart';
import 'package:ai_assistant/services/home_assistant.dart';

/// Home Assistant address and long-lived token. The clock uses these for
/// lights and curtains through the official REST API.
class HomeAssistantTile extends StatefulWidget {
  const HomeAssistantTile({super.key});

  @override
  State<HomeAssistantTile> createState() => _HomeAssistantTileState();
}

class _HomeAssistantTileState extends State<HomeAssistantTile> {
  final _urlController = TextEditingController();
  final _tokenController = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = await HomeAssistantSettings.load();
    if (!mounted) return;
    _urlController.text = settings.baseUrl;
    _tokenController.text = settings.token;
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    final url = _urlController.text.trim();
    final token = _tokenController.text.trim();
    if (url.isNotEmpty &&
        !url.startsWith('http://') &&
        !url.startsWith('https://')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('地址要以 http:// 或 https:// 开头')),
      );
      return;
    }
    setState(() => _saving = true);
    await HomeAssistantSettings.save(baseUrl: url, token: token);
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已保存 Home Assistant')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        children: [
          TextField(
            controller: _urlController,
            decoration: const InputDecoration(
              labelText: '地址',
              hintText: 'http://192.168.1.10:8123',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _tokenController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: '长期访问令牌',
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF222222),
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              child: Text(_saving ? '保存中' : '保存'),
            ),
          ),
        ],
      ),
    );
  }
}
