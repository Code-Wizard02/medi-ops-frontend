import '../../../../core/errors/failure.dart';

abstract class OnboardingFailure extends Failure {
  const OnboardingFailure(super.message);
}

final class ServerOnboardingFailure extends OnboardingFailure {
  const ServerOnboardingFailure(
      [super.message = 'Error interno del servidor.']);
}

final class UnauthenticatedOnboardingFailure extends OnboardingFailure {
  const UnauthenticatedOnboardingFailure() : super('No autenticado.');
}

final class ValidationOnboardingFailure extends OnboardingFailure {
  const ValidationOnboardingFailure(super.message);
}

final class ConflictOnboardingFailure extends OnboardingFailure {
  const ConflictOnboardingFailure(super.message);
}