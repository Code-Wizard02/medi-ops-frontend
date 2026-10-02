import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../application/use_cases/create_independent_doctor.dart';
import '../application/use_cases/request_membership.dart';
import '../domain/repositories/doctor_repository.dart';
import '../infrastructure/repositories/api_doctor_repository.dart';
import '../presentation/cubits/doctors_cubit.dart';

void configureDoctorsDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<DoctorRepository>(
    () => ApiDoctorRepository(
      authenticatedClient: serviceLocator<Dio>(instanceName: 'authenticated'),
    ),
  );

  serviceLocator.registerLazySingleton(
    () => CreateIndependentDoctor(serviceLocator<DoctorRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => RequestMembership(serviceLocator<DoctorRepository>()),
  );

  serviceLocator.registerFactory(
    () => DoctorsCubit(
      createIndependentDoctorUseCase: serviceLocator<CreateIndependentDoctor>(),
      requestMembershipUseCase: serviceLocator<RequestMembership>(),
    ),
  );
}