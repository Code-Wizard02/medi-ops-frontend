import 'dart:developer';

import 'package:dio/dio.dart';

import '../../../../core/errors/api_error.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/entities/onboarding_status.dart';
import '../../domain/errors/onboarding_failure.dart';
import '../../domain/repositories/onboarding_repository.dart';

class ApiOnboardingRepository implements OnboardingRepository {
  ApiOnboardingRepository({
    required Dio authenticatedClient,
  }) : _authenticatedClient = authenticatedClient;

  final Dio _authenticatedClient;

  @override
  Future<AppResult<OnboardingStatus>> getOnboardingStatus() async {
    try {
      final response =
          await _authenticatedClient.get<Map<String, dynamic>>('onboarding');

      final data = response.data;
      if (data == null) {
        return const FailureResult(
            ServerOnboardingFailure('Respuesta nula del servidor.'));
      }

      return Success(_mapToEntity(data));
    } on DioException catch (e) {
      log('DioException en getOnboardingStatus: tipo=${e.type}, msj=${e.message}, resp=${e.response?.data}',
          name: 'ApiOnboardingRepo', error: e);
      return FailureResult(_handleDioException(e));
    } catch (e) {
      log('Excepción general en getOnboardingStatus: $e',
          name: 'ApiOnboardingRepo', error: e);
      return const FailureResult(
          ServerOnboardingFailure('Error al procesar la respuesta.'));
    }
  }

  @override
  Future<AppResult<OnboardingStatus>> selectOnboardingRoute({
    required String route,
  }) async {
    try {
      final response = await _authenticatedClient.post<Map<String, dynamic>>(
        'onboarding/route',
        data: {'route': route},
      );
      return Success(_mapToEntity(response.data!));
    } on DioException catch (e) {
      log('DioException en selectOnboardingRoute: tipo=${e.type}, msj=${e.message}, resp=${e.response?.data}',
          name: 'ApiOnboardingRepo', error: e);
      return FailureResult(_handleDioException(e));
    } catch (e) {
      log('Excepción general en selectOnboardingRoute: $e',
          name: 'ApiOnboardingRepo', error: e);
      return const FailureResult(
          ServerOnboardingFailure('Error al procesar la respuesta.'));
    }
  }

  @override
  Future<AppResult<OnboardingStatus>> advanceOnboardingStep({
    required String expectedStep,
    required String nextStep,
    String? route,
  }) async {
    try {
      final payload = {
        'expectedStep': expectedStep,
        'nextStep': nextStep,
        if (route != null) 'route': route,
      };
      final response = await _authenticatedClient.post<Map<String, dynamic>>(
        'onboarding/advance',
        data: payload,
      );
      return Success(_mapToEntity(response.data!));
    } on DioException catch (e) {
      log('DioException en advanceOnboardingStep: tipo=${e.type}, msj=${e.message}, resp=${e.response?.data}',
          name: 'ApiOnboardingRepo', error: e);
      return FailureResult(_handleDioException(e));
    } catch (e) {
      log('Excepción general en advanceOnboardingStep: $e',
          name: 'ApiOnboardingRepo', error: e);
      return const FailureResult(
          ServerOnboardingFailure('Error al procesar la respuesta.'));
    }
  }

  OnboardingStatus _mapToEntity(Map<String, dynamic> data) {
    return OnboardingStatus(
      currentStep: data['currentStep'] as String,
      selectedRoute: data['selectedRoute'] as String?,
      status: data['status'] as String,
      updatedAt: DateTime.parse(data['updatedAt'] as String),
      userId: data['userId'] as String,
    );
  }

  OnboardingFailure _handleDioException(DioException e) {
    final response = e.response;
    if (response != null) {
      final apiError = ApiError.fromResponse(response);
      if (response.statusCode == 400) {
        return ValidationOnboardingFailure(
            apiError.detail ?? 'Petición inválida.');
      } else if (response.statusCode == 401) {
        return const UnauthenticatedOnboardingFailure();
      } else if (response.statusCode == 409) {
        return ConflictOnboardingFailure(
            apiError.detail ?? 'Conflicto de estado.');
      }
    }
    log('DioException no manejada o sin respuesta: message=${e.message}, type=${e.type}',
        name: 'ApiOnboardingRepo');
    return ServerOnboardingFailure(
        'Error de red: ${e.message ?? "Desconocido"} (${e.type.name})');
  }
}