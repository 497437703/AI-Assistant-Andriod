import 'dart:convert';

import 'package:ai_assistant/services/alarm_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('next fire uses the given local wall clock, not a city zone', () {
    const alarm = ClockAlarm(id: 'a', hour: 7, minute: 30);
    final morning = DateTime(2026, 12, 20, 6, 0);
    expect(alarm.nextFire(morning), DateTime(2026, 12, 20, 7, 30));

    final later = DateTime(2026, 12, 20, 8, 0);
    expect(alarm.nextFire(later), DateTime(2026, 12, 21, 7, 30));

    final sameMinute = DateTime(2026, 12, 20, 7, 30, 40);
    expect(alarm.nextFire(sameMinute), DateTime(2026, 12, 20, 7, 30));
    expect(alarm.isDue(sameMinute), isTrue);
    expect(alarm.isDue(later), isFalse);
  });

  test('upcoming alarm is the soonest enabled one in local time', () {
    final now = DateTime(2026, 12, 20, 10, 0);
    final alarms = [
      const ClockAlarm(id: 'off', hour: 10, minute: 5, enabled: false),
      const ClockAlarm(id: 'later', hour: 18, minute: 0),
      const ClockAlarm(id: 'soon', hour: 10, minute: 15),
    ];
    expect(upcomingAlarm(alarms, now)?.id, 'soon');
    expect(dueAlarms(alarms, DateTime(2026, 12, 20, 18, 0)).single.id, 'later');
    expect(upcomingAlarm(const [], now), isNull);
  });

  test('alarms persist on this device and reload', () async {
    final store = AlarmStore();
    await store.add(hour: 6, minute: 45, label: '起床');
    await store.add(hour: 21, minute: 0);

    final first = await store.load();
    expect(first, hasLength(2));
    expect(first.first.timeLabel, '06:45');
    expect(first.first.label, '起床');
    expect(first.last.hour, 21);

    await store.update(first.first.copyWith(enabled: false));
    final disabled = await store.load();
    expect(disabled.first.enabled, isFalse);

    await store.remove(disabled.last.id);
    final left = await store.load();
    expect(left, hasLength(1));
    expect(left.single.timeLabel, '06:45');

    final prefs = await SharedPreferences.getInstance();
    final raw = jsonDecode(prefs.getString(AlarmStore.prefsKey)!) as List;
    expect(raw, hasLength(1));
  });

  test('corrupt prefs do not throw', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AlarmStore.prefsKey: '{not-json',
    });
    expect(await AlarmStore().load(), isEmpty);
  });
}
