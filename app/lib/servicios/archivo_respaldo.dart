import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import 'utilidades_externas.dart';

const _dentro = 'respaldo.json';

/// Respaldo en un ZIP cifrado con AES-256: trae datos de menores, así que sin la
/// contraseña no se puede leer. Es un formato abierto (7-Zip también lo abre).
Uint8List cifrarRespaldo(
  MotorDoyang motor, {
  required String password,
  required String creadoEnIso,
}) {
  final texto = jsonEncode(armarRespaldo(motor, creadoEnIso: creadoEnIso));
  return ZipEncoder(password: password).encodeBytes(
    Archive()..add(ArchiveFile.bytes(_dentro, utf8.encode(texto))),
  );
}

/// Lanza [FormatException] con un texto para la persona si no se puede abrir.
({MotorDoyang motor, ResumenRespaldo resumen}) descifrarRespaldo(
  Uint8List bytes, {
  required String password,
}) {
  final List<int>? contenido;
  try {
    contenido = ZipDecoder()
        .decodeBytes(bytes, password: password)
        .findFile(_dentro)
        ?.readBytes();
  } on ArchivePasswordException {
    throw const FormatException('La contraseña no es la de este respaldo.');
  } on Object {
    throw const FormatException('El archivo está dañado o no es un respaldo de Mi Doyang.');
  }
  if (contenido == null) {
    throw const FormatException('Ese archivo no es un respaldo de Mi Doyang.');
  }
  final Object? json;
  try {
    json = jsonDecode(utf8.decode(contenido));
  } on FormatException {
    throw const FormatException('El respaldo está incompleto y no se puede abrir.');
  }
  return abrirRespaldo(json);
}

/// Guardar y elegir el archivo. Se cambia en las pruebas.
typedef ArchivosRespaldo = ({
  Future<String> Function(String nombre, Uint8List bytes) guardar,
  Future<ArchivoSeleccionado?> Function() elegir,
});

final archivosRespaldoProvider = Provider<ArchivosRespaldo>(
  (_) => (
    guardar: (nombre, bytes) =>
        descargarArchivoBinario(nombre, bytes, mimeType: 'application/zip'),
    elegir: seleccionarRespaldo,
  ),
);
