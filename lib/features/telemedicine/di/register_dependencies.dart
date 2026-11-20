import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../infrastructure/telemedicine_repository.dart';

void configureTelemedicineDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<TelemedicineRepository>(
    () => TelemedicineRepository(serviceLocator<Dio>(instanceName: 'authenticated')),
  );
}
