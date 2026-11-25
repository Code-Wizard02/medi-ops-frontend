import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../infrastructure/notifications_repository.dart';

void configureNotificationsDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<NotificationsRepository>(
    () => NotificationsRepository(
      serviceLocator<Dio>(instanceName: 'authenticated'),
    ),
  );
}
