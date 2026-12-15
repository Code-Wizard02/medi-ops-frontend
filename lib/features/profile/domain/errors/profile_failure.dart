import '../../../../core/errors/failure.dart';

class ProfileFailure extends Failure {
  const ProfileFailure(super.message);
}

/// El perfil no se pudo pedir porque no hay conexión: la sesión guardada sigue siendo válida.
class ProfileOfflineFailure extends ProfileFailure {
  const ProfileOfflineFailure() : super('Sin conexión.');
}

/// El servidor falló (5xx) al pedir el perfil: tampoco es motivo para soltar la sesión.
class ProfileServerFailure extends ProfileFailure {
  const ProfileServerFailure() : super('El servidor no responde.');
}
