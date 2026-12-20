import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_assistant/models/conversation.dart';
import 'package:ai_assistant/providers/config_provider.dart';
import 'package:ai_assistant/providers/conversation_provider.dart';
import 'package:ai_assistant/screens/chat_screen.dart';
import 'package:ai_assistant/screens/home_screen.dart';
import 'package:ai_assistant/screens/settings_screen.dart';
import 'package:ai_assistant/services/agenda_store.dart';
import 'package:ai_assistant/services/alarm_store.dart';
import 'package:ai_assistant/services/wake_bus.dart';
import 'package:ai_assistant/services/wake_word_service.dart';
import 'package:ai_assistant/services/weather_client.dart';
import 'package:ai_assistant/services/home_assistant.dart';
import 'package:ai_assistant/services/tutor.dart';
import 'package:ai_assistant/screens/local_tutor_screen.dart';
import 'package:ai_assistant/utils/audio_util.dart';
import 'package:ai_assistant/utils/home_command.dart';

/// Full-screen clock for a landscape smart display.
///
/// The websocket, server config, and hold-to-talk logic stay in [ChatScreen].
/// This screen only decides when that conversation is on screen.
class ClockHomeScreen extends StatefulWidget {
  const ClockHomeScreen({super.key});

  /// Widget tests turn this off so the clock does not open the network,
  /// microphone, or native wake library.
  @visibleForTesting
  static bool startBackgroundServices = true;

  @override
  State<ClockHomeScreen> createState() => _ClockHomeScreenState();
}

