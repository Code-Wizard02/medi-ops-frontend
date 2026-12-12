// Fuera de la web no hay navegador que redirigir: el inicio con Google lo abre
// flutter_web_auth_2 y el verificador PKCE vive en memoria mientras dura el flujo.
final _session = <String, String>{};

String currentOrigin() => '';

void redirectTo(String url) {}

String? readSession(String key) => _session[key];

void writeSession(String key, String value) => _session[key] = value;

void removeSession(String key) => _session.remove(key);
