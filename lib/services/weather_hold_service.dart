import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart';

import 'weather_service.dart';

/// ------------------------------------------------------------
/// WEATHER HOLD SERVICE
///
/// When rain ≥60% is expected and auto-irrigation is active:
///   1. Saves original soil_min to Firestore
///   2. Sets soilThreshLow = 95 in RTDB → ESP32 won't trigger pump
///   3. Logs the hold entry
///
/// When rain drops below 40%:
///   1. Restores original soil_min to RTDB
///   2. Clears hold flag in Firestore
///   3. Logs the release entry
/// ------------------------------------------------------------
class WeatherHoldService {
  static final WeatherHoldService _instance = WeatherHoldService._internal();
  factory WeatherHoldService() => _instance;
  WeatherHoldService._internal();

  final _auth     = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;
  final _rtdb     = FirebaseDatabase.instance;
  final _weather  = WeatherService();

  static const int _holdSoilMin     = 95; // ESP32 threshold during hold
  static const int _applyThreshold  = 60; // Rain % to trigger hold
  static const int _releaseThreshold = 40; // Rain % to release hold

  String get _uid => _auth.currentUser?.uid ?? '';

  // ── Check + apply hold if rain expected ─────────────────────
  Future<HoldResult> checkAndApplyHold({
    required String deviceId,
    required String cropId,
  }) async {
    try {
      final rain = await _weather.getRainPrediction();
      if (rain == null || !rain.willRain || rain.probability < _applyThreshold) {
        return HoldResult(action: HoldAction.noAction, message: 'No significant rain expected');
      }

      final ruleDoc = await _getRuleDoc(cropId);
      if (ruleDoc == null) return HoldResult(action: HoldAction.noAction, message: 'No irrigation rules found');

      final data = ruleDoc.data() as Map<String, dynamic>;
      if (data['mode'] != 'auto') return HoldResult(action: HoldAction.noAction, message: 'Auto mode not active');
      if (data['weather_hold_active'] == true) {
        return HoldResult(action: HoldAction.alreadyActive, message: 'Hold already active');
      }

      final originalSoilMin = (data['soil_min'] ?? 30).toInt();

      await Future.wait([
        ruleDoc.reference.update({
          'weather_hold_active': true,
          'soil_min_original': originalSoilMin,
          'weather_hold_started': FieldValue.serverTimestamp(),
          'weather_hold_reason': '${rain.probability}% rain expected',
        }),
        _rtdb.ref('commands/$deviceId').update({'soilThreshLow': _holdSoilMin}),
        _writeLog(
          deviceId: deviceId,
          cropId: cropId,
          type: 'weather_hold',
          reason: '${rain.probability}% rain expected',
          originalSoilMin: originalSoilMin,
        ),
      ]);

      return HoldResult(
        action: HoldAction.applied,
        message: '${rain.probability}% rain expected — auto-irrigation paused',
        rainProbability: rain.probability,
        originalSoilMin: originalSoilMin,
      );
    } catch (e) {
      return HoldResult(action: HoldAction.noAction, message: 'Error: $e');
    }
  }

  // ── Check + release hold if rain has passed ──────────────────
  Future<HoldResult> checkAndReleaseHold({
    required String deviceId,
    required String cropId,
  }) async {
    try {
      final ruleDoc = await _getRuleDoc(cropId);
      if (ruleDoc == null) return HoldResult(action: HoldAction.noAction, message: 'No rules found');

      final data = ruleDoc.data() as Map<String, dynamic>;
      if (data['weather_hold_active'] != true) {
        return HoldResult(action: HoldAction.noAction, message: 'No active hold');
      }

      final rain = await _weather.getRainPrediction();
      final stillExpected = rain != null && rain.willRain && rain.probability >= _releaseThreshold;
      if (stillExpected) {
        return HoldResult(action: HoldAction.noAction, message: 'Rain still expected (${rain!.probability}%)');
      }

      await _doRelease(
        deviceId: deviceId,
        ruleDoc: ruleDoc,
        data: data,
        cropId: cropId,
        reason: 'Rain no longer expected',
      );

      return HoldResult(action: HoldAction.released, message: 'Hold released — rain cleared');
    } catch (e) {
      return HoldResult(action: HoldAction.noAction, message: 'Error: $e');
    }
  }

  // ── Manual release by farmer ─────────────────────────────────
  Future<void> manualRelease({required String deviceId, required String cropId}) async {
    try {
      final ruleDoc = await _getRuleDoc(cropId);
      if (ruleDoc == null) return;
      final data = ruleDoc.data() as Map<String, dynamic>;
      if (data['weather_hold_active'] != true) return;
      await _doRelease(
        deviceId: deviceId,
        ruleDoc: ruleDoc,
        data: data,
        cropId: cropId,
        reason: 'Manually released by farmer',
      );
    } catch (_) {}
  }

