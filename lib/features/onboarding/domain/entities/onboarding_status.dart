import 'package:equatable/equatable.dart';

class OnboardingSteps {
  static const String started = 'STARTED';
  static const String privacyAccepted = 'PRIVACY_ACCEPTED';
  static const String routeSelected = 'ROUTE_SELECTED';
  static const String profileCompleted = 'PROFILE_COMPLETED';
  static const String completed = 'COMPLETED';
}

class OnboardingStatus extends Equatable {
  const OnboardingStatus({
    required this.currentStep,
    this.selectedRoute,
    required this.status,
    required this.updatedAt,
    required this.userId,
  });

  final String currentStep;
  final String? selectedRoute;
  final String status;
  final DateTime updatedAt;
  final String userId;

  @override
  List<Object?> get props => [
        currentStep,
        selectedRoute,
        status,
        updatedAt,
        userId,
      ];
}