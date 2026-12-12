/// Sin navegador ni sistema de archivos no hay cómo entregar el archivo: quien llama
/// copia el contenido.
Future<bool> saveTextFile(String filename, String content, String mimeType) async => false;
