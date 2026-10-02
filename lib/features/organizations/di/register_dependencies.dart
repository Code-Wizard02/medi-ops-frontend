import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../application/use_cases/create_organization.dart';
import '../application/use_cases/get_active_organization_id.dart';
import '../application/use_cases/get_organization.dart';
import '../application/use_cases/set_active_organization.dart';
import '../domain/repositories/organization_repository.dart';
import '../infrastructure/repositories/api_organization_repository.dart';
import '../presentation/cubits/organizations_cubit.dart';

void configureOrganizationsDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<OrganizationRepository>(
    () => ApiOrganizationRepository(
      authenticatedClient: serviceLocator<Dio>(instanceName: 'authenticated'),
    ),
  );

  serviceLocator.registerLazySingleton(
    () => CreateOrganization(serviceLocator<OrganizationRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => GetActiveOrganizationId(serviceLocator<OrganizationRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => SetActiveOrganization(serviceLocator<OrganizationRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => GetOrganization(serviceLocator<OrganizationRepository>()),
  );

  serviceLocator.registerFactory(
    () => OrganizationsCubit(
      createOrganizationUseCase: serviceLocator<CreateOrganization>(),
      getActiveOrganizationIdUseCase: serviceLocator<GetActiveOrganizationId>(),
      setActiveOrganizationUseCase: serviceLocator<SetActiveOrganization>(),
      getOrganizationUseCase: serviceLocator<GetOrganization>(),
    ),
  );
}