  // ── Get current hold status for a crop ───────────────────────
  Future<HoldStatus?> getHoldStatus(String cropId) async {
    try {
      final ruleDoc = await _getRuleDoc(cropId);
      if (ruleDoc == null) return null;
      final data = ruleDoc.data() as Map<String, dynamic>;
      if (data['weather_hold_active'] != true) return null;
      return HoldStatus(
        reason: data['weather_hold_reason'] ?? 'Rain expected',
        originalSoilMin: (data['soil_min_original'] ?? 30).toInt(),
        startedAt: (data['weather_hold_started'] as Timestamp?)?.toDate(),
      );
    } catch (_) {
      return null;
    }
  }

  // ── Stream of log entries ────────────────────────────────────
  Stream<List<HoldLogEntry>> getLogsStream() {
    if (_uid.isEmpty) return const Stream.empty();
    return _firestore
        .collection('weather_hold_logs')
        .doc(_uid)
        .collection('entries')
        .orderBy('timestamp', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final d0 = d.data();
              return HoldLogEntry(
                id: d.id,
                type: d0['type'] ?? 'weather_hold',
                deviceId: d0['device_id'] ?? '',
                cropId: d0['crop_id'] ?? '',
                reason: d0['reason'] ?? '',
                originalSoilMin: (d0['original_soil_min'] ?? 30).toInt(),
                timestamp: (d0['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
                durationMinutes: d0['duration_minutes'] as int?,
              );
            }).toList());
  }

  // ── Helpers ──────────────────────────────────────────────────
  Future<DocumentSnapshot?> _getRuleDoc(String cropId) async {
    final snap = await _firestore
        .collection('irrigation_rules')
        .where('crop_id', isEqualTo: cropId)
        .limit(1)
        .get();
    return snap.docs.isEmpty ? null : snap.docs.first;
  }

  Future<void> _doRelease({
    required String deviceId,
    required DocumentSnapshot ruleDoc,
    required Map<String, dynamic> data,
    required String cropId,
    required String reason,
  }) async {
    final originalSoilMin = (data['soil_min_original'] ?? 30).toInt();
    final started = (data['weather_hold_started'] as Timestamp?)?.toDate();
    final durationMinutes = started != null
        ? DateTime.now().difference(started).inMinutes
        : null;

    await Future.wait([
      ruleDoc.reference.update({
        'weather_hold_active': false,
        'soil_min_original': FieldValue.delete(),
        'weather_hold_started': FieldValue.delete(),
        'weather_hold_reason': FieldValue.delete(),
      }),
      _rtdb.ref('commands/$deviceId').update({'soilThreshLow': originalSoilMin}),
      _writeLog(
        deviceId: deviceId,
        cropId: cropId,
        type: 'hold_released',
        reason: reason,
        originalSoilMin: originalSoilMin,
        durationMinutes: durationMinutes,
      ),
    ]);
  }

  Future<void> _writeLog({
    required String deviceId,
    required String cropId,
    required String type,
    required String reason,
    required int originalSoilMin,
    int? durationMinutes,
  }) async {
    if (_uid.isEmpty) return;
    await _firestore
        .collection('weather_hold_logs')
        .doc(_uid)
        .collection('entries')
        .add({
      'type': type,
      'device_id': deviceId,
      'crop_id': cropId,
      'reason': reason,
      'original_soil_min': originalSoilMin,
      'timestamp': FieldValue.serverTimestamp(),
      if (durationMinutes != null) 'duration_minutes': durationMinutes,
    });
  }
}

// ── Models ────────────────────────────────────────────────────

enum HoldAction { applied, released, alreadyActive, noAction }

class HoldResult {
  final HoldAction action;
  final String message;
  final int? rainProbability;
  final int? originalSoilMin;

  HoldResult({
    required this.action,
    required this.message,
    this.rainProbability,
    this.originalSoilMin,
  });
}

class HoldStatus {
  final String reason;
  final int originalSoilMin;
  final DateTime? startedAt;

  HoldStatus({
    required this.reason,
    required this.originalSoilMin,
    this.startedAt,
  });

  String get durationLabel {
    if (startedAt == null) return '';
    final diff = DateTime.now().difference(startedAt!);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    return '${diff.inHours}h ${diff.inMinutes % 60}m';
  }
}

class HoldLogEntry {
  final String id;
  final String type; // 'weather_hold' | 'hold_released'
  final String deviceId;
  final String cropId;
  final String reason;
  final int originalSoilMin;
  final DateTime timestamp;
  final int? durationMinutes;

  HoldLogEntry({
    required this.id,
    required this.type,
    required this.deviceId,
    required this.cropId,
    required this.reason,
    required this.originalSoilMin,
    required this.timestamp,
    this.durationMinutes,
  });

  bool get isHold => type == 'weather_hold';

  String get durationLabel {
    if (durationMinutes == null) return '';
    if (durationMinutes! < 60) return '${durationMinutes}m';
    final h = durationMinutes! ~/ 60;
    final m = durationMinutes! % 60;
    return m > 0 ? '${h}h ${m}m' : '${h}h';
  }
}
