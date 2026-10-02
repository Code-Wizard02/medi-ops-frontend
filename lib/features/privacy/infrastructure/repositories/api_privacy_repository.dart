import 'package:dio/dio.dart';

import '../../../../core/result/app_result.dart';
import '../../domain/entities/consent_record.dart';
import '../../domain/entities/privacy_config.dart';
import '../../domain/errors/privacy_failure.dart';
import '../../domain/repositories/privacy_repository.dart';
import '../../../../core/errors/api_error.dart';

class ApiPrivacyRepository implements PrivacyRepository {
  ApiPrivacyRepository({
    required Dio publicClient,
    required Dio authenticatedClient,
  })  : _publicClient = publicClient,
        _authenticatedClient = authenticatedClient;

  final Dio _publicClient;
  final Dio _authenticatedClient;

  @override
  Future<AppResult<PrivacyConfig>> getCurrentPrivacyConfig() async {
    try {
      final response =
          await _publicClient.get<Map<String, dynamic>>('privacy/current');

      final data = response.data;
      if (data == null) {
        return const FailureResult(
            ServerPrivacyFailure('Respuesta nula del servidor.'));
      }

      final config = PrivacyConfig(
        version: data['version'] as String,
        vigenteDesde: DateTime.parse(
            (data['vigenteDesde'] ?? data['effectiveFrom']) as String),
        exigeRenovacion:
            (data['exigeRenovacion'] ?? data['requiresRenewal']) as bool,
        titulo: (data['titulo'] ?? data['title']) as String,
        urlDocumento: (data['urlDocumento'] ?? data['documentUrl']) as String?,
        contenidoMarkdown:
            (data['contenidoMarkdown'] ?? data['markdownContent']) as String?,
      );

      return Success(config);
    } on DioException catch (e) {
      if (e.response?.statusCode == 500) {
        return const FailureResult(ServerPrivacyFailure());
      }
      return FailureResult(ServerPrivacyFailure('Error de red: ${e.message}'));
    } catch (e) {
      return const FailureResult(
          ServerPrivacyFailure('Error al procesar la respuesta.'));
    }
  }

  @override
  Future<AppResult<void>> acceptPrivacyConsent({
    required String version,
    required String mecanismo,
    String consentType = 'AVISO_PRIVACIDAD',
  }) async {
    try {
      await _authenticatedClient.post<Map<String, dynamic>>(
        'privacy/accept',
        data: {
          'version': version,
        },
      );

      return const Success(null);
    } on DioException catch (e) {
      final response = e.response;
      if (response != null) {
        final apiError = ApiError.fromResponse(response);
        if (response.statusCode == 400) {
          return FailureResult(ValidationPrivacyFailure(
              apiError.detail ?? 'Datos de consentimiento inválidos.'));
        } else if (response.statusCode == 401) {
          return const FailureResult(UnauthenticatedPrivacyFailure());
        }
      }
      return FailureResult(ServerPrivacyFailure('Error de red: ${e.message}'));
    } catch (e) {
      return const FailureResult(ServerPrivacyFailure('Error desconocido.'));
    }
  }

  @override
  Future<AppResult<List<ConsentRecord>>> getConsentHistory() async {
    try {
      // Endpoint autenticado
      final response = await _authenticatedClient
          .get<Map<String, dynamic>>('privacy/consents');

      final data = response.data;
      if (data == null || data['consents'] == null) {
        return const Success([]);
      }

      final List<dynamic> consentsData = data['consents'] as List<dynamic>;
      final consents = consentsData.map((dynamic item) {
        final map = item as Map<String, dynamic>;
        return ConsentRecord(
          consentType: map['consentType'] as String,
          version: map['version'] as String,
          acceptedAt: DateTime.parse(map['acceptedAt'] as String),
          ipAddress: map['ipAddress'] as String?,
          mecanismo: (map['mecanismo'] ?? map['mechanism']) as String,
        );
      }).toList();

      return Success(consents);
    } on DioException catch (e) {
      final response = e.response;
      if (response != null && response.statusCode == 401) {
        return const FailureResult(UnauthenticatedPrivacyFailure());
      }
      return FailureResult(ServerPrivacyFailure('Error de red: ${e.message}'));
    } catch (e) {
      return const FailureResult(
          ServerPrivacyFailure('Error al procesar la respuesta.'));
    }
  }
}
