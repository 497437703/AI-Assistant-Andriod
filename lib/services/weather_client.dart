import 'dart:convert';

import 'package:ai_assistant/utils/weather_text.dart';
import 'package:http/http.dart' as http;

/// Current conditions from the public Open-Meteo API. No key and no GPS.
class WeatherNow {
  const WeatherNow({
    required this.query,
    required this.place,
    required this.temperatureC,
    required this.weatherCode,
    required this.fetchedAt,
  });

  final String query;
  final String place;
  final int temperatureC;
  final int weatherCode;
  final DateTime fetchedAt;

  String get summary => weatherLabel(weatherCode);

  Map<String, Object> toJson() => <String, Object>{
    'query': query,
    'place': place,
    'temperatureC': temperatureC,
    'weatherCode': weatherCode,
    'fetchedAt': fetchedAt.toIso8601String(),
  };

  static WeatherNow? tryParse(String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return WeatherNow(
        query: json['query'] as String? ?? '',
        place: json['place'] as String? ?? '',
        temperatureC: (json['temperatureC'] as num).toInt(),
        weatherCode: (json['weatherCode'] as num).toInt(),
        fetchedAt: DateTime.parse(json['fetchedAt'] as String),
      );
    } catch (_) {
      return null;
    }
  }
}

class WeatherClient {
  WeatherClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<WeatherNow> fetch(String city) async {
    final query = city.trim();
    if (query.isEmpty) {
      throw Exception('城市为空');
    }

    final geoUri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': query,
      'count': '1',
      'language': 'zh',
      'format': 'json',
    });
    final geoResponse = await _client
        .get(geoUri)
        .timeout(const Duration(seconds: 12));
    if (geoResponse.statusCode != 200) {
      throw Exception('地理编码失败 ${geoResponse.statusCode}');
    }
    final geo = jsonDecode(geoResponse.body) as Map<String, dynamic>;
    final results = geo['results'] as List<dynamic>?;
    if (results == null || results.isEmpty) {
      throw Exception('找不到城市');
    }
    final first = results.first as Map<String, dynamic>;
    final latitude = (first['latitude'] as num).toDouble();
    final longitude = (first['longitude'] as num).toDouble();
    final placeName = (first['name'] as String?)?.trim();
    final place = (placeName == null || placeName.isEmpty) ? query : placeName;

    final forecastUri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'current': 'temperature_2m,weather_code',
      'timezone': 'auto',
    });
    final forecast = await _client
        .get(forecastUri)
        .timeout(const Duration(seconds: 12));
    if (forecast.statusCode != 200) {
      throw Exception('天气预报失败 ${forecast.statusCode}');
    }
    final body = jsonDecode(forecast.body) as Map<String, dynamic>;
    final current = body['current'] as Map<String, dynamic>;
    return WeatherNow(
      query: query,
      place: place,
      temperatureC: (current['temperature_2m'] as num).round(),
      weatherCode: (current['weather_code'] as num).toInt(),
      fetchedAt: DateTime.now(),
    );
  }

  void close() {
    _client.close();
  }
}
