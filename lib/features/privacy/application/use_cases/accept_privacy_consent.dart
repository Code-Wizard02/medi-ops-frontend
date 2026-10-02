import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/repositories/privacy_repository.dart';

class AcceptPrivacyConsentParams {
  const AcceptPrivacyConsentParams({
    required this.version,
    required this.mecanismo,
    this.consentType = 'AVISO_PRIVACIDAD',
  });

  final String version;
  final String mecanismo;
  final String consentType;
}

class AcceptPrivacyConsent
    implements UseCase<AppResult<void>, AcceptPrivacyConsentParams> {
  const AcceptPrivacyConsent(this._repository);

  final PrivacyRepository _repository;

  @override
  Future<AppResult<void>> call(AcceptPrivacyConsentParams params) {
    return _repository.acceptPrivacyConsent(
      version: params.version,
      mecanismo: params.mecanismo,
      consentType: params.consentType,
    );
  }
}