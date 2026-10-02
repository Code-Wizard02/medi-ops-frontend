import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../application/use_cases/get_current_privacy_config.dart';
import 'privacy_config_state.dart';

class PrivacyConfigCubit extends Cubit<PrivacyConfigState> {
  PrivacyConfigCubit({
    required GetCurrentPrivacyConfig getCurrentPrivacyConfigUseCase,
  })  : _getCurrentPrivacyConfigUseCase = getCurrentPrivacyConfigUseCase,
        super(const PrivacyConfigInitial());

  final GetCurrentPrivacyConfig _getCurrentPrivacyConfigUseCase;

  Future<void> fetchCurrentConfig() async {
    emit(const PrivacyConfigLoading());

    final result = await _getCurrentPrivacyConfigUseCase(const NoParams());

    switch (result) {
      case Success(value: final config):
        emit(PrivacyConfigLoaded(config));
      case FailureResult(failure: final failure):
        emit(PrivacyConfigFailure(failure.message));
    }
  }
}
