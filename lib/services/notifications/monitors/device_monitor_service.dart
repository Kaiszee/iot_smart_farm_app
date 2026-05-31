import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../notification_service.dart';
import '../models/notification_model.dart';

/// Device Monitor Service
/// Monitors ESP32 devices for offline status and sensor failures.
///
/// Device triggers:
///   - Device offline (>2 min no heartbeat) → Critical
///   - Device back online                   → Info
///   - Sensor failure (error/fail status)   → Critical
///   - Sensor recovered                     → Info
///
/// Irrigation triggers:
///   - Water level <10%  → Critical
///   - Water level <30%  → Warning
///   - Water level ≥30%  → Info (recovery)
///
/// Crop (soil moisture) triggers:
///   <20%     → Critical  (Soil Critically Dry)
///   20–40%   → Warning   (Low Soil Moisture)
///   40–80%   → Info      (Soil Moisture Optimal — on recovery)
///   >80%     → Warning   (Soil Over-Saturated)
class DeviceMonitorService {
  static final DeviceMonitorService _instance = DeviceMonitorService._internal();
  factory DeviceMonitorService() => _instance;
  DeviceMonitorService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseDatabase _rtdb = FirebaseDatabase.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();

  StreamSubscription? _cropsSubscription;
  final Map<String, StreamSubscription> _deviceSubscriptions = {};

  final Set<String> _offlineDevices = {};
  final Map<String, Set<String>> _failedSensors = {};
  final Map<String, String> _lastWaterAlert = {};
  final Map<String, String> _lastSoilAlert = {};
  final Map<String, String> _lastpHAlert = {};
  final Map<String, String> _lastTempAlert = {};
  final Map<String, String> _lastHumidityAlert = {};

  /// Start monitoring all devices for current user
  void startMonitoring() {
    stopMonitoring();

    final user = _auth.currentUser;
    if (user == null) return;

    _cropsSubscription = _firestore
        .collection('crops')
        .where('farmer_id', isEqualTo: user.uid)
        .snapshots()
        .listen((snapshot) {
      final newDeviceIds = <String>{};
      for (var doc in snapshot.docs) {
        final deviceId = doc.data()['device_id'] as String?;
        if (deviceId != null) newDeviceIds.add(deviceId);
      }
      _updateDeviceSubscriptions(newDeviceIds);
    });
  }

  /// Stop monitoring
  void stopMonitoring() {
    _cropsSubscription?.cancel();
    _cropsSubscription = null;
    for (final sub in _deviceSubscriptions.values) {
      sub.cancel();
    }
    _deviceSubscriptions.clear();
    _offlineDevices.clear();
    _failedSensors.clear();
    _lastWaterAlert.clear();
    _lastSoilAlert.clear();
    _lastpHAlert.clear();
    _lastTempAlert.clear();
    _lastHumidityAlert.clear();
  }

  void _updateDeviceSubscriptions(Set<String> newDeviceIds) {
    final removed = _deviceSubscriptions.keys.toSet().difference(newDeviceIds);
    for (final id in removed) {
      _deviceSubscriptions[id]?.cancel();
      _deviceSubscriptions.remove(id);
    }

    for (final deviceId in newDeviceIds) {
      if (_deviceSubscriptions.containsKey(deviceId)) continue;

      _deviceSubscriptions[deviceId] = _rtdb
          .ref('sensors/$deviceId')
          .onValue
          .listen((event) {
        if (!event.snapshot.exists) return;
        final deviceData = event.snapshot.value as Map<dynamic, dynamic>;

        _checkDeviceOnlineStatus(deviceId, deviceData);
        _checkSensorHealth(deviceId, deviceData);

        final liveData = deviceData['live'] as Map<dynamic, dynamic>?;
        if (liveData == null) return;

        final waterLevel = liveData['waterLevel'];
        if (waterLevel != null) {
          _checkWaterLevel(deviceId, (waterLevel as num).toDouble());
        }

        final soilMoisture = liveData['soilMoisture'];
        if (soilMoisture != null) {
          _checkSoilMoisture(deviceId, (soilMoisture as num).toDouble());
        }

        final pH = liveData['pH'];
        if (pH != null) {
          _checkpHLevel(deviceId, (pH as num).toDouble());
        }

        final temperature = liveData['temperature'];
        if (temperature != null) {
          _checkTemperature(deviceId, (temperature as num).toDouble());
        }

        final humidity = liveData['humidity'];
        if (humidity != null) {
          _checkHumidity(deviceId, (humidity as num).toDouble());
        }
      });
    }
  }

