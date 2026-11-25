import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../infrastructure/payments_repository.dart';

void configurePaymentsDependencies(GetIt serviceLocator) {
  serviceLocator.registerLazySingleton<PaymentsRepository>(
    () => PaymentsRepository(
      serviceLocator<Dio>(instanceName: 'authenticated'),
    ),
  );
}
