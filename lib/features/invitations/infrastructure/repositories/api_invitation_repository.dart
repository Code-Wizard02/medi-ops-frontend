import 'dart:developer';

import 'package:dio/dio.dart';

import '../../../../core/errors/api_error.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/entities/invitation.dart';
import '../../domain/errors/invitation_failure.dart';
import '../../domain/repositories/invitation_repository.dart';

class ApiInvitationRepository implements InvitationRepository {
  ApiInvitationRepository({
    required Dio authenticatedClient,
    required Dio publicClient,
  })  : _authenticatedClient = authenticatedClient,
        _publicClient = publicClient;

  final Dio _authenticatedClient;
  final Dio _publicClient;

  @override
  Future<AppResult<Invitation>> getInvitationDetails(String token) async {
    try {
      final response = await _publicClient.get('/invitations/$token');
      final data = response.data;
      return Success(_mapDataToInvitation(data));
    } on DioException catch (e) {
      return FailureResult(_handleDioException(e));
    } catch (e) {
      return FailureResult(ServerInvitationFailure('Error desconocido: $e'));
    }
  }

  @override
  Future<AppResult<void>> acceptInvitation(String token) async {
    try {
      await _authenticatedClient.post('/invitations/$token/accept');
      return const Success(null);
    } on DioException catch (e) {
      return FailureResult(_handleDioException(e));
    } catch (e) {
      return FailureResult(ServerInvitationFailure('Error desconocido: $e'));
    }
  }

  @override
  Future<AppResult<List<Invitation>>> getMyInvitations() async {
    try {
      final response = await _authenticatedClient.get('/users/me/invitations');
      final data = response.data;

      final List<dynamic> items = data['invitations'] ?? [];
      final List<Invitation> invitations = items
          .map((item) => _mapDataToInvitation(item as Map<String, dynamic>))
          .toList();

      return Success(invitations);
    } on DioException catch (e) {
      return FailureResult(_handleDioException(e));
    } catch (e) {
      return FailureResult(ServerInvitationFailure('Error desconocido: $e'));
    }
  }

  @override
  Future<AppResult<String>> createInvitation({
    required String organizationId,
    required String email,
    required String governanceRole,
    required String operationalRole,
    int? expiresInDays,
  }) async {
    try {
      final response = await _authenticatedClient.post(
        '/organizations/$organizationId/invitations',
        data: {
          'email': email,
          'governanceRole': governanceRole,
          'operationalRole': operationalRole,
          if (expiresInDays != null) 'expiresInDays': expiresInDays,
        },
      );
      final token = response.data['invitationToken'] as String;
      return Success(token);
    } on DioException catch (e) {
      return FailureResult(_handleDioException(e));
    } catch (e) {
      return FailureResult(ServerInvitationFailure('Error desconocido: $e'));
    }
  }

  Invitation _mapDataToInvitation(Map<String, dynamic> data) {
    return Invitation(
      inviteId: data['inviteId'],
      organizationId: data['organizationId'],
      organizationName: data['organizationName'],
      email: data['email'],
      governanceRole: data['governanceRole'],
      operationalRole: data['operationalRole'],
      status: data['status'],
      expiresAt: DateTime.parse(data['expiresAt']),
    );
  }

  InvitationFailure _handleDioException(DioException e) {
    final response = e.response;
    if (response != null) {
      final apiError = ApiError.fromResponse(response);
      if (response.statusCode == 400) {
        return ValidationInvitationFailure(
            apiError.detail ?? 'Petición inválida.');
      } else if (response.statusCode == 401) {
        return const UnauthenticatedInvitationFailure();
      } else if (response.statusCode == 404) {
        return const NotFoundInvitationFailure();
      } else if (response.statusCode == 409) {
        return ConflictInvitationFailure(
            apiError.detail ?? 'Conflicto de estado.');
      }
    }
    log('DioException no manejada: message=${e.message}, type=${e.type}',
        name: 'ApiInvitationRepository', error: e);
    return ServerInvitationFailure('Error de red: ${e.message}');
  }
}