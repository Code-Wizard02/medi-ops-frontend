import 'dart:async';

import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/auth_interceptor.dart';
import '../../features/auth/application/use_cases/change_password.dart';
import '../../features/auth/application/use_cases/forgot_password.dart';
import '../../features/auth/application/use_cases/get_current_session.dart';
import '../../features/auth/application/use_cases/refresh_session.dart';
import '../../features/auth/application/use_cases/reset_password.dart';
import '../../features/auth/application/use_cases/sign_in.dart';
import '../../features/auth/application/use_cases/sign_out.dart';
import '../../features/auth/di/register_dependencies.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/domain/repositories/password_repository.dart';
import '../../features/auth/infrastructure/datasources/secure_token_storage.dart';
import '../../features/auth/infrastructure/repositories/api_auth_repository.dart';
import '../../features/auth/infrastructure/repositories/mfa_repository.dart';
import '../../features/auth/infrastructure/federated/google_sign_in_service.dart';
import '../../features/auth/infrastructure/repositories/api_password_repository.dart';
import '../../features/auth/presentation/cubits/auth_cubit.dart';
import '../../features/auth/presentation/cubits/change_password_cubit.dart';
import '../../features/auth/presentation/cubits/forgot_password_cubit.dart';
import '../../features/auth/presentation/cubits/reset_password_cubit.dart';
import '../../features/clinical/di/register_dependencies.dart';
import '../../features/scheduling/di/register_dependencies.dart';
import '../../features/prescriptions/di/register_dependencies.dart';
import '../../features/panic/di/register_dependencies.dart';
import '../../features/telemedicine/di/register_dependencies.dart';
import '../../features/administration/di/register_dependencies.dart';
import '../../features/notifications/di/register_dependencies.dart';
import '../../features/payments/di/register_dependencies.dart';
import '../../features/doctors/di/register_dependencies.dart';
import '../../features/home/di/register_dependencies.dart';
import '../../features/invitations/di/register_dependencies.dart';
import '../../features/memberships/di/register_dependencies.dart';
import '../../features/onboarding/di/register_dependencies.dart';
import '../../features/organizations/di/register_dependencies.dart';
import '../../features/patients/di/register_dependencies.dart';
import '../../features/privacy/di/register_dependencies.dart';
import '../../features/profile/application/use_cases/get_my_profile.dart';
import '../../features/profile/di/register_dependencies.dart';
import '../cubits/settings_cubit.dart';

final GetIt serviceLocator = GetIt.instance;

