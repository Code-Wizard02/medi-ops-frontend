import 'dart:developer';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../application/use_cases/advance_onboarding_step.dart';
import '../../application/use_cases/get_onboarding_status.dart';
import '../../application/use_cases/select_onboarding_route.dart';
import 'onboarding_state.dart';

class OnboardingCubit extends Cubit<OnboardingState> {
  OnboardingCubit({
    required GetOnboardingStatus getOnboardingStatusUseCase,
    required SelectOnboardingRoute selectOnboardingRouteUseCase,
    required AdvanceOnboardingStep advanceOnboardingStepUseCase,
  })  : _getOnboardingStatusUseCase = getOnboardingStatusUseCase,
        _selectOnboardingRouteUseCase = selectOnboardingRouteUseCase,
        _advanceOnboardingStepUseCase = advanceOnboardingStepUseCase,
        super(const OnboardingInitial());

  final GetOnboardingStatus _getOnboardingStatusUseCase;
  final SelectOnboardingRoute _selectOnboardingRouteUseCase;
  final AdvanceOnboardingStep _advanceOnboardingStepUseCase;

  Future<void> fetchStatus() async {
    emit(const OnboardingLoading());

    final result = await _getOnboardingStatusUseCase(const NoParams());

    switch (result) {
      case Success(value: final status):
        log('Onboarding Fetch Success: currentStep=${status.currentStep}, status=${status.status}',
            name: 'OnboardingCubit');
        emit(OnboardingLoaded(status));
      case FailureResult(failure: final failure):
        log('Onboarding Fetch Failure: ${failure.message}',
            name: 'OnboardingCubit', error: failure.message);
        emit(OnboardingFailureState(failure.message));
    }
  }

  Future<void> selectRoute(String route) async {
    emit(const OnboardingLoading());

    final result = await _selectOnboardingRouteUseCase(
      SelectRouteParams(route: route),
    );

    switch (result) {
      case Success(value: final status):
        log('Onboarding SelectRoute Success: currentStep=${status.currentStep}',
            name: 'OnboardingCubit');
        emit(OnboardingRouteActionSuccess(status));
      case FailureResult(failure: final failure):
        log('Onboarding SelectRoute Failure: ${failure.message}',
            name: 'OnboardingCubit', error: failure.message);
        emit(OnboardingFailureState(failure.message));
    }
  }

  Future<void> advanceStep({
    required String expectedStep,
    required String nextStep,
    String? route,
  }) async {
    emit(const OnboardingLoading());

    final result = await _advanceOnboardingStepUseCase(
      AdvanceStepParams(
        expectedStep: expectedStep,
        nextStep: nextStep,
        route: route,
      ),
    );

    switch (result) {
      case Success(value: final status):
        log('Onboarding AdvanceStep Success: currentStep=${status.currentStep}',
            name: 'OnboardingCubit');
        emit(OnboardingLoaded(status));
      case FailureResult(failure: final failure):
        log('Onboarding AdvanceStep Failure: ${failure.message}',
            name: 'OnboardingCubit', error: failure.message);
        emit(OnboardingFailureState(failure.message));
    }
  }

  Future<void> completeRouteAction() async {
    final firstAdvanceResult = await _advanceOnboardingStepUseCase(
      const AdvanceStepParams(
        expectedStep: 'ROUTE_SELECTED',
        nextStep: 'PROFILE_COMPLETED',
      ),
    );

    switch (firstAdvanceResult) {
      case Success():
        final finalAdvanceResult = await _advanceOnboardingStepUseCase(
          const AdvanceStepParams(
            expectedStep: 'PROFILE_COMPLETED',
            nextStep: 'COMPLETED',
          ),
        );

        switch (finalAdvanceResult) {
          case Success(value: final status):
            log('Onboarding completeRouteAction Success: currentStep=${status.currentStep}',
                name: 'OnboardingCubit');
            emit(OnboardingLoaded(status));
          case FailureResult(failure: final failure):
            log('Onboarding completeRouteAction Failure: ${failure.message}',
                name: 'OnboardingCubit', error: failure.message);
            emit(OnboardingFailureState(failure.message));
        }
      case FailureResult(failure: final failure):
        log('Onboarding completeRouteAction First Advance Failure: ${failure.message}',
            name: 'OnboardingCubit', error: failure.message);
        emit(OnboardingFailureState(failure.message));
    }
  }
}