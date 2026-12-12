import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Descarga un archivo de texto generado en memoria (la exportación de HU-052).
///
/// El BOM hace que una hoja de cálculo abra el CSV como UTF-8 (acentos y eñes).
Future<bool> saveTextFile(String filename, String content, String mimeType) async {
  final blob = web.Blob(
    ['﻿$content'.toJS].toJS,
    web.BlobPropertyBag(type: '$mimeType;charset=utf-8'),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename;
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
  return true;
}
