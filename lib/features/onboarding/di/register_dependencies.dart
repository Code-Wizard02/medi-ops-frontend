import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../application/use_cases/advance_onboarding_step.dart';
import '../application/use_cases/get_onboarding_status.dart';
import '../application/use_cases/select_onboarding_route.dart';
import '../domain/repositories/onboarding_repository.dart';
import '../infrastructure/repositories/api_onboarding_repository.dart';
import '../presentation/cubits/onboarding_cubit.dart';

void configureOnboardingDependencies(GetIt serviceLocator) {
  if (serviceLocator.isRegistered<OnboardingRepository>()) return;

  serviceLocator.registerLazySingleton<OnboardingRepository>(
    () => ApiOnboardingRepository(
      authenticatedClient: serviceLocator<Dio>(instanceName: 'authenticated'),
    ),
  );

  serviceLocator.registerLazySingleton(
    () => GetOnboardingStatus(serviceLocator<OnboardingRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => SelectOnboardingRoute(serviceLocator<OnboardingRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => AdvanceOnboardingStep(serviceLocator<OnboardingRepository>()),
  );

  // OnboardingCubit a nivel global o factory dependiendo de la necesidad.
  // Es usual factory para pantallas, pero como orquestador podría ser LazySingleton.
  // Por convención actual usaremos factory, y se proveerá arriba en el árbol si es necesario.
  serviceLocator.registerFactory(
    () => OnboardingCubit(
      getOnboardingStatusUseCase: serviceLocator<GetOnboardingStatus>(),
      selectOnboardingRouteUseCase: serviceLocator<SelectOnboardingRoute>(),
      advanceOnboardingStepUseCase: serviceLocator<AdvanceOnboardingStep>(),
    ),
  );
}
