import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A daily clock alarm. Times are wall-clock on the device, not a city zone.
class ClockAlarm {
  const ClockAlarm({
    required this.id,
    required this.hour,
    required this.minute,
    this.enabled = true,
    this.label = '',
  });

  final String id;
  final int hour;
  final int minute;
  final bool enabled;
  final String label;

  String get timeLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// Next ring in device local time. Same hour:minute still counts as now.
  DateTime nextFire(DateTime now) {
    final today = DateTime(now.year, now.month, now.day, hour, minute);
    final sameMinute = now.hour == hour && now.minute == minute;
    if (today.isAfter(now) || sameMinute) return today;
    return today.add(const Duration(days: 1));
  }

  bool isDue(DateTime now) =>
      enabled && now.hour == hour && now.minute == minute;

  ClockAlarm copyWith({
    int? hour,
    int? minute,
    bool? enabled,
    String? label,
  }) {
    return ClockAlarm(
      id: id,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      enabled: enabled ?? this.enabled,
      label: label ?? this.label,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
    'id': id,
    'hour': hour,
    'minute': minute,
    'enabled': enabled,
    'label': label,
  };

  static ClockAlarm? tryParse(Object? item) {
    if (item is! Map) return null;
    final json = Map<String, dynamic>.from(item);
    final hour = json['hour'];
    final minute = json['minute'];
    if (hour is! num || minute is! num) return null;
    final parsedHour = hour.toInt();
    final parsedMinute = minute.toInt();
    if (parsedHour < 0 ||
        parsedHour > 23 ||
        parsedMinute < 0 ||
        parsedMinute > 59) {
      return null;
    }
    final id = json['id'] as String? ?? '';
    if (id.isEmpty) return null;
    return ClockAlarm(
      id: id,
      hour: parsedHour,
      minute: parsedMinute,
      enabled: json['enabled'] as bool? ?? true,
      label: json['label'] as String? ?? '',
    );
  }
}

ClockAlarm? upcomingAlarm(List<ClockAlarm> alarms, DateTime now) {
  ClockAlarm? best;
  DateTime? bestAt;
  for (final alarm in alarms) {
    if (!alarm.enabled) continue;
    final at = alarm.nextFire(now);
    if (bestAt == null || at.isBefore(bestAt)) {
      best = alarm;
      bestAt = at;
    }
  }
  return best;
}

List<ClockAlarm> dueAlarms(List<ClockAlarm> alarms, DateTime now) =>
    alarms.where((alarm) => alarm.isDue(now)).toList();

/// Daily alarms stored on this device. No Android AlarmManager plugin.
class AlarmStore {
  static const prefsKey = 'clock_alarms';

  Future<List<ClockAlarm>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey);
    if (raw == null || raw.isEmpty) return const <ClockAlarm>[];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final alarms =
          list.map(ClockAlarm.tryParse).whereType<ClockAlarm>().toList();
      alarms.sort(_byTime);
      return alarms;
    } catch (_) {
      return const <ClockAlarm>[];
    }
  }

  Future<void> save(List<ClockAlarm> alarms) async {
    final prefs = await SharedPreferences.getInstance();
    final copy = List<ClockAlarm>.from(alarms)..sort(_byTime);
    await prefs.setString(
      prefsKey,
      jsonEncode(copy.map((alarm) => alarm.toJson()).toList()),
    );
  }

  Future<ClockAlarm> add({
    required int hour,
    required int minute,
    String label = '',
  }) async {
    final alarms = List<ClockAlarm>.from(await load());
    final alarm = ClockAlarm(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      hour: hour,
      minute: minute,
      enabled: true,
      label: label.trim(),
    );
    alarms.add(alarm);
    await save(alarms);
    return alarm;
  }

  Future<void> update(ClockAlarm alarm) async {
    final alarms = List<ClockAlarm>.from(await load());
    final index = alarms.indexWhere((item) => item.id == alarm.id);
    if (index < 0) return;
    alarms[index] = alarm;
    await save(alarms);
  }

  Future<void> remove(String id) async {
    final alarms = List<ClockAlarm>.from(await load());
    alarms.removeWhere((item) => item.id == id);
    await save(alarms);
  }

  static int _byTime(ClockAlarm a, ClockAlarm b) =>
      (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);
}