  /// Device offline check
  Future<void> _checkDeviceOnlineStatus(
      String deviceId, Map<dynamic, dynamic> deviceData) async {
    try {
      final liveData = deviceData['live'] as Map<dynamic, dynamic>?;
      if (liveData == null) return;

      final lastSeen = liveData['lastSeen'] as int?;
      if (lastSeen == null) return;

      final lastSeenTime = DateTime.fromMillisecondsSinceEpoch(lastSeen);
      final timeSinceLastSeen = DateTime.now().difference(lastSeenTime);

      if (timeSinceLastSeen.inMinutes > 2) {
        if (!_offlineDevices.contains(deviceId)) {
          _offlineDevices.add(deviceId);
          await _notificationService.createNotification(
            severity: NotificationSeverity.critical,
            category: NotificationCategory.device,
            title: 'Device Offline',
            message:
                'Device $deviceId has been offline for ${timeSinceLastSeen.inMinutes} minutes. Check power and internet connection.',
            data: {
              'deviceId': deviceId,
              'lastSeen': lastSeen,
              'offlineDuration': timeSinceLastSeen.inMinutes,
            },
          );
        }
      } else {
        if (_offlineDevices.contains(deviceId)) {
          _offlineDevices.remove(deviceId);
          await _notificationService.createNotification(
            severity: NotificationSeverity.info,
            category: NotificationCategory.device,
            title: 'Device Back Online',
            message: 'Device $deviceId is now online and reporting data.',
            data: {'deviceId': deviceId},
          );
        }
      }
    } catch (_) {}
  }

  /// Sensor health check
  Future<void> _checkSensorHealth(
      String deviceId, Map<dynamic, dynamic> deviceData) async {
    try {
      final sensorHealth = deviceData['sensorHealth'] as Map<dynamic, dynamic>?;
      if (sensorHealth == null) return;

      final failedSensorsForDevice = _failedSensors[deviceId] ?? {};

      for (var entry in sensorHealth.entries) {
        final sensorName = entry.key as String;
        final sensorStatus = entry.value as String?;

        if (sensorStatus == 'error' || sensorStatus == 'fail') {
          if (!failedSensorsForDevice.contains(sensorName)) {
            failedSensorsForDevice.add(sensorName);
            _failedSensors[deviceId] = failedSensorsForDevice;
            await _notificationService.createNotification(
              severity: NotificationSeverity.critical,
              category: NotificationCategory.device,
              title: 'Sensor Failure',
              message:
                  '$sensorName sensor on device $deviceId is not responding. Check wiring and connections.',
              data: {
                'deviceId': deviceId,
                'sensorName': sensorName,
                'status': sensorStatus,
              },
            );
          }
        } else if (sensorStatus == 'ok') {
          if (failedSensorsForDevice.contains(sensorName)) {
            failedSensorsForDevice.remove(sensorName);
            await _notificationService.createNotification(
              severity: NotificationSeverity.info,
              category: NotificationCategory.device,
              title: 'Sensor Recovered',
              message:
                  '$sensorName sensor on device $deviceId is now working normally.',
              data: {'deviceId': deviceId, 'sensorName': sensorName},
            );
          }
        }
      }
    } catch (_) {}
  }

  /// Water level check
  Future<void> _checkWaterLevel(String deviceId, double waterLevel) async {
    try {
      if (waterLevel < 10) {
        if (_lastWaterAlert[deviceId] != 'critical') {
          _lastWaterAlert[deviceId] = 'critical';
          await _notificationService.createNotification(
            severity: NotificationSeverity.critical,
            category: NotificationCategory.irrigation,
            title: 'Water Level Critical',
            message:
                'Water tank is at ${waterLevel.toStringAsFixed(1)}%. Refill immediately to prevent pump damage.',
            data: {'deviceId': deviceId, 'waterLevel': waterLevel},
          );
        }
      } else if (waterLevel < 30) {
        if (_lastWaterAlert[deviceId] != 'warning' &&
            _lastWaterAlert[deviceId] != 'critical') {
          _lastWaterAlert[deviceId] = 'warning';
          await _notificationService.createNotification(
            severity: NotificationSeverity.warning,
            category: NotificationCategory.irrigation,
            title: 'Water Level Low',
            message:
                'Water tank is at ${waterLevel.toStringAsFixed(1)}%. Consider refilling soon.',
            data: {'deviceId': deviceId, 'waterLevel': waterLevel},
          );
        }
      } else {
        if (_lastWaterAlert[deviceId] != null) {
          _lastWaterAlert.remove(deviceId);
          await _notificationService.createNotification(
            severity: NotificationSeverity.info,
            category: NotificationCategory.irrigation,
            title: 'Water Level Normal',
            message:
                'Water tank level is now at ${waterLevel.toStringAsFixed(1)}%. Tank has been refilled.',
            data: {'deviceId': deviceId, 'waterLevel': waterLevel},
          );
        }
      }
    } catch (_) {}
  }

