import 'package:web/web.dart' as web;

String currentOrigin() => web.window.location.origin;

void redirectTo(String url) => web.window.location.assign(url);

String? readSession(String key) => web.window.sessionStorage.getItem(key);

void writeSession(String key, String value) =>
    web.window.sessionStorage.setItem(key, value);

void removeSession(String key) => web.window.sessionStorage.removeItem(key);

