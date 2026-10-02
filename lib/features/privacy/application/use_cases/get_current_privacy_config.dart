import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/privacy_config.dart';
import '../../domain/repositories/privacy_repository.dart';

class GetCurrentPrivacyConfig
    implements UseCase<AppResult<PrivacyConfig>, NoParams> {
  const GetCurrentPrivacyConfig(this._repository);

  final PrivacyRepository _repository;

  @override
  Future<AppResult<PrivacyConfig>> call(NoParams params) {
    return _repository.getCurrentPrivacyConfig();
  }
}