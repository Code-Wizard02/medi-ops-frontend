import '../../../../core/result/app_result.dart';
import '../entities/consent_record.dart';
import '../entities/privacy_config.dart';

abstract interface class PrivacyRepository {
  Future<AppResult<PrivacyConfig>> getCurrentPrivacyConfig();

  Future<AppResult<void>> acceptPrivacyConsent({
    required String version,
    required String mecanismo,
    String consentType = 'AVISO_PRIVACIDAD',
  });

  Future<AppResult<List<ConsentRecord>>> getConsentHistory();
}
