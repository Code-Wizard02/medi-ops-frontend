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
import '../../features/auth/infrastructure/repositories/api_password_repository.dart';
import '../../features/auth/presentation/cubits/auth_cubit.dart';
import '../../features/auth/presentation/cubits/change_password_cubit.dart';
import '../../features/auth/presentation/cubits/forgot_password_cubit.dart';
import '../../features/auth/presentation/cubits/reset_password_cubit.dart';
import '../cubits/settings_cubit.dart';

final GetIt serviceLocator = GetIt.instance;

Future<void> configureDependencies() async {
  configureRegisterDependencies(serviceLocator);
  if (serviceLocator.isRegistered<AuthRepository>()) return;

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

  serviceLocator.registerLazySingleton<AuthRepository>(
    () => ApiAuthRepository(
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
    ),
  );

  // Inyectar el interceptor en la instancia autenticada
  serviceLocator<Dio>(instanceName: 'authenticated').interceptors.add(
        serviceLocator<AuthInterceptor>(),
      );

  serviceLocator.registerFactory(
    () => AuthCubit(
      getCurrentSessionUseCase: serviceLocator<GetCurrentSession>(),
      signInUseCase: serviceLocator<SignIn>(),
      signOutUseCase: serviceLocator<SignOut>(),
      logoutStream: serviceLocator<StreamController<void>>(
              instanceName: 'logout_controller')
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