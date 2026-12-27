import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

final usersProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.read(dioProvider);
  try {
    final res = await dio.get('/users');
    final raw = res.data is String
        ? jsonDecode(res.data as String) as Map<String, dynamic>
        : res.data as Map<String, dynamic>;
    final inner = raw['data'] as Map<String, dynamic>? ?? {};
    final list = inner['items'] as List<dynamic>? ?? [];
    return list.cast<Map<String, dynamic>>();
  } on DioException catch (e) {
    throw mapDioError(e);
  }
});
