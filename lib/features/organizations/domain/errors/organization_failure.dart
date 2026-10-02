import '../../../../core/errors/failure.dart';

sealed class OrganizationFailure extends Failure {
  const OrganizationFailure(super.message);
}

class ValidationOrganizationFailure extends OrganizationFailure {
  const ValidationOrganizationFailure(super.message);
}

class UnauthenticatedOrganizationFailure extends OrganizationFailure {
  const UnauthenticatedOrganizationFailure() : super('No autenticado.');
}

class ServerOrganizationFailure extends OrganizationFailure {
  const ServerOrganizationFailure(super.message);
}

class ConflictOrganizationFailure extends OrganizationFailure {
  const ConflictOrganizationFailure(super.message);
}

class NotFoundOrganizationFailure extends OrganizationFailure {
  const NotFoundOrganizationFailure() : super('Organización no encontrada.');
}