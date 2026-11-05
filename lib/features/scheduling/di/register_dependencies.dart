import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../infrastructure/scheduling_repository.dart';

void configureSchedulingDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<SchedulingRepository>(
    () => SchedulingRepository(serviceLocator<Dio>(instanceName: 'authenticated')),
  );
}
