import '../../../../core/errors/failure.dart';

class ProfileFailure extends Failure {
  const ProfileFailure(super.message);
}

/// El perfil no se pudo pedir porque no hay conexión: la sesión guardada sigue siendo válida.
class ProfileOfflineFailure extends ProfileFailure {
  const ProfileOfflineFailure() : super('Sin conexión.');
}
