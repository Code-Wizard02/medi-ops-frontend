import 'package:dio/dio.dart';

import 'problem_details.dart';

extension DioExceptionX on DioException {
  ProblemDetails get problemDetails {
    return ProblemDetails.fromResponse(response);
  }

  String? get userFriendlyMessage {
    final problem = problemDetails;
    if (problem.invalidParams.isNotEmpty) {
      return problem.invalidParams.map((p) => p.reason).join('\n');
    }
    if (problem.detail != null && problem.detail!.trim().isNotEmpty) {
      return problem.detail!.trim();
    }
    if (problem.title != null && problem.title!.trim().isNotEmpty) {
      return problem.title!.trim();
    }
    return null;
  }

  /// La petición no llegó al servidor o no hubo respuesta: sin internet, tiempo agotado.
  bool get isOffline =>
      response == null &&
      type != DioExceptionType.cancel &&
      type != DioExceptionType.badCertificate;
}