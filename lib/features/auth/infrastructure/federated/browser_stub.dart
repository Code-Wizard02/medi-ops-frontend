String currentOrigin() => '';

void redirectTo(String url) {}

String? readSession(String key) => null;

void writeSession(String key, String value) {}

void removeSession(String key) {}

/// La ruta real (sin el fragmento del router) y su query, para el regreso del Hosted UI.
String currentPath() => '';

String currentQuery() => '';

String currentHash() => '';
