import 'package:get_it/get_it.dart';

import '../presentation/cubits/home_cubit.dart';

void configureHomeDependencies(GetIt serviceLocator) {
  if (!serviceLocator.isRegistered<HomeCubit>()) {
    serviceLocator.registerFactory(() => HomeCubit());
  }
}