import 'package:dio/dio.dart';

class InvalidParam {
  const InvalidParam({
    required this.name,
    required this.reason,
  });

  factory InvalidParam.fromJson(Map<String, dynamic> json) {
    return InvalidParam(
      name: json['name'] as String? ?? 'unknown',
      reason: json['reason'] as String? ?? 'invalid',
    );
  }

  final String name;
  final String reason;
}

class ProblemDetails {
  const ProblemDetails({
    required this.status,
    required this.code,
    this.type,
    this.title,
    this.detail,
    this.instance,
    this.invalidParams = const [],
  });

  factory ProblemDetails.fromResponse(Response<dynamic>? response) {
    final data = response?.data;
    if (data is Map<String, dynamic>) {
      final invalidParamsRaw = data['invalid_params'];
      final params = <InvalidParam>[];
      if (invalidParamsRaw is List) {
        for (final item in invalidParamsRaw) {
          if (item is Map<String, dynamic>) {
            params.add(InvalidParam.fromJson(item));
          }
        }
      }

      return ProblemDetails(
        status: data['status'] as int? ?? response?.statusCode ?? 500,
        code: data['code'] as String? ?? 'UNKNOWN',
        type: data['type'] as String?,
        title: data['title'] as String?,
        detail: data['detail'] as String?,
        instance: data['instance'] as String?,
        invalidParams: params,
      );
    }
    return ProblemDetails(
      status: response?.statusCode ?? 500,
      code: 'UNKNOWN',
    );
  }

  final int status;
  final String code;
  final String? type;
  final String? title;
  final String? detail;
  final String? instance;
  final List<InvalidParam> invalidParams;
}