import 'dart:convert';

import '../servicios/puente_local.dart';
import 'almacen_doyang.dart';

AlmacenDoyang crearAlmacenPlataforma() => AlmacenArchivoDoyang();

/// En la app instalada en Windows guarda en un archivo del disco, a través de
/// Electron. En un navegador suelto (demostración) solo vive en memoria: ahí no
/// se dejan datos de alumnos.
class AlmacenArchivoDoyang implements AlmacenDoyang {
  AlmacenArchivoDoyang({this.nombreArchivo = 'mi_doyang_estado.json'});

  final String nombreArchivo;
  final PuenteLocal? _puente = obtenerPuenteLocal();
  final _memoria = AlmacenMemoriaDoyang();

  @override
  Future<Map<String, dynamic>?> leer() async {
    final puente = _puente;
    if (puente == null) return _memoria.leer();
    final texto = await puente.leer(nombreArchivo);
    if (texto == null) return null;
    try {
      final d = jsonDecode(texto);
      if (d is Map) return Map<String, dynamic>.from(d);
    } on FormatException {
      // Se aparta abajo.
    }
    await puente.apartarCopia(nombreArchivo);
    throw const ArchivoDanadoException();
  }

  @override
  Future<void> guardar(Map<String, dynamic> datos) =>
      _puente?.guardar(nombreArchivo, jsonEncode(datos)) ??
      _memoria.guardar(datos);

  @override
  Future<void> borrar() => _puente?.borrar(nombreArchivo) ?? _memoria.borrar();

  @override
  Future<void> apartarCopia() =>
      _puente?.apartarCopia(nombreArchivo) ?? _memoria.apartarCopia();
}
