import 'dart:convert';
import 'dart:io';

Future<bool> abrirEnlaceExternoImpl(String url) async {
  try {
    if (Platform.isWindows) {
      await Process.start('cmd', <String>['/c', 'start', '', url]);
      return true;
    }
    if (Platform.isAndroid) {
      await Process.start('am', <String>[
        'start',
        '-a',
        'android.intent.action.VIEW',
        '-d',
        url,
      ]);
      return true;
    }
    if (Platform.isMacOS) {
      await Process.start('open', <String>[url]);
      return true;
    }
    if (Platform.isLinux) {
      await Process.start('xdg-open', <String>[url]);
      return true;
    }
  } on Object {
    // Fallback al portapapeles en el llamador.
  }
  return false;
}

Future<String> descargarTextoHttpImpl(String url) async {
  final cliente = HttpClient();
  cliente.connectionTimeout = const Duration(seconds: 12);
  try {
    final req = await cliente.getUrl(Uri.parse(url));
    final res = await req.close();
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException(
        'El enlace respondió con estado ${res.statusCode}. Asegúrate de que la hoja sea pública o compartida para lectura.',
      );
    }
    return await utf8.decoder.bind(res).join();
  } finally {
    cliente.close(force: true);
  }
}

Future<String?> leerArchivoBase64Impl(String ruta) async {
  final limpio = ruta.trim().replaceAll('"', '');
  if (limpio.isEmpty) return null;
  final archivo = File(limpio);
  if (!await archivo.exists()) {
    throw ArgumentError('No se encontró el archivo en "$limpio".');
  }
  final bytes = await archivo.readAsBytes();
  if (bytes.length > 512 * 1024) {
    throw ArgumentError(
      'El logo pesa más de 512 KB. Usa una imagen PNG o JPG más ligera.',
    );
  }
  return base64Encode(bytes);
}
