import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../infrastructure/administration_repository.dart';

void configureAdministrationDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<AdministrationRepository>(
    () => AdministrationRepository(
      serviceLocator<Dio>(instanceName: 'authenticated'),
    ),
  );
}
