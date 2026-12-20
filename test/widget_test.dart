import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_assistant/providers/config_provider.dart';
import 'package:ai_assistant/providers/conversation_provider.dart';
import 'package:ai_assistant/providers/theme_provider.dart';
import 'package:ai_assistant/screens/clock_home_screen.dart';
import 'package:ai_assistant/services/alarm_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ClockHomeScreen.startBackgroundServices = false;
  });

  tearDown(() {
    ClockHomeScreen.startBackgroundServices = true;
  });

  Future<void> pumpClock(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => ConfigProvider()),
          ChangeNotifierProvider(create: (_) => ConversationProvider()),
        ],
        child: const MaterialApp(home: ClockHomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('clock is the idle home, conversation waits for a tap', (
    tester,
  ) async {
    await pumpClock(tester);

    expect(find.byType(ClockHomeScreen), findsOneWidget);
    expect(find.text('轻触屏幕'), findsOneWidget);
    expect(find.text('上海'), findsNothing);
    expect(find.textContaining('上海'), findsNothing);
    expect(find.text('今天没有安排'), findsOneWidget);
    expect(find.text('闹钟'), findsOneWidget);
    expect(find.text('家教'), findsNothing);
    expect(find.text('按住说话'), findsNothing);
    expect(find.textContaining(':'), findsWidgets);

    final now = DateTime.now();
    final hhmm =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    expect(find.text(hhmm), findsOneWidget);

    await tester.tap(find.byType(ClockHomeScreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('还没有小智服务'), findsOneWidget);
    expect(find.text('打开设置'), findsOneWidget);
    expect(find.text('按住说话'), findsNothing);
  });

  testWidgets('clock chrome opens alarms instead of tutor', (tester) async {
    await pumpClock(tester);

    await tester.tap(find.text('闹钟'));
    await tester.pump();
    await tester.pump();

    expect(find.text('还没有闹钟'), findsOneWidget);
    expect(find.text('添加'), findsOneWidget);
    expect(find.text('还没有小智服务'), findsNothing);
    expect(find.text('家教'), findsNothing);
  });

  testWidgets('upcoming alarm uses persisted local time on the clock', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AlarmStore.prefsKey: jsonEncode([
        const ClockAlarm(id: 'wake', hour: 6, minute: 45).toJson(),
      ]),
    });
    await pumpClock(tester);

    expect(find.text('下次闹钟'), findsOneWidget);
    expect(find.text('06:45'), findsOneWidget);
    expect(find.textContaining('上海'), findsNothing);
  });
}
