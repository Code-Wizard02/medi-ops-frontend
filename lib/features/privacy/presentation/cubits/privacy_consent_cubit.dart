import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../application/use_cases/accept_privacy_consent.dart';
import '../../application/use_cases/get_consent_history.dart';
import 'privacy_consent_state.dart';

class PrivacyConsentCubit extends Cubit<PrivacyConsentState> {
  PrivacyConsentCubit({
    required AcceptPrivacyConsent acceptPrivacyConsentUseCase,
    required GetConsentHistory getConsentHistoryUseCase,
  })  : _acceptPrivacyConsentUseCase = acceptPrivacyConsentUseCase,
        _getConsentHistoryUseCase = getConsentHistoryUseCase,
        super(const PrivacyConsentInitial());

  final AcceptPrivacyConsent _acceptPrivacyConsentUseCase;
  final GetConsentHistory _getConsentHistoryUseCase;

  Future<void> acceptConsent({
    required String version,
    required String mecanismo,
    String consentType = 'AVISO_PRIVACIDAD',
  }) async {
    emit(const PrivacyConsentLoading());

    final result = await _acceptPrivacyConsentUseCase(
      AcceptPrivacyConsentParams(
        version: version,
        mecanismo: mecanismo,
        consentType: consentType,
      ),
    );

    switch (result) {
      case Success<void>():
        emit(const PrivacyConsentAccepted());
      case FailureResult<void>(failure: final failure):
        emit(PrivacyConsentFailure(failure.message));
    }
  }

  Future<void> loadConsentHistory() async {
    emit(const PrivacyConsentLoading());

    final result = await _getConsentHistoryUseCase(const NoParams());

    switch (result) {
      case Success(value: final consents):
        emit(PrivacyConsentHistoryLoaded(consents));
      case FailureResult(failure: final failure):
        emit(PrivacyConsentFailure(failure.message));
    }
  }
}
