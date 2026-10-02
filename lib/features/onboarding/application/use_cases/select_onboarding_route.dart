import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/onboarding_status.dart';
import '../../domain/repositories/onboarding_repository.dart';

class SelectRouteParams {
  const SelectRouteParams({required this.route});
  final String route;
}

class SelectOnboardingRoute
    implements UseCase<AppResult<OnboardingStatus>, SelectRouteParams> {
  const SelectOnboardingRoute(this._repository);

  final OnboardingRepository _repository;

  @override
  Future<AppResult<OnboardingStatus>> call(SelectRouteParams params) {
    return _repository.selectOnboardingRoute(route: params.route);
  }
}