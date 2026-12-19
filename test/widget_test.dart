import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_assistant/providers/config_provider.dart';
import 'package:ai_assistant/providers/conversation_provider.dart';
import 'package:ai_assistant/providers/theme_provider.dart';
import 'package:ai_assistant/screens/clock_home_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ClockHomeScreen.startBackgroundServices = false;
  });

  tearDown(() {
    ClockHomeScreen.startBackgroundServices = true;
  });

  testWidgets('clock is the idle home, conversation waits for a tap', (
    tester,
  ) async {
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

    expect(find.byType(ClockHomeScreen), findsOneWidget);
    expect(find.text('轻触屏幕'), findsOneWidget);
    expect(find.text('上海'), findsNothing);
    expect(find.textContaining('上海'), findsOneWidget);
    expect(find.text('今天没有安排'), findsOneWidget);
    expect(find.text('按住说话'), findsNothing);
    expect(find.textContaining(':'), findsWidgets);

    await tester.tap(find.byType(ClockHomeScreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('还没有小智服务'), findsOneWidget);
    expect(find.text('打开设置'), findsOneWidget);
    expect(find.text('按住说话'), findsNothing);
  });
}
