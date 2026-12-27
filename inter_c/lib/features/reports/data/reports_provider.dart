import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

final dashboardReportProvider =
    FutureProvider<Map<String, dynamic>>((ref) async {
  final dio = ref.read(dioProvider);
  try {
    final res = await dio.get('/reports/dashboard');
    final raw = res.data as Map<String, dynamic>? ?? {};
    return raw['data'] as Map<String, dynamic>? ?? raw;
  } on DioException catch (e) {
    throw mapDioError(e);
  }
});

final meltingGroupReportProvider = FutureProvider<List<dynamic>>((ref) async {
  final dio = ref.read(dioProvider);
  try {
    final res = await dio.get('/reports/melting-groups');
    final raw = res.data as Map<String, dynamic>? ?? {};
    return raw['data'] as List<dynamic>? ?? [];
  } on DioException catch (e) {
    throw mapDioError(e);
  }
});
