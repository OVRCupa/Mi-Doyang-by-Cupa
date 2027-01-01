import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'utilidades_externas.dart' show ArchivoSeleccionado;

Future<bool> abrirEnlaceExternoImpl(String url) async {
  try {
    if (Platform.isWindows) {
      await Process.start('explorer', <String>[url]);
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

Future<String> descargarArchivoBinarioImpl(
  String nombreArchivo,
  Uint8List bytes, {
  String mimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
}) async {
  Directory dir;
  if (Platform.isWindows) {
    final home = Platform.environment['USERPROFILE'];
    final descargas = home != null
        ? Directory('$home${Platform.pathSeparator}Downloads')
        : null;
    dir = (descargas != null && await descargas.exists())
        ? descargas
        : await getApplicationDocumentsDirectory();
  } else {
    dir = await getTemporaryDirectory();
  }
  final archivo = File('${dir.path}${Platform.pathSeparator}$nombreArchivo');
  await archivo.writeAsBytes(bytes, flush: true);
  if (Platform.isAndroid || Platform.isIOS) {
    await Share.shareXFiles(
      <XFile>[XFile(archivo.path, mimeType: mimeType)],
      text: nombreArchivo,
    );
  }
  return archivo.path;
}

Future<ArchivoSeleccionado?> seleccionarArchivoImpl(
  List<String> extensiones,
  String descripcion,
) async {
  if (Platform.isAndroid) {
    const canal = MethodChannel('mi_doyang/archivos');
    final res = await canal.invokeMapMethod<String, dynamic>('elegirExcelOCsv');
    if (res == null) return null;
    final nombre = (res['nombre'] as String?) ?? 'archivo.xlsx';
    final bytes = res['bytes'];
    if (bytes is Uint8List) {
      return ArchivoSeleccionado(nombre: nombre, bytes: bytes);
    }
    return null;
  }
  if (Platform.isWindows) {
    final proc = await Process.run('powershell', <String>[
      '-NoProfile',
      '-STA',
      '-Command',
      r'Add-Type -AssemblyName System.Windows.Forms; $d = New-Object System.Windows.Forms.OpenFileDialog; $d.Filter = "'
          '$descripcion|${extensiones.map((e) => '*.$e').join(';')}'
          r'"; if ($d.ShowDialog() -eq "OK") { Write-Output $d.FileName }',
    ]);
    final ruta = (proc.stdout as String).trim();
    if (ruta.isEmpty) return null;
    final archivo = File(ruta);
    if (!await archivo.exists()) return null;
    final nombre = ruta.split(Platform.pathSeparator).last;
    return ArchivoSeleccionado(nombre: nombre, bytes: await archivo.readAsBytes());
  }
  return null;
}
