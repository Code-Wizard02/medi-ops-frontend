import '../../../../core/errors/failure.dart';

sealed class InvitationFailure extends Failure {
  const InvitationFailure(super.message);
}

class ValidationInvitationFailure extends InvitationFailure {
  const ValidationInvitationFailure(super.message);
}

class UnauthenticatedInvitationFailure extends InvitationFailure {
  const UnauthenticatedInvitationFailure() : super('No autenticado.');
}

class NotFoundInvitationFailure extends InvitationFailure {
  const NotFoundInvitationFailure()
      : super('Invitación no encontrada o expirada.');
}

class ServerInvitationFailure extends InvitationFailure {
  const ServerInvitationFailure(super.message);
}

class ConflictInvitationFailure extends InvitationFailure {
  const ConflictInvitationFailure(super.message);
}