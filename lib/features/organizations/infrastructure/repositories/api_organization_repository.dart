import 'dart:developer';

import 'package:dio/dio.dart';

import '../../../../core/errors/api_error.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/entities/organization.dart';
import '../../domain/errors/organization_failure.dart';
import '../../domain/repositories/organization_repository.dart';

class ApiOrganizationRepository implements OrganizationRepository {
  ApiOrganizationRepository({required Dio authenticatedClient})
    : _authenticatedClient = authenticatedClient;

  final Dio _authenticatedClient;

  @override
  Future<AppResult<Organization>> createOrganization({
    required String name,
    required String type,
    required String operationalRole,
    required String timeZone,
    String? licenseNumber,
    String? specialty,
    List<String>? subspecialties,
    String? phoneNumber,
    String? bio,
    String? city,
    bool inDirectory = true,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _authenticatedClient.post(
        '/organizations',
        data: {
          'name': name,
          'type': type,
          'operationalRole': operationalRole,
          'timeZone': timeZone,
          if (licenseNumber != null && licenseNumber.isNotEmpty) 'licenseNumber': licenseNumber,
          if (specialty != null && specialty.isNotEmpty) 'specialty': specialty,
          if (subspecialties != null && subspecialties.isNotEmpty) 'subspecialties': subspecialties,
          if (phoneNumber != null && phoneNumber.isNotEmpty) 'phoneNumber': phoneNumber,
          if (bio != null && bio.isNotEmpty) 'bio': bio,
          if (city != null && city.isNotEmpty) 'city': city,
          'inDirectory': inDirectory,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );

      final data = response.data;
      return Success(_mapDataToOrganization(data));
    } on DioException catch (e) {
      return FailureResult(_handleDioException(e));
    } catch (e) {
      return FailureResult(ServerOrganizationFailure('Error desconocido: $e'));
    }
  }

  @override
  Future<AppResult<Organization>> getOrganization(String id) async {
    try {
      final response = await _authenticatedClient.get('/organizations/$id');
      return Success(_mapDataToOrganization(response.data));
    } on DioException catch (e) {
      return FailureResult(_handleDioException(e));
    } catch (e) {
      return FailureResult(ServerOrganizationFailure('Error desconocido: $e'));
    }
  }

  @override
  Future<AppResult<String?>> getActiveOrganizationId() async {
    try {
      final response = await _authenticatedClient.get('/users/me/active-organization');
      final activeOrgId = response.data['activeOrganizationId'] as String?;
      return Success(activeOrgId);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return const Success(null); // No active organization
      }
      return FailureResult(_handleDioException(e));
    } catch (e) {
      return FailureResult(ServerOrganizationFailure('Error desconocido: $e'));
    }
  }

  @override
  Future<AppResult<void>> setActiveOrganization(String organizationId) async {
    try {
      await _authenticatedClient.put(
        '/users/me/active-organization',
        data: {'organizationId': organizationId},
      );
      return const Success(null);
    } on DioException catch (e) {
      return FailureResult(_handleDioException(e));
    } catch (e) {
      return FailureResult(ServerOrganizationFailure('Error desconocido: $e'));
    }
  }

  Organization _mapDataToOrganization(Map<String, dynamic> data) {
    // Determine if data is wrapped in an 'organization' key
    final orgData = data.containsKey('organization') ? data['organization'] : data;

    return Organization(
      id: orgData['organizationId'] ?? orgData['id'],
      name: orgData['name'],
      type: orgData['type'],
      status: orgData['status'],
      timeZone: orgData['timeZone'],
      taxId: orgData['taxId'],
      ownerId: orgData['ownerId'],
      inDirectory: orgData['inDirectory'] as bool?,
      city: orgData['city'] as String?,
      mfaPolicy: orgData['mfaPolicy'] as String?,
      createdAt: DateTime.parse(orgData['createdAt']),
      updatedAt: orgData['updatedAt'] != null ? DateTime.parse(orgData['updatedAt']) : null,
    );
  }

  OrganizationFailure _handleDioException(DioException e) {
    final response = e.response;
    if (response != null) {
      final apiError = ApiError.fromResponse(response);
      if (response.statusCode == 400) {
        return ValidationOrganizationFailure(
          apiError.detail ?? 'Petición inválida.',
          code: apiError.code,
        );
      } else if (response.statusCode == 401) {
        return const UnauthenticatedOrganizationFailure();
      } else if (response.statusCode == 404) {
        return const NotFoundOrganizationFailure();
      } else if (response.statusCode == 409) {
        return ConflictOrganizationFailure(
          apiError.detail ?? 'Conflicto de estado.',
          code: apiError.code,
        );
      }
    }
    log(
      'DioException no manejada o sin respuesta: message=${e.message}, type=${e.type}',
      name: 'ApiOrganizationRepository',
      error: e,
    );
    return ServerOrganizationFailure('Error de red: ${e.message ?? e.toString()}');
  }
}
