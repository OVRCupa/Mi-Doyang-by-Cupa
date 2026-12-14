import 'dart:convert';

import 'almacen_doyang_web.dart'
    if (dart.library.io) 'almacen_doyang_io.dart' as impl;

export 'almacen_doyang_web.dart'
    if (dart.library.io) 'almacen_doyang_io.dart' show AlmacenArchivoDoyang;

/// El archivo guardado no se puede leer. Antes de lanzar esto, el almacén ya
/// dejó una copia aparte: nunca se pierde lo que había.
class ArchivoDanadoException implements Exception {
  const ArchivoDanadoException();
}

/// Contrato de persistencia local offline-first para el estado completo de
/// **Mi Doyang by Cupa** (D-05).
abstract interface class AlmacenDoyang {
  /// `null` si todavía no hay nada guardado. Lanza [ArchivoDanadoException] si
  /// había algo y no se puede leer.
  Future<Map<String, dynamic>?> leer();
  Future<void> guardar(Map<String, dynamic> datos);
  Future<void> borrar();

  /// Deja una copia de lo guardado antes de reemplazarlo por otra cosa.
  Future<void> apartarCopia();
}

/// Lee con dos reintentos: puede ser algo pasajero, como el antivirus revisando
/// el archivo. Un archivo dañado no se reintenta.
Future<Map<String, dynamic>?> leerConReintentos(AlmacenDoyang almacen) async {
  for (var intento = 0;; intento++) {
    try {
      return await almacen.leer();
    } on ArchivoDanadoException {
      rethrow;
    } on Object {
      if (intento == 2) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }
}

AlmacenDoyang crearAlmacenPorDefecto() => impl.crearAlmacenPlataforma();

/// Almacén en memoria para pruebas unitarias, de widgets y vista web.
class AlmacenMemoriaDoyang implements AlmacenDoyang {
  Map<String, dynamic>? datos;
  final copias = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>?> leer() async => datos == null
      ? null
      : Map<String, dynamic>.from(jsonDecode(jsonEncode(datos)) as Map);

  @override
  Future<void> guardar(Map<String, dynamic> d) async {
    datos = Map<String, dynamic>.from(jsonDecode(jsonEncode(d)) as Map);
  }

  @override
  Future<void> borrar() async {
    datos = null;
  }

  @override
  Future<void> apartarCopia() async {
    final d = datos;
    if (d != null) copias.add(d);
  }
}
