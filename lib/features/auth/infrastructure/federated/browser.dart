// Lo poco del navegador que necesita el inicio con Google: redirigir y guardar el
// verificador PKCE en sessionStorage. Fuera de la web no hace nada.
export 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';
