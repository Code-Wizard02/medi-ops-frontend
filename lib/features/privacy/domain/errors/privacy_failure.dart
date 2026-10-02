import '../../../../core/errors/failure.dart';

abstract class PrivacyFailure extends Failure {
  const PrivacyFailure(super.message);
}

final class ServerPrivacyFailure extends PrivacyFailure {
  const ServerPrivacyFailure([super.message = 'Error interno del servidor.']);
}

final class UnauthenticatedPrivacyFailure extends PrivacyFailure {
  const UnauthenticatedPrivacyFailure() : super('No autenticado.');
}

final class ValidationPrivacyFailure extends PrivacyFailure {
  const ValidationPrivacyFailure(super.message);
}
