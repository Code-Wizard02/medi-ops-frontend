import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/onboarding_status.dart';
import '../../domain/repositories/onboarding_repository.dart';

class GetOnboardingStatus
    implements UseCase<AppResult<OnboardingStatus>, NoParams> {
  const GetOnboardingStatus(this._repository);

  final OnboardingRepository _repository;

  @override
  Future<AppResult<OnboardingStatus>> call(NoParams params) {
    return _repository.getOnboardingStatus();
  }
}