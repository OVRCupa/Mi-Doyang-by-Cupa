import 'dart:typed_data';

import 'utilidades_externas_web.dart'
    if (dart.library.io) 'utilidades_externas_io.dart' as impl;

/// Convierte un enlace de Google Sheets a su URL de exportación CSV.
String normalizarUrlGoogleSheetsCsv(String entrada) {
  final limpio = entrada.trim();
  if (limpio.isEmpty) return '';
  final match = RegExp(r'/spreadsheets/d/([a-zA-Z0-9_-]+)').firstMatch(limpio);
  if (match != null) {
    final id = match.group(1)!;
    final gidMatch = RegExp(r'[?#&]gid=(\d+)').firstMatch(limpio);
    final gid = gidMatch != null ? '&gid=${gidMatch.group(1)}' : '';
    return 'https://docs.google.com/spreadsheets/d/$id/export?format=csv$gid';
  }
  if (!limpio.startsWith('http://') && !limpio.startsWith('https://')) {
    return 'https://docs.google.com/spreadsheets/d/$limpio/export?format=csv';
  }
  return limpio;
}

Future<bool> abrirEnlaceExterno(String url) => impl.abrirEnlaceExternoImpl(url);

Future<String> descargarTextoHttp(String url) => impl.descargarTextoHttpImpl(url);

Future<String?> leerArchivoBase64(String ruta) => impl.leerArchivoBase64Impl(ruta);

class ArchivoSeleccionado {
  final String nombre;
  final Uint8List bytes;

  const ArchivoSeleccionado({
    required this.nombre,
    required this.bytes,
  });
}

Future<ArchivoSeleccionado?> seleccionarArchivoExcelOCsv() =>
    impl.seleccionarArchivoImpl(const <String>['xlsx', 'csv'], 'Excel o CSV');

Future<ArchivoSeleccionado?> seleccionarRespaldo() =>
    impl.seleccionarArchivoImpl(const <String>['zip'], 'Respaldo de Mi Doyang');

Future<String> descargarArchivoBinario(
  String nombreArchivo,
  Uint8List bytes, {
  String mimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
}) =>
    impl.descargarArchivoBinarioImpl(
      nombreArchivo,
      bytes,
      mimeType: mimeType,
    );
