import '../../../../core/errors/failure.dart';

sealed class DoctorFailure extends Failure {
  const DoctorFailure(super.message);
}

class ValidationDoctorFailure extends DoctorFailure {
  const ValidationDoctorFailure(super.message);
}

class UnauthenticatedDoctorFailure extends DoctorFailure {
  const UnauthenticatedDoctorFailure() : super('No autenticado.');
}

class ServerDoctorFailure extends DoctorFailure {
  const ServerDoctorFailure(super.message);
}

class ConflictDoctorFailure extends DoctorFailure {
  const ConflictDoctorFailure(super.message);
}