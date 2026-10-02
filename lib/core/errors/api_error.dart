import 'package:dio/dio.dart';

class ApiError {
  const ApiError({
    required this.status,
    required this.code,
    this.title,
    this.detail,
    this.instance,
  });

  factory ApiError.fromResponse(Response<dynamic>? response) {
    final data = response?.data;
    if (data is Map<String, dynamic>) {
      return ApiError(
        status: data['status'] as int? ?? response?.statusCode ?? 500,
        code: data['code'] as String? ?? 'UNKNOWN',
        title: data['title'] as String?,
        detail: data['detail'] as String?,
        instance: data['instance'] as String?,
      );
    }
    return ApiError(
      status: response?.statusCode ?? 500,
      code: 'UNKNOWN',
    );
  }

  final int status;
  final String code;
  final String? title;
  final String? detail;
  final String? instance;
}