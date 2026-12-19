import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:ai_assistant/models/conversation.dart';
import 'package:ai_assistant/providers/config_provider.dart';
import 'package:ai_assistant/providers/conversation_provider.dart';
import 'package:ai_assistant/screens/chat_screen.dart';
import 'package:ai_assistant/screens/home_screen.dart';
import 'package:ai_assistant/screens/settings_screen.dart';

/// Full-screen clock for a landscape smart display.
///
/// The websocket, server config, and hold-to-talk logic stay in [ChatScreen].
/// This screen only decides when that conversation is on screen.
class ClockHomeScreen extends StatefulWidget {
  const ClockHomeScreen({super.key});

  @override
  State<ClockHomeScreen> createState() => _ClockHomeScreenState();
}

class _ClockHomeScreenState extends State<ClockHomeScreen>
    with WidgetsBindingObserver {
  static const Color _background = Color(0xFF0E1116);
  static const Duration _idleAfter = Duration(seconds: 60);

  bool _engaged = false;
  bool _resolving = false;
  bool _holdTalking = false;
  Conversation? _conversation;
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _applyClockChrome();
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _applyClockChrome();
    }
  }

  void _applyClockChrome() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarDividerColor: Colors.transparent,
      ),
    );
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _applyLightPageChrome() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
      ),
    );
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _scheduleIdle() {
    _idleTimer?.cancel();
    if (!_engaged) return;
    _idleTimer = Timer(_idleAfter, _tryIdle);
  }

  void _tryIdle() {
    if (!mounted || !_engaged) return;
    if (_holdTalking) {
      _scheduleIdle();
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      _scheduleIdle();
      return;
    }
    _collapse();
  }

  void _collapse() {
    _idleTimer?.cancel();
    setState(() {
      _engaged = false;
      _holdTalking = false;
      _resolving = false;
    });
  }

  Future<void> _engage() async {
    if (_engaged) return;
    setState(() {
      _engaged = true;
      _resolving = _conversation == null;
    });
    _scheduleIdle();
    if (_conversation != null) return;

    final conversation = await _ensureConversation();
    if (!mounted || !_engaged) return;
    setState(() {
      _conversation = conversation;
      _resolving = false;
    });
  }

  Future<Conversation?> _ensureConversation() async {
    final configProvider = Provider.of<ConfigProvider>(context, listen: false);
    final conversationProvider = Provider.of<ConversationProvider>(
      context,
      listen: false,
    );

    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (mounted &&
        (!configProvider.isLoaded || !conversationProvider.isLoaded) &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    if (!mounted) return null;

    final configs = configProvider.xiaozhiConfigs;
    if (configs.isEmpty) return null;

    final configIds = configs.map((config) => config.id).toSet();
    final existing =
        conversationProvider.conversations
            .where(
              (conversation) =>
                  conversation.type == ConversationType.xiaozhi &&
                  configIds.contains(conversation.configId),
            )
            .toList()
          ..sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));
    if (existing.isNotEmpty) return existing.first;

    final config = configs.first;
    return conversationProvider.createConversation(
      title: '与 ${config.name} 的对话',
      type: ConversationType.xiaozhi,
      configId: config.id,
    );
  }

  Future<void> _openSettings() async {
    await _pushPage(const SettingsScreen());
    if (!mounted || !_engaged || _conversation != null) return;
    final conversation = await _ensureConversation();
    if (!mounted || !_engaged) return;
    setState(() {
      _conversation = conversation;
      _resolving = false;
    });
  }

  Future<void> _openConversationList() async {
    await _pushPage(const HomeScreen());
  }

  Future<void> _pushPage(Widget page) async {
    _applyLightPageChrome();
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => page));
    if (mounted) _applyClockChrome();
  }

  Future<void> _showIdleMenu() async {
    final action = await showDialog<_IdleAction>(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: const Color(0xFF1A1E27),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                ListTile(
                  leading: const Icon(Icons.settings, color: Color(0xFFE8EAED)),
                  title: const Text(
                    '服务设置',
                    style: TextStyle(color: Color(0xFFE8EAED), fontSize: 18),
                  ),
                  subtitle: const Text(
                    'WebSocket 地址、设备和令牌',
                    style: TextStyle(color: Color(0xFF9AA0A6)),
                  ),
                  onTap: () => Navigator.of(context).pop(_IdleAction.settings),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.forum_outlined,
                    color: Color(0xFFE8EAED),
                  ),
                  title: const Text(
                    '会话列表',
                    style: TextStyle(color: Color(0xFFE8EAED), fontSize: 18),
                  ),
                  onTap:
                      () =>
                          Navigator.of(context).pop(_IdleAction.conversations),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) return;
    if (action == _IdleAction.settings) {
      await _openSettings();
    } else {
      await _openConversationList();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Material gives the theme font. Without it, MaterialApp's fallback
    // style has no Chinese glyphs and draws a yellow underline.
    final screen = Material(
      color: _background,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF171B24), _background],
          ),
        ),
        child: _engaged ? _buildEngaged() : _buildIdle(),
      ),
    );

    if (!_engaged) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _engage,
        onLongPress: _showIdleMenu,
        child: screen,
      );
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _scheduleIdle(),
      child: screen,
    );
  }

  Widget _buildIdle() {
    return SafeArea(
      child: Stack(
        children: [
          const Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _LiveClock(compact: false),
            ),
          ),
          const Align(
            alignment: Alignment(0, 0.72),
            child: Text(
              '轻触屏幕',
              style: TextStyle(
                color: Color(0xFF8B919A),
                fontSize: 18,
                letterSpacing: 3,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEngaged() {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 8, 8, 0),
            child: Row(
              children: [
                const Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _LiveClock(compact: true),
                  ),
                ),
                IconButton(
                  tooltip: '服务设置',
                  onPressed: _openSettings,
                  icon: const Icon(Icons.settings, color: Color(0xFFC4C7CE)),
                ),
                IconButton(
                  tooltip: '回到时钟',
                  onPressed: _collapse,
                  icon: const Icon(
                    Icons.keyboard_arrow_down,
                    color: Color(0xFFC4C7CE),
                    size: 32,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _buildEngagedBody()),
        ],
      ),
    );
  }

  Widget _buildEngagedBody() {
    if (_resolving) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Color(0xFF9AA0A6),
          ),
        ),
      );
    }

    final conversation = _conversation;
    if (conversation == null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '还没有小智服务',
                style: TextStyle(
                  color: Color(0xFFF4F1EA),
                  fontSize: 28,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '在设置里填写原来的 WebSocket 地址。按住说话仍会连到这个服务。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF9AA0A6),
                  fontSize: 16,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              TextButton(
                onPressed: _openSettings,
                child: const Text(
                  '打开设置',
                  style: TextStyle(color: Color(0xFFE8EAED), fontSize: 18),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ChatScreen(
      key: ValueKey(conversation.id),
      conversation: conversation,
      kioskMode: true,
      onUserActivity: _scheduleIdle,
      onRecordingChanged: (recording) {
        _holdTalking = recording;
        if (recording) _scheduleIdle();
      },
    );
  }
}

enum _IdleAction { settings, conversations }

class _LiveClock extends StatefulWidget {
  const _LiveClock({required this.compact});

  final bool compact;

  @override
  State<_LiveClock> createState() => _LiveClockState();
}

class _LiveClockState extends State<_LiveClock> {
  static const _weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];

  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final shortest = MediaQuery.sizeOf(context).shortestSide;
    final timeSize = widget.compact ? 48.0 : shortest * 0.30;
    final secondSize = widget.compact ? 18.0 : shortest * 0.08;
    final dateSize = widget.compact ? 16.0 : shortest * 0.045;
    final date = '${_now.month}月${_now.day}日  ${_weekdays[_now.weekday - 1]}';
    final spoken = '${_now.hour}点${_now.minute}分，$date';

    final timeStyle = TextStyle(
      fontFamily: 'NotoSansSC',
      color: const Color(0xFFF4F1EA),
      fontSize: timeSize,
      fontWeight: FontWeight.w400,
      height: 1,
      letterSpacing: widget.compact ? -0.5 : -2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final secondStyle = TextStyle(
      fontFamily: 'NotoSansSC',
      color: const Color(0xFF8B919A),
      fontSize: secondSize,
      fontWeight: FontWeight.w400,
      height: 1,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final dateStyle = TextStyle(
      fontFamily: 'NotoSansSC',
      color: const Color(0xFFB7BCC4),
      fontSize: dateSize,
      fontWeight: FontWeight.w400,
      letterSpacing: widget.compact ? 0.4 : 1.6,
      height: 1.1,
    );

    return Semantics(
      label: spoken,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              widget.compact
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  style: timeStyle,
                  child: Text('${_two(_now.hour)}:${_two(_now.minute)}'),
                ),
                SizedBox(width: widget.compact ? 8 : 14),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  style: secondStyle,
                  child: Text(_two(_now.second)),
                ),
              ],
            ),
            SizedBox(height: widget.compact ? 2 : 14),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              style: dateStyle,
              child: Text(date),
            ),
          ],
        ),
      ),
    );
  }
}