  /// pH level check
  Future<void> _checkpHLevel(String deviceId, double pH) async {
    try {
      if (pH < 5.5 || pH > 8.0) {
        if (_lastpHAlert[deviceId] != 'critical') {
          _lastpHAlert[deviceId] = 'critical';
          await _notificationService.createNotification(
            severity: NotificationSeverity.critical,
            category: NotificationCategory.crop,
            title: 'pH Level Critical',
            message:
                'Soil pH is ${pH.toStringAsFixed(1)} — outside safe range (5.5–8.0). Adjust immediately to prevent crop damage.',
            data: {'deviceId': deviceId, 'pH': pH},
          );
        }
      } else {
        if (_lastpHAlert[deviceId] != null) {
          _lastpHAlert.remove(deviceId);
          await _notificationService.createNotification(
            severity: NotificationSeverity.info,
            category: NotificationCategory.crop,
            title: 'pH Level Normal',
            message: 'Soil pH is now ${pH.toStringAsFixed(1)} — back to safe range.',
            data: {'deviceId': deviceId, 'pH': pH},
          );
        }
      }
    } catch (_) {}
  }

  /// Temperature check
  Future<void> _checkTemperature(String deviceId, double temperature) async {
    try {
      if (temperature > 35) {
        if (_lastTempAlert[deviceId] != 'hot_critical') {
          _lastTempAlert[deviceId] = 'hot_critical';
          await _notificationService.createNotification(
            severity: NotificationSeverity.critical,
            category: NotificationCategory.crop,
            title: 'Extreme Heat Alert',
            message:
                'Temperature is ${temperature.toStringAsFixed(1)}°C! Crops at risk — provide shade and increase watering immediately.',
            data: {'deviceId': deviceId, 'temperature': temperature},
          );
        }
      } else if (temperature > 30) {
        if (_lastTempAlert[deviceId] != 'hot_warning' &&
            _lastTempAlert[deviceId] != 'hot_critical') {
          _lastTempAlert[deviceId] = 'hot_warning';
          await _notificationService.createNotification(
            severity: NotificationSeverity.warning,
            category: NotificationCategory.crop,
            title: 'High Temperature Warning',
            message:
                'Temperature is ${temperature.toStringAsFixed(1)}°C. Monitor crops closely and ensure adequate watering.',
            data: {'deviceId': deviceId, 'temperature': temperature},
          );
        }
      } else if (temperature < 5) {
        if (_lastTempAlert[deviceId] != 'cold_critical') {
          _lastTempAlert[deviceId] = 'cold_critical';
          await _notificationService.createNotification(
            severity: NotificationSeverity.critical,
            category: NotificationCategory.crop,
            title: 'Frost Risk Alert',
            message:
                'Temperature is ${temperature.toStringAsFixed(1)}°C! Risk of frost damage — protect sensitive crops immediately.',
            data: {'deviceId': deviceId, 'temperature': temperature},
          );
        }
      } else if (temperature < 10) {
        if (_lastTempAlert[deviceId] != 'cold_warning' &&
            _lastTempAlert[deviceId] != 'cold_critical') {
          _lastTempAlert[deviceId] = 'cold_warning';
          await _notificationService.createNotification(
            severity: NotificationSeverity.warning,
            category: NotificationCategory.crop,
            title: 'Low Temperature Warning',
            message:
                'Temperature is ${temperature.toStringAsFixed(1)}°C. Cold stress may affect crop growth.',
            data: {'deviceId': deviceId, 'temperature': temperature},
          );
        }
      } else {
        if (_lastTempAlert[deviceId] != null) {
          _lastTempAlert.remove(deviceId);
          await _notificationService.createNotification(
            severity: NotificationSeverity.info,
            category: NotificationCategory.crop,
            title: 'Temperature Normal',
            message:
                'Temperature is now ${temperature.toStringAsFixed(1)}°C — back to optimal range.',
            data: {'deviceId': deviceId, 'temperature': temperature},
          );
        }
      }
    } catch (_) {}
  }

