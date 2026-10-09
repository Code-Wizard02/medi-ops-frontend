import 'dart:developer';

import 'package:dio/dio.dart';

import '../../../../core/errors/api_error.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/entities/doctor.dart';
import '../../domain/errors/doctor_failure.dart';
import '../../domain/repositories/doctor_repository.dart';

class ApiDoctorRepository implements DoctorRepository {
  ApiDoctorRepository({
    required Dio authenticatedClient,
  }) : _authenticatedClient = authenticatedClient;

  final Dio _authenticatedClient;

  @override
  Future<AppResult<Doctor>> createIndependentDoctor({
    required String licenseNumber,
    String? specialty,
    List<String>? subspecialties,
    String? organizationName,
    required String timeZone,
    String? phoneNumber,
    String? bio,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _authenticatedClient.post(
        'doctors/independent',
        data: {
          'licenseNumber': licenseNumber,
          'timeZone': timeZone,
          if (specialty != null && specialty.isNotEmpty) 'specialty': specialty,
          if (subspecialties != null && subspecialties.isNotEmpty)
            'subspecialties': subspecialties,
          if (organizationName != null) 'organizationName': organizationName,
          if (phoneNumber != null && phoneNumber.isNotEmpty)
            'phoneNumber': phoneNumber,
          if (bio != null && bio.isNotEmpty) 'bio': bio,
        },
        options: Options(
          headers: {'Idempotency-Key': idempotencyKey},
        ),
      );

      final data = response.data;
      return Success(_mapDataToDoctor(data));
    } on DioException catch (e) {
      return FailureResult(_handleDioException(e));
    } catch (e) {
      return FailureResult(ServerDoctorFailure('Error desconocido: $e'));
    }
  }

  @override
  Future<AppResult<void>> requestMembership({
    required String organizationId,
    String? licenseNumber,
    String? specialty,
    List<String>? subspecialties,
    String? reason,
    String? phoneNumber,
    String? bio,
    required String idempotencyKey,
  }) async {
    try {
      await _authenticatedClient.post(
        'doctors/request-membership',
        data: {
          'organizationId': organizationId,
          if (licenseNumber != null && licenseNumber.isNotEmpty)
            'licenseNumber': licenseNumber,
          if (specialty != null && specialty.isNotEmpty) 'specialty': specialty,
          if (subspecialties != null && subspecialties.isNotEmpty)
            'subspecialties': subspecialties,
          if (reason != null && reason.isNotEmpty) 'reason': reason,
          if (phoneNumber != null && phoneNumber.isNotEmpty)
            'phoneNumber': phoneNumber,
          if (bio != null && bio.isNotEmpty) 'bio': bio,
        },
        options: Options(
          headers: {'Idempotency-Key': idempotencyKey},
        ),
      );

      return const Success(null);
    } on DioException catch (e) {
      return FailureResult(_handleDioException(e));
    } catch (e) {
      return FailureResult(ServerDoctorFailure('Error desconocido: $e'));
    }
  }

  // El alta independiente responde con la organización creada y el perfil médico
  // anidado en doctorProfile; otras respuestas lo envuelven en doctor o data.
  Doctor _mapDataToDoctor(dynamic rawData) {
    final Map<String, dynamic> data;
    if (rawData is Map<String, dynamic>) {
      if (rawData['doctor'] is Map<String, dynamic>) {
        data = rawData['doctor'] as Map<String, dynamic>;
      } else if (rawData['data'] is Map<String, dynamic>) {
        data = rawData['data'] as Map<String, dynamic>;
      } else {
        data = rawData;
      }
    } else {
      data = {};
    }
    final profile = data['doctorProfile'] is Map<String, dynamic>
        ? data['doctorProfile'] as Map<String, dynamic>
        : data;

    DateTime? parseDate(dynamic val) {
      if (val is String && val.isNotEmpty) {
        return DateTime.tryParse(val);
      }
      return null;
    }

    return Doctor(
      id: (data['organizationId'] ?? data['id'] ?? data['doctorId'] ?? '')
          as String,
      userId: (profile['userId'] ?? '') as String,
      license: (profile['licenseNumber'] ?? profile['license'] ?? '') as String,
      specialty: profile['specialty'] as String?,
      createdAt: parseDate(profile['createdAt']),
      updatedAt: parseDate(profile['updatedAt']),
    );
  }

  DoctorFailure _handleDioException(DioException e) {
    final response = e.response;
    if (response != null) {
      final apiError = ApiError.fromResponse(response);
      if (response.statusCode == 400) {
        return ValidationDoctorFailure(apiError.detail ?? 'Petición inválida.');
      } else if (response.statusCode == 401) {
        return const UnauthenticatedDoctorFailure();
      } else if (response.statusCode == 409) {
        return ConflictDoctorFailure(apiError.detail ?? 'Conflicto de estado.');
      }
    }
    log('DioException no manejada: message=${e.message}, type=${e.type}',
        name: 'ApiDoctorRepository', error: e);
    return ServerDoctorFailure('Error de red: ${e.message}');
  }
}
