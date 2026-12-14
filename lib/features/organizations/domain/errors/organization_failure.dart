import '../../../../core/errors/failure.dart';

sealed class OrganizationFailure extends Failure {
  const OrganizationFailure(super.message, {this.code});

  /// Código del servidor (p. ej. CEDULA_YA_REGISTRADA) para poner el error en su campo.
  final String? code;
}

class ValidationOrganizationFailure extends OrganizationFailure {
  const ValidationOrganizationFailure(super.message, {super.code});
}

class UnauthenticatedOrganizationFailure extends OrganizationFailure {
  const UnauthenticatedOrganizationFailure() : super('No autenticado.');
}

class ServerOrganizationFailure extends OrganizationFailure {
  const ServerOrganizationFailure(super.message);
}

class ConflictOrganizationFailure extends OrganizationFailure {
  const ConflictOrganizationFailure(super.message, {super.code});
}

class NotFoundOrganizationFailure extends OrganizationFailure {
  const NotFoundOrganizationFailure() : super('Organización no encontrada.');
}
