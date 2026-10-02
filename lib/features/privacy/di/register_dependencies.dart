import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../application/use_cases/accept_privacy_consent.dart';
import '../application/use_cases/get_consent_history.dart';
import '../application/use_cases/get_current_privacy_config.dart';
import '../domain/repositories/privacy_repository.dart';
import '../infrastructure/repositories/api_privacy_repository.dart';
import '../presentation/cubits/privacy_config_cubit.dart';
import '../presentation/cubits/privacy_consent_cubit.dart';

void configurePrivacyDependencies(GetIt serviceLocator) {
  if (serviceLocator.isRegistered<PrivacyRepository>()) return;

  serviceLocator.registerLazySingleton<PrivacyRepository>(
    () => ApiPrivacyRepository(
      publicClient: serviceLocator<Dio>(instanceName: 'public'),
      authenticatedClient: serviceLocator<Dio>(instanceName: 'authenticated'),
    ),
  );

  serviceLocator.registerLazySingleton(
    () => GetCurrentPrivacyConfig(serviceLocator<PrivacyRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => AcceptPrivacyConsent(serviceLocator<PrivacyRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => GetConsentHistory(serviceLocator<PrivacyRepository>()),
  );

  serviceLocator.registerFactory(
    () => PrivacyConfigCubit(
      getCurrentPrivacyConfigUseCase: serviceLocator<GetCurrentPrivacyConfig>(),
    ),
  );

  serviceLocator.registerFactory(
    () => PrivacyConsentCubit(
      acceptPrivacyConsentUseCase: serviceLocator<AcceptPrivacyConsent>(),
      getConsentHistoryUseCase: serviceLocator<GetConsentHistory>(),
    ),
  );
}
