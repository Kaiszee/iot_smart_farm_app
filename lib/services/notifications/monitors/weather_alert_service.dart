import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../user_counter_service.dart';
import '../notification_service.dart';
import '../models/notification_model.dart';

/// Weather Alert Service
/// Monitors weather conditions and sends rain-related notifications only.
///
/// Triggers:
///   - Rain now    : currently raining (1x per hour)
///   - Rain soon   : ≥60% chance in next 3 hrs (1x per hour)
///   - Rain today  : ≥50% chance in next 24 hrs (1x per day)
class WeatherAlertService {
  static final WeatherAlertService _instance = WeatherAlertService._internal();
  factory WeatherAlertService() => _instance;
  WeatherAlertService._internal();

  final NotificationService _notificationService = NotificationService();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Timer? _checkTimer;

  // Dedup flags
  bool _hasNotifiedRainNow = false;
  bool _hasNotifiedRainSoon = false;
  bool _hasNotifiedRainToday = false;

  String? _lastCheckDate;
  String? _lastCheckHour;

  // OpenWeather API (same key as WeatherService)
  static const String _apiKey = 'ca6f5f0810167431d32955c435826e53';
  static const String _baseUrl = 'https://api.openweathermap.org/data/2.5';

  /// Start monitoring (checks every 15 minutes)
  void startMonitoring() {
    stopMonitoring();
    _checkWeatherAlerts();
    _checkTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      _checkWeatherAlerts();
    });
  }

  /// Stop monitoring
  void stopMonitoring() {
    _checkTimer?.cancel();
    _checkTimer = null;
  }

  /// Resolve farm location via custom user ID (mirrors WeatherService pattern)
  Future<Map<String, double>?> _getFarmLocation() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return null;

      final userDoc = await UserCounterService().getUserByAuthUid(user.uid);
      if (userDoc == null || !userDoc.exists) return null;

      final doc = await _firestore
          .collection('users')
          .doc(userDoc.id)
          .collection('farm')
          .doc('location')
          .get();

      if (!doc.exists) return null;

      final data = doc.data()!;
      final lat = data['latitude']?.toDouble();
      final lng = data['longitude']?.toDouble();
      if (lat == null || lng == null) return null;

      return {'lat': lat, 'lng': lng};
    } catch (_) {
      return null;
    }
  }

  /// Main check loop
  Future<void> _checkWeatherAlerts() async {
    try {
      final now = DateTime.now();
      final today = '${now.year}-${now.month}-${now.day}';
      final currentHour = '$today-${now.hour}';

      // Reset daily flag on new day
      if (_lastCheckDate != today) {
        _lastCheckDate = today;
        _hasNotifiedRainToday = false;
      }

      // Reset hourly flags on new hour
      if (_lastCheckHour != currentHour) {
        _lastCheckHour = currentHour;
        _hasNotifiedRainNow = false;
        _hasNotifiedRainSoon = false;
      }

      final location = await _getFarmLocation();
      if (location == null) return;

      final lat = location['lat']!;
      final lon = location['lng']!;

      await Future.wait([
        _checkCurrentWeather(lat, lon),
        _checkWeatherForecast(lat, lon),
      ]);
    } catch (_) {}
  }

  /// Rain now — check current conditions
  Future<void> _checkCurrentWeather(double lat, double lon) async {
    if (_hasNotifiedRainNow) return;
    try {
      final url = Uri.parse(
          '$_baseUrl/weather?lat=$lat&lon=$lon&appid=$_apiKey&units=metric');
      final response = await http.get(url);
      if (response.statusCode != 200) return;

      final data = json.decode(response.body);
      final weather = data['weather'] as List;
      if (weather.isEmpty) return;

      final weatherMain = (weather[0]['main'] as String).toLowerCase();
      final weatherDesc = weather[0]['description'] as String;

      if (weatherMain.contains('rain') || weatherMain.contains('drizzle')) {
        await _notificationService.createNotification(
          severity: NotificationSeverity.info,
          category: NotificationCategory.weather,
          title: 'Rain Detected',
          message:
              'It is currently raining ($weatherDesc). You can skip irrigation and let the rain water your crops.',
          data: {
            'weatherType': weatherMain,
            'description': weatherDesc,
            'type': 'rain_now',
          },
        );
        _hasNotifiedRainNow = true;
      }
    } catch (_) {}
  }

  /// Rain soon + Rain today — check forecast
  Future<void> _checkWeatherForecast(double lat, double lon) async {
    if (_hasNotifiedRainSoon && _hasNotifiedRainToday) return;
    try {
      final url = Uri.parse(
          '$_baseUrl/forecast?lat=$lat&lon=$lon&appid=$_apiKey&units=metric');
      final response = await http.get(url);
      if (response.statusCode != 200) return;

      final data = json.decode(response.body);
      final list = data['list'] as List;
      final now = DateTime.now();

      // ── Rain soon: ≥60% in next 3 hours (1x per hour) ──────────────────
      if (!_hasNotifiedRainSoon) {
        final next3h = now.add(const Duration(hours: 3));
        double bestProb = 0;
        int hoursUntil = 0;

        for (final f in list) {
          final ft = DateTime.fromMillisecondsSinceEpoch(
              (f['dt'] as int) * 1000);
          if (ft.isAfter(now) && ft.isBefore(next3h)) {
            final pop = (f['pop'] as num?)?.toDouble() ?? 0;
            if (pop >= 0.6 && pop > bestProb) {
              bestProb = pop;
              hoursUntil = ft.difference(now).inHours.clamp(1, 3);
            }
          }
        }

        if (bestProb >= 0.6) {
          final pct = (bestProb * 100).toInt();
          await _notificationService.createNotification(
            severity: NotificationSeverity.info,
            category: NotificationCategory.weather,
            title: 'Rain Expected Soon',
            message:
                'Rain is $pct% likely within the next $hoursUntil ${hoursUntil == 1 ? 'hour' : 'hours'}. You may want to skip irrigation.',
            data: {
              'rainProbability': bestProb,
              'hoursUntilRain': hoursUntil,
              'type': 'rain_soon',
            },
          );
          _hasNotifiedRainSoon = true;
        }
      }

      // ── Rain today: ≥50% in next 24 hours (1x per day) ─────────────────
      if (!_hasNotifiedRainToday) {
        final next24h = now.add(const Duration(hours: 24));
        double maxProb = 0;

        for (final f in list) {
          final ft = DateTime.fromMillisecondsSinceEpoch(
              (f['dt'] as int) * 1000);
          if (ft.isBefore(next24h)) {
            final pop = (f['pop'] as num?)?.toDouble() ?? 0;
            if (pop > maxProb) maxProb = pop;
          }
        }

        if (maxProb >= 0.5) {
          final pct = (maxProb * 100).toInt();
          await _notificationService.createNotification(
            severity: NotificationSeverity.info,
            category: NotificationCategory.weather,
            title: 'Rain Forecast Today',
            message:
                'There is a $pct% chance of rain today. Consider skipping irrigation and saving water.',
            data: {
              'rainProbability': maxProb,
              'type': 'rain_forecast_today',
            },
          );
          _hasNotifiedRainToday = true;
        }
      }
    } catch (_) {}
  }
}
