import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;

import 'utilidades_externas.dart';

/// Imagen guardada en base64 (logo, firma) lista para un PDF.
pw.MemoryImage? imagenPdfDesdeBase64(String? b64) {
  final limpio = b64?.trim().split(',').last ?? '';
  if (limpio.isEmpty) return null;
  try {
    return pw.MemoryImage(base64Decode(limpio));
  } on Object {
    return null;
  }
}

/// Las letras de los PDF no traen todo: deja acentos y quita emojis y similares
/// para que no salgan como cuadros.
String textoPdf(String texto) => texto
    .replaceAll(RegExp('[\u2018\u2019]'), "'")
    .replaceAll(RegExp('[\u201C\u201D]'), '"')
    .replaceAll(RegExp('[\u2013\u2014]'), '-')
    .replaceAll(RegExp('[^\u0020-\u007E\u00A0-\u00FF]'), '')
    .trim();

String nombreDeArchivo(String texto) =>
    textoPdf(texto).replaceAll(RegExp(r'[^A-Za-z0-9áéíóúüñÁÉÍÓÚÜÑ]+'), '-');

/// Arma un archivo, lo guarda en Descargas (en Android abre Compartir) y avisa.
Future<void> entregarArchivo(
  BuildContext context, {
  required String nombre,
  required Future<Uint8List> Function() generar,
  String mimeType = 'application/pdf',
}) async {
  final avisos = ScaffoldMessenger.of(context);
  try {
    await descargarArchivoBinario(nombre, await generar(), mimeType: mimeType);
    avisos.showSnackBar(SnackBar(content: Text('Archivo listo: $nombre')));
  } on Object {
    avisos.showSnackBar(
      const SnackBar(content: Text('No se pudo crear el archivo. Inténtalo otra vez.')),
    );
  }
}