Future<void> configureDependencies() async {
  configureAuthDependencies(serviceLocator);
  configureDoctorsDependencies(serviceLocator);
  configureHomeDependencies(serviceLocator);
  configureInvitationsDependencies(serviceLocator);
  configureOnboardingDependencies(serviceLocator);
  configurePrivacyDependencies(serviceLocator);
  configureOrganizationsDependencies(serviceLocator);
  configureProfileDependencies(serviceLocator);
  configureMembershipsDependencies(serviceLocator);
  configurePatientsDependencies(serviceLocator);
  configureClinicalDependencies(serviceLocator);
  configureSchedulingDependencies(serviceLocator);
  configurePrescriptionsDependencies(serviceLocator);
  configurePanicDependencies(serviceLocator);
  configureTelemedicineDependencies(serviceLocator);
  configureAdministrationDependencies(serviceLocator);
  configureNotificationsDependencies(serviceLocator);
  configurePaymentsDependencies(serviceLocator);

  final prefs = await SharedPreferences.getInstance();
  serviceLocator.registerLazySingleton<SharedPreferences>(() => prefs);
  serviceLocator.registerLazySingleton<SettingsCubit>(
    () => SettingsCubit(serviceLocator<SharedPreferences>()),
  );

  serviceLocator.registerLazySingleton<SecureTokenStorage>(
    () => SecureTokenStorage(),
  );

  final logoutController = StreamController<void>.broadcast();
  serviceLocator.registerLazySingleton<StreamController<void>>(
    () => logoutController,
    instanceName: 'logout_controller',
  );

  final privacyPendingController = StreamController<void>.broadcast();
  serviceLocator.registerLazySingleton<StreamController<void>>(
    () => privacyPendingController,
    instanceName: 'privacy_pending_controller',
  );

  final onboardingPendingController = StreamController<void>.broadcast();
  serviceLocator.registerLazySingleton<StreamController<void>>(
    () => onboardingPendingController,
    instanceName: 'onboarding_pending_controller',
  );

  final mfaRequiredController = StreamController<void>.broadcast();
  serviceLocator.registerLazySingleton<StreamController<void>>(
    () => mfaRequiredController,
    instanceName: 'mfa_required_controller',
  );

  serviceLocator.registerLazySingleton<AuthRepository>(
    () => ApiAuthRepository(
      client: serviceLocator<Dio>(instanceName: 'public'),
      storage: serviceLocator<SecureTokenStorage>(),
    ),
  );

  serviceLocator.registerLazySingleton<MfaRepository>(
    () => MfaRepository(
      authenticatedClient: serviceLocator<Dio>(instanceName: 'authenticated'),
      publicClient: serviceLocator<Dio>(instanceName: 'public'),
      storage: serviceLocator<SecureTokenStorage>(),
    ),
  );

  serviceLocator.registerLazySingleton(
    () => GoogleSignInService(
      client: serviceLocator<Dio>(instanceName: 'public'),
      storage: serviceLocator<SecureTokenStorage>(),
    ),
  );

  serviceLocator.registerLazySingleton<PasswordRepository>(
    () => ApiPasswordRepository(
      publicClient: serviceLocator<Dio>(instanceName: 'public'),
      authenticatedClient: serviceLocator<Dio>(instanceName: 'authenticated'),
    ),
  );

  serviceLocator.registerLazySingleton(
    () => RefreshSession(serviceLocator<AuthRepository>()),
  );
  serviceLocator.registerLazySingleton(
    () => ForgotPassword(serviceLocator<PasswordRepository>()),
  );
  serviceLocator.registerLazySingleton(
    () => ResetPassword(serviceLocator<PasswordRepository>()),
  );
  serviceLocator.registerLazySingleton(
    () => ChangePassword(serviceLocator<PasswordRepository>()),
  );
  serviceLocator.registerLazySingleton(
    () => GetCurrentSession(serviceLocator<AuthRepository>()),
  );
  serviceLocator.registerLazySingleton(
    () => SignIn(serviceLocator<AuthRepository>()),
  );
  serviceLocator.registerLazySingleton(
    () => SignOut(serviceLocator<AuthRepository>()),
  );

  serviceLocator.registerLazySingleton<AuthInterceptor>(
    () => AuthInterceptor(
      storage: serviceLocator<SecureTokenStorage>(),
      refreshSessionUseCase: serviceLocator<RefreshSession>(),
      publicDio: serviceLocator<Dio>(instanceName: 'public'),
      logoutController: serviceLocator<StreamController<void>>(
          instanceName: 'logout_controller'),
      privacyPendingController: serviceLocator<StreamController<void>>(
          instanceName: 'privacy_pending_controller'),
      onboardingPendingController: serviceLocator<StreamController<void>>(
          instanceName: 'onboarding_pending_controller'),
      mfaRequiredController: serviceLocator<StreamController<void>>(
          instanceName: 'mfa_required_controller'),
    ),
  );

  serviceLocator<Dio>(instanceName: 'authenticated').interceptors.add(
        serviceLocator<AuthInterceptor>(),
      );

  serviceLocator.registerLazySingleton(
    () => AuthCubit(
      getCurrentSessionUseCase: serviceLocator<GetCurrentSession>(),
      signInUseCase: serviceLocator<SignIn>(),
      signOutUseCase: serviceLocator<SignOut>(),
      getMyProfileUseCase: serviceLocator<GetMyProfile>(),
      mfaRepository: serviceLocator<MfaRepository>(),
      logoutStream: serviceLocator<StreamController<void>>(
              instanceName: 'logout_controller')
          .stream,
      privacyPendingStream: serviceLocator<StreamController<void>>(
              instanceName: 'privacy_pending_controller')
          .stream,
      onboardingPendingStream: serviceLocator<StreamController<void>>(
              instanceName: 'onboarding_pending_controller')
          .stream,
    ),
  );

  serviceLocator.registerFactory(
    () => ChangePasswordCubit(
      changePasswordUseCase: serviceLocator<ChangePassword>(),
    ),
  );

  serviceLocator.registerFactory(
    () => ForgotPasswordCubit(
      forgotPasswordUseCase: serviceLocator<ForgotPassword>(),
    ),
  );

  serviceLocator.registerFactory(
    () => ResetPasswordCubit(
      resetPasswordUseCase: serviceLocator<ResetPassword>(),
    ),
  );
}