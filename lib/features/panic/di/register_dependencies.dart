import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../infrastructure/panic_repository.dart';

void configurePanicDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<PanicRepository>(
    () => PanicRepository(serviceLocator<Dio>(instanceName: 'authenticated')),
  );
}
