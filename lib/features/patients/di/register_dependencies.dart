import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../infrastructure/directory_repository.dart';
import '../infrastructure/patients_repository.dart';
import '../presentation/cubits/patient_record_cubit.dart';
import '../presentation/cubits/patients_list_cubit.dart';

void configurePatientsDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<PatientsRepository>(
    () => PatientsRepository(serviceLocator<Dio>(instanceName: 'authenticated')),
  );
  serviceLocator.registerLazySingleton<DirectoryRepository>(
    () => DirectoryRepository(serviceLocator<Dio>(instanceName: 'authenticated')),
  );
  serviceLocator.registerFactory(() => PatientsListCubit(serviceLocator<PatientsRepository>()));
  serviceLocator.registerFactory(() => PatientRecordCubit(serviceLocator<PatientsRepository>()));
}
