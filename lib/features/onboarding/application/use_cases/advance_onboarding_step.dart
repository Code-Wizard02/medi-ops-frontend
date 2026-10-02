import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/onboarding_status.dart';
import '../../domain/repositories/onboarding_repository.dart';

class AdvanceStepParams {
  const AdvanceStepParams({
    required this.expectedStep,
    required this.nextStep,
    this.route,
  });

  final String expectedStep;
  final String nextStep;
  final String? route;
}

class AdvanceOnboardingStep
    implements UseCase<AppResult<OnboardingStatus>, AdvanceStepParams> {
  const AdvanceOnboardingStep(this._repository);

  final OnboardingRepository _repository;

  @override
  Future<AppResult<OnboardingStatus>> call(AdvanceStepParams params) {
    return _repository.advanceOnboardingStep(
      expectedStep: params.expectedStep,
      nextStep: params.nextStep,
      route: params.route,
    );
  }
}