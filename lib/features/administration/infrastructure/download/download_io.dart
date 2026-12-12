import 'dart:convert';

import 'package:share_plus/share_plus.dart';

/// En la app (Android/iOS) el archivo se entrega con el menú de compartir del sistema:
/// guardarlo en Archivos o Drive, mandarlo por correo, etc. No pide permisos de
/// almacenamiento (la exportación de HU-052).
///
/// El BOM hace que una hoja de cálculo abra el CSV como UTF-8 (acentos y eñes).
Future<bool> saveTextFile(String filename, String content, String mimeType) async {
  try {
    final bytes = utf8.encode('﻿$content');
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mimeType, name: filename)],
        fileNameOverrides: [filename],
        subject: filename,
      ),
    );
    return true;
  } catch (_) {
    return false;
  }
}
