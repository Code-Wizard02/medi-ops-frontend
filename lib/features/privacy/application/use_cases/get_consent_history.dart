import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/consent_record.dart';
import '../../domain/repositories/privacy_repository.dart';

class GetConsentHistory
    implements UseCase<AppResult<List<ConsentRecord>>, NoParams> {
  const GetConsentHistory(this._repository);

  final PrivacyRepository _repository;

  @override
  Future<AppResult<List<ConsentRecord>>> call(NoParams params) {
    return _repository.getConsentHistory();
  }
}