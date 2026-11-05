import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../infrastructure/clinical_repository.dart';

void configureClinicalDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<ClinicalRepository>(
    () => ClinicalRepository(serviceLocator<Dio>(instanceName: 'authenticated')),
  );
}
