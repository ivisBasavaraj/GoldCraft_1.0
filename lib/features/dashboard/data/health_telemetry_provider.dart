import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

/// The newest reading received by the backend from a Raspberry Pi device.
/// Null means no device has reported yet; it never represents made-up readings.
class HealthTelemetry {
  final String deviceId;
  final double? bpm;
  final double? spo2;
  final String motion;
  final String status;
  final double? accelerationG;
  final int? red;
  final int? ir;
  final DateTime observedAt;
  final DateTime receivedAt;

  const HealthTelemetry({
    required this.deviceId,
    required this.bpm,
    required this.spo2,
    required this.motion,
    required this.status,
    required this.accelerationG,
    required this.red,
    required this.ir,
    required this.observedAt,
    required this.receivedAt,
  });

  factory HealthTelemetry.fromJson(Map<String, dynamic> json) => HealthTelemetry(
        deviceId: json['deviceId'] as String? ?? 'Unknown device',
        bpm: (json['bpm'] as num?)?.toDouble(),
        spo2: (json['spo2'] as num?)?.toDouble(),
        motion: json['motion'] as String? ?? 'Unknown',
        status: json['status'] as String? ?? 'No status',
        accelerationG: (json['accelerationG'] as num?)?.toDouble(),
        red: (json['red'] as num?)?.toInt(),
        ir: (json['ir'] as num?)?.toInt(),
        observedAt: DateTime.tryParse(json['observedAt'] as String? ?? '')?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0),
        receivedAt: DateTime.tryParse(json['receivedAt'] as String? ?? '')?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0),
      );

  bool get hasPossibleFall => motion.toUpperCase() == 'POSSIBLE FALL';

  bool get isFresh => DateTime.now().difference(receivedAt).inSeconds <= 30;
}

final healthTelemetryProvider = FutureProvider<HealthTelemetry?>((ref) async {
  final dio = ref.read(dioProvider);
  try {
    final response = await dio.get('/health/latest');
    final raw = response.data is String
        ? jsonDecode(response.data as String) as Map<String, dynamic>
        : (response.data as Map<String, dynamic>? ?? <String, dynamic>{});
    final data = raw['data'];
    if (data == null) return null;
    return HealthTelemetry.fromJson(data as Map<String, dynamic>);
  } on DioException catch (e) {
    throw mapDioError(e);
  }
});
