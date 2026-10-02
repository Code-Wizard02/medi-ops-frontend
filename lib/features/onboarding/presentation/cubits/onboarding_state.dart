import 'package:equatable/equatable.dart';

import '../../domain/entities/onboarding_status.dart';

abstract class OnboardingState extends Equatable {
  const OnboardingState();

  @override
  List<Object> get props => [];
}

class OnboardingInitial extends OnboardingState {
  const OnboardingInitial();
}

class OnboardingLoading extends OnboardingState {
  const OnboardingLoading();
}

class OnboardingLoaded extends OnboardingState {
  const OnboardingLoaded(this.status);

  final OnboardingStatus status;

  @override
  List<Object> get props => [status];
}

class OnboardingRouteActionSuccess extends OnboardingState {
  const OnboardingRouteActionSuccess(this.status);

  final OnboardingStatus status;

  @override
  List<Object> get props => [status];
}

class OnboardingFailureState extends OnboardingState {
  const OnboardingFailureState(this.message);

  final String message;

  @override
  List<Object> get props => [message];
}