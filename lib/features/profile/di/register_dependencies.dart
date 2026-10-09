import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../application/use_cases/get_my_profile.dart';
import '../domain/repositories/profile_repository.dart';
import '../infrastructure/datasources/profile_remote_datasource.dart';
import '../infrastructure/repositories/api_profile_repository.dart';

void configureProfileDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<ProfileRemoteDataSource>(
    () => ApiProfileRemoteDataSource(
      serviceLocator<Dio>(instanceName: 'authenticated'),
    ),
  );

  serviceLocator.registerLazySingleton<ProfileRepository>(
    () => ApiProfileRepository(
      serviceLocator<ProfileRemoteDataSource>(),
    ),
  );

  serviceLocator.registerLazySingleton(
    () => GetMyProfile(
      serviceLocator<ProfileRepository>(),
    ),
  );
}