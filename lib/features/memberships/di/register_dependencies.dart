import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../domain/repositories/memberships_repository.dart';
import '../infrastructure/datasources/memberships_remote_datasource.dart';
import '../infrastructure/repositories/api_memberships_repository.dart';
import '../presentation/cubits/members_cubit.dart';
import '../presentation/cubits/membership_requests_cubit.dart';

void configureMembershipsDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<MembershipsRemoteDataSource>(
    () => ApiMembershipsRemoteDataSource(
      serviceLocator<Dio>(instanceName: 'authenticated'),
    ),
  );

  serviceLocator.registerLazySingleton<MembershipsRepository>(
    () => ApiMembershipsRepository(
      serviceLocator<MembershipsRemoteDataSource>(),
    ),
  );

  serviceLocator.registerFactory(
    () => MembersCubit(serviceLocator<MembershipsRepository>()),
  );

  serviceLocator.registerFactory(
    () => MembershipRequestsCubit(serviceLocator<MembershipsRepository>()),
  );
}