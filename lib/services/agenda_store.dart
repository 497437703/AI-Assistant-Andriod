import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One item on the clock. [local] items were typed on this device.
class AgendaEvent {
  const AgendaEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.local,
  });

  final String id;
  final String title;
  final DateTime start;
  final bool local;
}

/// Local reminders plus whatever the device calendar provider returns.
class AgendaStore {
  static const _prefsKey = 'clock_local_events';
  static const _channel = MethodChannel('ai_assistant/agenda');

  Future<List<AgendaEvent>> loadLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return const <AgendaEvent>[];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((item) {
            final json = item as Map<String, dynamic>;
            return AgendaEvent(
              id: json['id'] as String,
              title: json['title'] as String? ?? '',
              start: DateTime.fromMillisecondsSinceEpoch(json['start'] as int),
              local: true,
            );
          })
          .where((event) => event.title.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return const <AgendaEvent>[];
    }
  }

  Future<void> add({required String title, required DateTime start}) async {
    final events = await loadLocal();
    events.add(
      AgendaEvent(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        title: title.trim(),
        start: start,
        local: true,
      ),
    );
    await _save(events);
  }

  Future<void> remove(String id) async {
    final events = await loadLocal();
    events.removeWhere((event) => event.id == id);
    await _save(events);
  }

  Future<void> _save(List<AgendaEvent> events) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      events
          .map(
            (event) => <String, Object>{
              'id': event.id,
              'title': event.title,
              'start': event.start.millisecondsSinceEpoch,
            },
          )
          .toList(),
    );
    await prefs.setString(_prefsKey, encoded);
  }

  /// Today's device calendar events. Empty when the provider or permission
  /// is missing, which is common on Android Things.
  Future<List<AgendaEvent>> loadDevice() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('todayEvents');
      if (raw == null) return const <AgendaEvent>[];
      final events = <AgendaEvent>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final title = item['title'] as String? ?? '';
        if (title.trim().isEmpty) continue;
        final startMillis = item['start'];
        if (startMillis is! int && startMillis is! num) continue;
        events.add(
          AgendaEvent(
            id: 'device-${events.length}-$startMillis',
            title: title.trim(),
            start: DateTime.fromMillisecondsSinceEpoch(
              (startMillis as num).toInt(),
            ),
            local: false,
          ),
        );
      }
      return events;
    } catch (_) {
      return const <AgendaEvent>[];
    }
  }
}