class _ClockHomeScreenState extends State<ClockHomeScreen>
    with WidgetsBindingObserver {
  static const Color _background = Color(0xFF0E1116);
  static const Duration _idleAfter = Duration(seconds: 60);

  static const _cityKey = 'clock_weather_city';
  static const _weatherKey = 'clock_weather_cache';

  bool _engaged = false;
  bool _resolving = false;
  bool _holdTalking = false;
  bool _voiceSession = false;
  Conversation? _conversation;
  Timer? _idleTimer;
  Timer? _weatherTimer;
  Timer? _alarmTimer;

  final WakeBus _wakeBus = WakeBus();
  final WeatherClient _weatherClient = WeatherClient();
  final AgendaStore _agenda = AgendaStore();
  final AlarmStore _alarmsStore = AlarmStore();
  late final WakeWordService _wake;

  /// Weather city only. Empty until the user picks one; not a timezone label.
  String _city = '';
  WeatherNow? _weather;
  bool _weatherFailed = false;
  List<AgendaEvent> _events = const <AgendaEvent>[];
  List<ClockAlarm> _alarms = const <ClockAlarm>[];
  List<HaDevice> _homeDevices = const <HaDevice>[];
  final HomeAssistantClient _homeClient = HomeAssistantClient();
  bool _ringing = false;
  String? _firedStamp;

  @override
  void initState() {
    super.initState();
    _wake = WakeWordService(onDetected: _onWakeDetected);
    _wake.addListener(_onWakeChanged);
    AudioUtil.onPlaybackStarted = () {
      _wake.pauseMic();
    };
    AudioUtil.onPlaybackIdle = () {
      if (_voiceSession || _holdTalking) return;
      _wake.scheduleResume(isPlaying: () => AudioUtil.isPlaying);
    };
    WidgetsBinding.instance.addObserver(this);
    _applyClockChrome();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_prepareClock());
    });
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _weatherTimer?.cancel();
    _alarmTimer?.cancel();
    _wake.removeListener(_onWakeChanged);
    _wake.dispose();
    _wakeBus.dispose();
    _weatherClient.close();
    _homeClient.close();
    if (AudioUtil.onPlaybackStarted != null) {
      AudioUtil.onPlaybackStarted = null;
    }
    if (AudioUtil.onPlaybackIdle != null) {
      AudioUtil.onPlaybackIdle = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onWakeChanged() {
    _wakeBus.update(engineReady: _wake.ready, phrase: _wake.phrase);
    if (mounted) setState(() {});
  }

  void _onWakeDetected() {
    unawaited(() async {
      await _wake.pauseMic();
      _wakeBus.requestListen();
      if (!mounted || _engaged) return;
      await _engage();
    }());
  }

  Future<void> _prepareClock() async {
    await _loadAlarms();
    if (mounted) setState(() {});
    if (!ClockHomeScreen.startBackgroundServices) return;
    await _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _loadCity();
    await _loadWeatherCache();
    if (mounted) setState(() {});
    await _refreshWeather();
    await _refreshAgenda(requestPermission: false);
    await _refreshHomeDevices();
    _weatherTimer?.cancel();
    _weatherTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      _refreshWeather();
      _refreshAgenda(requestPermission: false);
    });
    _startAlarmWatch();
    await _wake.start();
  }

  Future<void> _loadAlarms() async {
    final alarms = await _alarmsStore.load();
    if (!mounted) return;
    _alarms = alarms;
  }

  void _startAlarmWatch() {
    _alarmTimer?.cancel();
    _alarmTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(_tickAlarms());
    });
    unawaited(_tickAlarms());
  }

  String _alarmStamp(ClockAlarm alarm, DateTime now) =>
      '${alarm.id}-${now.year}-${now.month}-${now.day}-${alarm.hour}-${alarm.minute}';

  Future<void> _tickAlarms() async {
    if (!mounted || _ringing) return;
    final now = DateTime.now();
    for (final alarm in dueAlarms(_alarms, now)) {
      final stamp = _alarmStamp(alarm, now);
      if (stamp == _firedStamp) continue;
      _firedStamp = stamp;
      await _ring(alarm);
      return;
    }
  }

  Future<void> _ring(ClockAlarm alarm) async {
    if (!mounted) return;
    _ringing = true;
    await _wake.pauseMic();
    SystemSound.play(SystemSoundType.alert);
    final sound = Timer.periodic(const Duration(seconds: 2), (_) {
      SystemSound.play(SystemSoundType.alert);
    });
    try {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return Dialog(
            backgroundColor: const Color(0xFF1A1E27),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 28, 28, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      alarm.timeLabel,
                      style: const TextStyle(
                        fontFamily: 'NotoSansSC',
                        color: Color(0xFFF4F1EA),
                        fontSize: 64,
                        height: 1,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      alarm.label.trim().isEmpty ? '闹钟' : alarm.label.trim(),
                      style: const TextStyle(
                        fontFamily: 'NotoSansSC',
                        color: Color(0xFFB7BCC4),
                        fontSize: 22,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text(
                        '关闭',
                        style: TextStyle(
                          color: Color(0xFFE8EAED),
                          fontSize: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } finally {
      sound.cancel();
      _ringing = false;
      if (mounted) {
        _wake.scheduleResume(isPlaying: () => AudioUtil.isPlaying);
      }
    }
  }

  Future<void> _loadCity() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_cityKey)?.trim();
    if (saved != null && saved.isNotEmpty) {
      _city = saved;
    }
  }

  Future<void> _loadWeatherCache() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = WeatherNow.tryParse(prefs.getString(_weatherKey) ?? '');
    if (cached != null && cached.query == _city) {
      _weather = cached;
    }
  }

  Future<void> _refreshWeather() async {
    if (_city.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _weather = null;
          _weatherFailed = false;
        });
      }
      return;
    }
    try {
      final now = await _weatherClient.fetch(_city);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_weatherKey, jsonEncode(now.toJson()));
      if (!mounted) return;
      setState(() {
        _weather = now;
        _weatherFailed = false;
      });
    } catch (error) {
      debugPrint('天气获取失败: $error');
      if (!mounted) return;
      setState(() => _weatherFailed = _weather == null);
    }
  }

  Future<void> _refreshAgenda({required bool requestPermission}) async {
    if (requestPermission) {
      try {
        final status = await Permission.calendarFullAccess.status;
        if (!status.isGranted) {
          await Permission.calendarFullAccess.request();
        }
      } catch (_) {}
    }
    final local = await _agenda.loadLocal();
    final device = await _agenda.loadDevice();
    final today = DateTime.now();
    bool sameDay(DateTime time) =>
        time.year == today.year &&
        time.month == today.month &&
        time.day == today.day;
    final merged = <AgendaEvent>[
      ...local.where((event) => sameDay(event.start)),
      ...device,
    ]..sort((a, b) => a.start.compareTo(b.start));
    if (!mounted) return;
    setState(() => _events = merged);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _applyClockChrome();
      if (ClockHomeScreen.startBackgroundServices) {
        _refreshAgenda(requestPermission: false);
        unawaited(_tickAlarms());
      }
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
    if (_holdTalking || (_voiceSession && AudioUtil.isPlaying)) {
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
    _wake.scheduleResume(isPlaying: () => AudioUtil.isPlaying);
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
    await _pushPage(
      SettingsScreen(
        initialTab: 0,
        onWakePhraseSaved:
            (phrase) =>
                _wake.updatePhrase(phrase, resumeListening: !_voiceSession),
      ),
    );
    await _refreshHomeDevices();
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
                ListTile(
                  leading: const Icon(
                    Icons.cloud_outlined,
                    color: Color(0xFFE8EAED),
                  ),
                  title: const Text(
                    '天气城市',
                    style: TextStyle(color: Color(0xFFE8EAED), fontSize: 18),
                  ),
                  onTap: () => Navigator.of(context).pop(_IdleAction.city),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.event_note_outlined,
                    color: Color(0xFFE8EAED),
                  ),
                  title: const Text(
                    '今天的安排',
                    style: TextStyle(color: Color(0xFFE8EAED), fontSize: 18),
                  ),
                  onTap: () => Navigator.of(context).pop(_IdleAction.agenda),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.alarm,
                    color: Color(0xFFE8EAED),
                  ),
                  title: const Text(
                    '闹钟',
                    style: TextStyle(color: Color(0xFFE8EAED), fontSize: 18),
                  ),
                  subtitle: const Text(
                    '到点提醒，按平板本地时间',
                    style: TextStyle(color: Color(0xFF9AA0A6)),
                  ),
                  onTap: () => Navigator.of(context).pop(_IdleAction.alarm),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.menu_book_outlined,
                    color: Color(0xFFE8EAED),
                  ),
                  title: const Text(
                    '家教',
                    style: TextStyle(color: Color(0xFFE8EAED), fontSize: 18),
                  ),
                  subtitle: const Text(
                    'Dify 或小智，否则查本机文档',
                    style: TextStyle(color: Color(0xFF9AA0A6)),
                  ),
                  onTap: () => Navigator.of(context).pop(_IdleAction.tutor),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) return;
    switch (action) {
      case _IdleAction.settings:
        await _openSettings();
      case _IdleAction.conversations:
        await _openConversationList();
      case _IdleAction.city:
        await _editCity();
      case _IdleAction.agenda:
        await _showAgenda();
      case _IdleAction.alarm:
        await _showAlarms();
      case _IdleAction.tutor:
        await _openTutor();
    }
  }

  Future<void> _refreshHomeDevices() async {
    if (!ClockHomeScreen.startBackgroundServices) return;
    final settings = await HomeAssistantSettings.load();
    if (!settings.isReady) {
      if (mounted) setState(() => _homeDevices = const []);
      return;
    }
    try {
      final devices = await _homeClient.listDevices(settings);
      if (!mounted) return;
      setState(() => _homeDevices = devices);
    } catch (_) {
      if (!mounted) return;
      setState(() => _homeDevices = const []);
    }
  }

  Future<void> _toggleHomeDevice(HaDevice device) async {
    final settings = await HomeAssistantSettings.load();
    if (!settings.isReady) return;
    final action =
        device.isOn ? HomeDeviceAction.turnOff : HomeDeviceAction.turnOn;
    await _homeClient.apply(settings, device, action);
    await _refreshHomeDevices();
  }

  Future<void> _openTutor() async {
    final configs = Provider.of<ConfigProvider>(context, listen: false);
    final preference = await loadTutorPreference();
    final target = resolveTutor(
      preference: preference,
      difyIds: configs.difyConfigs.map((config) => config.id).toList(),
      xiaozhiIds: configs.xiaozhiConfigs.map((config) => config.id).toList(),
    );
    if (!mounted) return;
    if (target.source == TutorSource.local || target.configId == null) {
      await _pushPage(const LocalTutorScreen());
      return;
    }
    final type =
        target.source == TutorSource.dify
            ? ConversationType.dify
            : ConversationType.xiaozhi;
    final conversations = Provider.of<ConversationProvider>(
      context,
      listen: false,
    );
    final existing =
        conversations.conversations
            .where(
              (item) =>
                  item.title == '家教' &&
                  item.type == type &&
                  item.configId == target.configId,
            )
            .toList();
    final conversation =
        existing.isNotEmpty
            ? existing.first
            : await conversations.createConversation(
              title: '家教',
              type: type,
              configId: target.configId!,
            );
    if (!mounted) return;
    await _pushPage(ChatScreen(conversation: conversation));
  }

  Future<String?> _askText({
    required String title,
    required String initial,
    String? help,
  }) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: const Color(0xFF1A1E27),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFFE8EAED),
                      fontSize: 20,
                    ),
                  ),
                  if (help != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      help,
                      style: const TextStyle(
                        color: Color(0xFF9AA0A6),
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    style: const TextStyle(
                      color: Color(0xFFF4F1EA),
                      fontSize: 18,
                    ),
                    cursorColor: const Color(0xFFE8EAED),
                    decoration: const InputDecoration(
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFF3C414B)),
                      ),
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFFE8EAED)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text(
                          '取消',
                          style: TextStyle(color: Color(0xFF9AA0A6)),
                        ),
                      ),
                      TextButton(
                        onPressed:
                            () => Navigator.of(
                              context,
                            ).pop(controller.text.trim()),
                        child: const Text(
                          '确定',
                          style: TextStyle(color: Color(0xFFE8EAED)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    controller.dispose();
    return result;
  }

  Future<void> _editCity() async {
    final city = await _askText(
      title: '天气城市',
      initial: _city,
      help: '时钟跟随平板的系统时间和时区。这里只用来查天气，不是时区。',
    );
    if (city == null || city.isEmpty || !mounted) return;
    setState(() {
      _city = city;
      _weather = null;
      _weatherFailed = false;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cityKey, city);
    await _refreshWeather();
  }

  Future<void> _showAgenda() async {
    await _refreshAgenda(requestPermission: true);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            return Dialog(
              backgroundColor: const Color(0xFF1A1E27),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 460,
                  maxHeight: 520,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(24, 20, 24, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '今天的安排',
                          style: TextStyle(
                            color: Color(0xFFE8EAED),
                            fontSize: 20,
                          ),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                      child: Text(
                        '没有日历应用时，添加的内容只存在这台设备上。',
                        style: TextStyle(
                          color: Color(0xFF9AA0A6),
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Flexible(
                      child:
                          _events.isEmpty
                              ? const Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                  '今天没有安排',
                                  style: TextStyle(
                                    color: Color(0xFFB7BCC4),
                                    fontSize: 18,
                                  ),
                                ),
                              )
                              : ListView(
                                shrinkWrap: true,
                                children: [
                                  for (final event in _events)
                                    ListTile(
                                      title: Text(
                                        '${_hhmm(event.start)}  ${event.title}',
                                        style: const TextStyle(
                                          color: Color(0xFFF4F1EA),
                                          fontSize: 18,
                                        ),
                                      ),
                                      subtitle:
                                          event.local
                                              ? null
                                              : const Text(
                                                '设备日历',
                                                style: TextStyle(
                                                  color: Color(0xFF9AA0A6),
                                                ),
                                              ),
                                      trailing:
                                          event.local
                                              ? IconButton(
                                                tooltip: '删除',
                                                onPressed: () async {
                                                  await _agenda.remove(
                                                    event.id,
                                                  );
                                                  await _refreshAgenda(
                                                    requestPermission: false,
                                                  );
                                                  setLocal(() {});
                                                },
                                                icon: const Icon(
                                                  Icons.close,
                                                  color: Color(0xFF9AA0A6),
                                                ),
                                              )
                                              : null,
                                    ),
                                ],
                              ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            child: const Text(
                              '关闭',
                              style: TextStyle(color: Color(0xFF9AA0A6)),
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await _addLocalEvent();
                              setLocal(() {});
                            },
                            child: const Text(
                              '添加',
                              style: TextStyle(color: Color(0xFFE8EAED)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _addLocalEvent() async {
    final title = await _askText(
      title: '添加安排',
      initial: '',
      help: '记在这台设备上，不写入系统日历。',
    );
    if (title == null || title.isEmpty || !mounted) return;
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now),
    );
    if (time == null || !mounted) return;
    await _agenda.add(
      title: title,
      start: DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
    await _refreshAgenda(requestPermission: false);
  }

  Future<void> _showAlarms() async {
    await _loadAlarms();
    if (mounted) setState(() {});
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            return Dialog(
              backgroundColor: const Color(0xFF1A1E27),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 460,
                  maxHeight: 520,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(24, 20, 24, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '闹钟',
                          style: TextStyle(
                            color: Color(0xFFE8EAED),
                            fontSize: 20,
                          ),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '每天到点提醒。时间用这台平板的系统时钟。',
                          style: TextStyle(
                            color: Color(0xFF9AA0A6),
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                    Flexible(
                      child:
                          _alarms.isEmpty
                              ? const Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                  '还没有闹钟',
                                  style: TextStyle(
                                    color: Color(0xFFB7BCC4),
                                    fontSize: 18,
                                  ),
                                ),
                              )
                              : ListView(
                                shrinkWrap: true,
                                children: [
                                  for (final alarm in _alarms)
                                    ListTile(
                                      title: Text(
                                        alarm.timeLabel,
                                        style: const TextStyle(
                                          color: Color(0xFFF4F1EA),
                                          fontSize: 22,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      subtitle:
                                          alarm.label.trim().isEmpty
                                              ? null
                                              : Text(
                                                alarm.label,
                                                style: const TextStyle(
                                                  color: Color(0xFF9AA0A6),
                                                ),
                                              ),
                                      leading: Switch(
                                        value: alarm.enabled,
                                        onChanged: (enabled) async {
                                          await _alarmsStore.update(
                                            alarm.copyWith(enabled: enabled),
                                          );
                                          await _loadAlarms();
                                          if (mounted) setState(() {});
                                          setLocal(() {});
                                        },
                                      ),
                                      trailing: IconButton(
                                        tooltip: '删除',
                                        onPressed: () async {
                                          await _alarmsStore.remove(alarm.id);
                                          await _loadAlarms();
                                          if (mounted) setState(() {});
                                          setLocal(() {});
                                        },
                                        icon: const Icon(
                                          Icons.close,
                                          color: Color(0xFF9AA0A6),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            child: const Text(
                              '关闭',
                              style: TextStyle(color: Color(0xFF9AA0A6)),
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await _addAlarm();
                              setLocal(() {});
                            },
                            child: const Text(
                              '添加',
                              style: TextStyle(color: Color(0xFFE8EAED)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (mounted) setState(() {});
  }

  Future<void> _addAlarm() async {
    final now = DateTime.now();
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now),
      helpText: '闹钟时间',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (time == null || !mounted) return;
    final label = await _askText(
      title: '闹钟备注',
      initial: '',
      help: '可以留空。',
    );
    if (!mounted) return;
    await _alarmsStore.add(
      hour: time.hour,
      minute: time.minute,
      label: label ?? '',
    );
    await _loadAlarms();
    if (mounted) setState(() {});
  }

  String _hhmm(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  String get _idleHint {
    if (_wake.ready) return '说「${_wake.phrase}」唤醒';
    if (_wake.preparing) return '正在准备唤醒';
    return '轻触屏幕';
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
          Padding(
            padding: const EdgeInsets.fromLTRB(36, 12, 48, 64),
            child: Row(
              children: [
                const Expanded(
                  flex: 6,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _LiveClock(compact: false),
                    ),
                  ),
                ),
                Expanded(flex: 5, child: _buildSideInfo()),
              ],
            ),
          ),
          Positioned(
            top: 8,
            right: 16,
            child: TextButton(
              onPressed: _showAlarms,
              child: const Text(
                '闹钟',
                style: TextStyle(
                  fontFamily: 'NotoSansSC',
                  color: Color(0xFFE8EAED),
                  fontSize: 18,
                ),
              ),
            ),
          ),
          if (_homeDevices.isNotEmpty)
            Positioned(
              left: 24,
              right: 24,
              bottom: 96,
              height: 56,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _homeDevices.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final device = _homeDevices[index];
                  final on = device.isOn;
                  return ActionChip(
                    backgroundColor:
                        on ? const Color(0xFF3A3324) : const Color(0xFF1A1E27),
                    label: Text(
                      '${device.name}  ${on ? '开' : '关'}',
                      style: const TextStyle(
                        fontFamily: 'NotoSansSC',
                        color: Color(0xFFF4F1EA),
                      ),
                    ),
                    onPressed: () => _toggleHomeDevice(device),
                  );
                },
              ),
            ),
          Align(
            alignment: const Alignment(0, 0.78),
            child: Text(
              _idleHint,
              style: const TextStyle(
                fontFamily: 'NotoSansSC',
                color: Color(0xFF8B919A),
                fontSize: 18,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          if (_wake.error != null)
            Align(
              alignment: const Alignment(0, 0.94),
              child: Text(
                _wake.error!,
                style: const TextStyle(
                  fontFamily: 'NotoSansSC',
                  color: Color(0xFF6E747C),
                  fontSize: 14,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSideInfo() {
    final weather = _weather;
    final temperature = weather == null ? '—°' : '${weather.temperatureC}°';
    final summary = weather?.summary ?? (_weatherFailed ? '天气暂时没有' : '天气稍后显示');
    final place = (weather?.place ?? _city).trim();
    final weatherLine = place.isEmpty ? summary : '$summary  ·  $place';
    final shown = _events.take(3);
    final nextAlarm = upcomingAlarm(_alarms, DateTime.now());
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          temperature,
          style: const TextStyle(
            fontFamily: 'NotoSansSC',
            color: Color(0xFFF4F1EA),
            fontSize: 72,
            height: 1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          weatherLine,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'NotoSansSC',
            color: Color(0xFFB7BCC4),
            fontSize: 22,
          ),
        ),
        const SizedBox(height: 28),
        const Text(
          '今天',
          style: TextStyle(
            fontFamily: 'NotoSansSC',
            color: Color(0xFF8B919A),
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 8),
        if (_events.isEmpty)
          const Text(
            '今天没有安排',
            style: TextStyle(
              fontFamily: 'NotoSansSC',
              color: Color(0xFFB7BCC4),
              fontSize: 20,
            ),
          )
        else
          for (final event in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${_hhmm(event.start)}   ${event.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'NotoSansSC',
                  color: Color(0xFFF4F1EA),
                  fontSize: 22,
                ),
              ),
            ),
        if (nextAlarm != null) ...[
          const SizedBox(height: 22),
          const Text(
            '下次闹钟',
            style: TextStyle(
              fontFamily: 'NotoSansSC',
              color: Color(0xFF8B919A),
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            nextAlarm.timeLabel,
            style: const TextStyle(
              fontFamily: 'NotoSansSC',
              color: Color(0xFFF4F1EA),
              fontSize: 22,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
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
                '在设置里填写原来的 WebSocket 地址。说唤醒词或按住说话，都会连到这个服务。',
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
      wakeBus: _wakeBus,
      prepareMicrophone: _wake.pauseMic,
      onConversationSession: (active) {
        _voiceSession = active;
        if (active) {
          _wake.pauseMic();
          _scheduleIdle();
        } else if (!_holdTalking) {
          _wake.scheduleResume(isPlaying: () => AudioUtil.isPlaying);
        }
      },
      onLeaveConversation: _collapse,
      onUserActivity: _scheduleIdle,
      onRecordingChanged: (recording) {
        _holdTalking = recording;
        if (recording) {
          _wake.pauseMic();
          _scheduleIdle();
        } else if (!_voiceSession) {
          _wake.scheduleResume(isPlaying: () => AudioUtil.isPlaying);
        }
      },
    );
  }
}

enum _IdleAction { settings, conversations, city, agenda, alarm, tutor }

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
    // Device local wall clock. Not a hardcoded city timezone.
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
