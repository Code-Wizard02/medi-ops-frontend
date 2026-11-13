import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../infrastructure/prescriptions_repository.dart';

void configurePrescriptionsDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<PrescriptionsRepository>(
    () => PrescriptionsRepository(
      serviceLocator<Dio>(instanceName: 'authenticated'),
      serviceLocator<Dio>(instanceName: 'public'),
    ),
  );
}
