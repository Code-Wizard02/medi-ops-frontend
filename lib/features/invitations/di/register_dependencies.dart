import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../application/use_cases/accept_invitation.dart';
import '../application/use_cases/create_invitation.dart';
import '../application/use_cases/get_invitation_details.dart';
import '../application/use_cases/get_my_invitations.dart';
import '../domain/repositories/invitation_repository.dart';
import '../infrastructure/repositories/api_invitation_repository.dart';
import '../presentation/cubits/create_invitation_cubit.dart';
import '../presentation/cubits/invitations_cubit.dart';

void configureInvitationsDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<InvitationRepository>(
    () => ApiInvitationRepository(
      authenticatedClient: serviceLocator<Dio>(instanceName: 'authenticated'),
      publicClient: serviceLocator<Dio>(instanceName: 'public'),
    ),
  );

  serviceLocator.registerLazySingleton(
    () => GetInvitationDetails(serviceLocator<InvitationRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => GetMyInvitations(serviceLocator<InvitationRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => AcceptInvitation(serviceLocator<InvitationRepository>()),
  );

  serviceLocator.registerLazySingleton(
    () => CreateInvitation(serviceLocator<InvitationRepository>()),
  );

  serviceLocator.registerFactory(
    () => InvitationsCubit(
      getInvitationDetailsUseCase: serviceLocator<GetInvitationDetails>(),
      getMyInvitationsUseCase: serviceLocator<GetMyInvitations>(),
      acceptInvitationUseCase: serviceLocator<AcceptInvitation>(),
    ),
  );

  serviceLocator.registerFactory(
    () => CreateInvitationCubit(serviceLocator<CreateInvitation>()),
  );
}