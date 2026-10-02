import '../../../../core/result/app_result.dart';
import '../entities/onboarding_status.dart';

abstract interface class OnboardingRepository {
  Future<AppResult<OnboardingStatus>> getOnboardingStatus();

  Future<AppResult<OnboardingStatus>> selectOnboardingRoute({
    required String route,
  });

  Future<AppResult<OnboardingStatus>> advanceOnboardingStep({
    required String expectedStep,
    required String nextStep,
    String? route,
  });
}