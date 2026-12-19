import 'package:ai_assistant/services/wake_word_service.dart';
import 'package:ai_assistant/utils/kws_keywords.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Settings row that edits the on-device wake phrase.
class WakeWordTile extends StatefulWidget {
  const WakeWordTile({super.key, this.onSaved});

  /// Called after the phrase is stored. Return a message to show on failure.
  final Future<String?> Function(String phrase)? onSaved;

  @override
  State<WakeWordTile> createState() => _WakeWordTileState();
}

class _WakeWordTileState extends State<WakeWordTile> {
  String _phrase = '小智';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(WakeWordService.phrasePreferenceKey)?.trim();
    if (!mounted || saved == null || saved.isEmpty) return;
    setState(() => _phrase = saved);
  }

  Future<void> _edit() async {
    final controller = TextEditingController(text: _phrase);
    final next = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('唤醒词'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('请用中文，例如「小智」。这个离线模型不认英文。'),
              const SizedBox(height: 8),
              const Text('说一次唤醒词后可以连续对话。说「结束」或「再见」，或回到时钟，就会退出。'),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                decoration: const InputDecoration(labelText: '唤醒词'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed:
                  () => Navigator.of(context).pop(controller.text.trim()),
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (next == null || next.isEmpty || !mounted) return;

    final tokens = loadKeywordTokens(
      await rootBundle.loadString('assets/kws/tokens.txt'),
    );
    if (encodeWakeKeyword(next, tokens) == null) {
      if (!mounted) return;
      await _showMessage('请用中文唤醒词。这个模型只认拼音，英文不行。');
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(WakeWordService.phrasePreferenceKey, next);
    final error = await widget.onSaved?.call(next);
    if (!mounted) return;
    if (error != null) {
      await _showMessage(error);
      return;
    }
    setState(() => _phrase = next);
  }

  Future<void> _showMessage(String message) {
    return showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('唤醒词'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('知道了'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.mic_none, size: 28),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '唤醒词',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  '当前：$_phrase',
                  style: TextStyle(fontSize: 15, color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
          TextButton(onPressed: _edit, child: const Text('修改')),
        ],
      ),
    );
  }
}