  /// Humidity check
  Future<void> _checkHumidity(String deviceId, double humidity) async {
    try {
      if (humidity > 85) {
        if (_lastHumidityAlert[deviceId] != 'high') {
          _lastHumidityAlert[deviceId] = 'high';
          await _notificationService.createNotification(
            severity: NotificationSeverity.warning,
            category: NotificationCategory.crop,
            title: 'High Humidity Warning',
            message:
                'Humidity is ${humidity.toStringAsFixed(0)}%. High risk of fungal diseases — ensure good air circulation and inspect crops.',
            data: {'deviceId': deviceId, 'humidity': humidity},
          );
        }
      } else if (humidity < 30) {
        if (_lastHumidityAlert[deviceId] != 'low') {
          _lastHumidityAlert[deviceId] = 'low';
          await _notificationService.createNotification(
            severity: NotificationSeverity.warning,
            category: NotificationCategory.crop,
            title: 'Low Humidity Warning',
            message:
                'Humidity is ${humidity.toStringAsFixed(0)}%. Crops may lose moisture quickly — consider increasing irrigation frequency.',
            data: {'deviceId': deviceId, 'humidity': humidity},
          );
        }
      } else {
        if (_lastHumidityAlert[deviceId] != null) {
          _lastHumidityAlert.remove(deviceId);
          await _notificationService.createNotification(
            severity: NotificationSeverity.info,
            category: NotificationCategory.crop,
            title: 'Humidity Normal',
            message:
                'Humidity is now ${humidity.toStringAsFixed(0)}% — back to normal range.',
            data: {'deviceId': deviceId, 'humidity': humidity},
          );
        }
      }
    } catch (_) {}
  }

  /// Soil moisture — 4-state check
  Future<void> _checkSoilMoisture(String deviceId, double soilMoisture) async {
    try {
      if (soilMoisture < 20) {
        if (_lastSoilAlert[deviceId] != 'critical') {
          _lastSoilAlert[deviceId] = 'critical';
          await _notificationService.createNotification(
            severity: NotificationSeverity.critical,
            category: NotificationCategory.crop,
            title: 'Soil Critically Dry',
            message:
                'Soil moisture is ${soilMoisture.toStringAsFixed(1)}%. Crops are stressed — irrigate immediately to prevent wilting.',
            data: {'deviceId': deviceId, 'soilMoisture': soilMoisture},
          );
        }
      } else if (soilMoisture < 40) {
        if (_lastSoilAlert[deviceId] != 'warning' &&
            _lastSoilAlert[deviceId] != 'critical') {
          _lastSoilAlert[deviceId] = 'warning';
          await _notificationService.createNotification(
            severity: NotificationSeverity.warning,
            category: NotificationCategory.crop,
            title: 'Low Soil Moisture',
            message:
                'Soil moisture is ${soilMoisture.toStringAsFixed(1)}%. Consider watering soon to maintain optimal growth.',
            data: {'deviceId': deviceId, 'soilMoisture': soilMoisture},
          );
        }
      } else if (soilMoisture > 80) {
        if (_lastSoilAlert[deviceId] != 'saturated') {
          _lastSoilAlert[deviceId] = 'saturated';
          await _notificationService.createNotification(
            severity: NotificationSeverity.warning,
            category: NotificationCategory.crop,
            title: 'Soil Over-Saturated',
            message:
                'Soil moisture is ${soilMoisture.toStringAsFixed(1)}%. Risk of root rot — stop irrigation and ensure proper drainage.',
            data: {'deviceId': deviceId, 'soilMoisture': soilMoisture},
          );
        }
      } else {
        // 40–80% optimal — fire once when recovering from an alert
        if (_lastSoilAlert[deviceId] != null) {
          _lastSoilAlert.remove(deviceId);
          await _notificationService.createNotification(
            severity: NotificationSeverity.info,
            category: NotificationCategory.crop,
            title: 'Soil Moisture Optimal',
            message:
                'Soil moisture is now ${soilMoisture.toStringAsFixed(1)}% — optimal for healthy growth.',
            data: {'deviceId': deviceId, 'soilMoisture': soilMoisture},
          );
        }
      }
    } catch (_) {}
  }
}
