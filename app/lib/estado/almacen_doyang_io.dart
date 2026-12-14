import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;

import 'almacen_doyang.dart';

Future<Directory> _directorioSoporteLocal() async {
  final sep = Platform.pathSeparator;
  final String rutaBase;
  if (Platform.isAndroid) {
    // systemTemp es la carpeta de caché de la app y Android la puede vaciar
    // cuando falta espacio. A un lado está `files`, que sí se conserva.
    rutaBase = '${Directory.systemTemp.parent.path}${sep}files';
  } else if (Platform.isIOS) {
    rutaBase =
        '${Directory.systemTemp.parent.path}${sep}Library${sep}Application Support';
  } else {
    rutaBase = Platform.environment['LOCALAPPDATA'] ??
        Platform.environment['APPDATA'] ??
        Directory.systemTemp.path;
  }
  final dir = Directory('$rutaBase${sep}MiDoyangByCupa');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

AlmacenDoyang crearAlmacenPlataforma() => AlmacenArchivoDoyang();

/// Persistencia atómica en archivo JSON dentro del directorio privado de
/// soporte de la aplicación (Windows / Android).
///
/// Siempre queda el guardado anterior en `.bak`: si el equipo se apaga a medio
/// guardar, se abre ese.
class AlmacenArchivoDoyang implements AlmacenDoyang {
  AlmacenArchivoDoyang({
    Future<Directory> Function()? directorio,
    this.nombreArchivo = 'mi_doyang_estado.json',
  }) : _directorio = directorio ?? _directorioSoporteLocal;

  final Future<Directory> Function() _directorio;

  /// La tablet del sinodal guarda su examen en otro archivo para no pisar el
  /// estado de la academia.
  final String nombreArchivo;
  Future<void> _cola = Future<void>.value();

  Future<File> _archivo() async => File(
        '${(await _directorio()).path}${Platform.pathSeparator}$nombreArchivo',
      );

  Future<T> _encolar<T>(Future<T> Function() tarea) {
    final siguiente = _cola.then((_) => tarea());
    _cola = siguiente.then((_) {}, onError: (Object _) {});
    return siguiente;
  }

  static Future<Map<String, dynamic>?> _leerDe(File f) async {
    try {
      if (!await f.exists()) return null;
      // Si el sistema no deja leer (antivirus, permisos) el error sube: no es lo
      // mismo que un archivo dañado.
      final d = jsonDecode(utf8.decode(await f.readAsBytes()));
      return d is Map ? Map<String, dynamic>.from(d) : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<Map<String, dynamic>?> leer() => _encolar(() async {
        final f = await _archivo();
        final respaldo = File('${f.path}.bak');
        final hayArchivo = await f.exists();
        if (!hayArchivo && !await respaldo.exists()) return null;
        final datos = await _leerDe(f) ?? await _leerDe(respaldo);
        if (datos != null) {
          if (hayArchivo && await _leerDe(f) == null) {
            await _copiar(f);
            // Si se quedara, el siguiente guardado lo pondría sobre el respaldo bueno.
            await f.delete();
          }
          return datos;
        }
        if (hayArchivo) await _copiar(f);
        throw const ArchivoDanadoException();
      });

  @override
  Future<void> guardar(Map<String, dynamic> datos) {
    final texto = jsonEncode(datos);
    return _encolar(() async {
      final f = await _archivo();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(texto, flush: true);
      if (await f.exists()) await f.rename('${f.path}.bak');
      await tmp.rename(f.path);
    });
  }

  @override
  Future<void> borrar() => _encolar(() async {
        final f = await _archivo();
        // Si uno está ocupado, se borran los demás y al final se avisa.
        FileSystemException? falla;
        var copias = <File>[];
        try {
          copias = await _copias(f);
        } on FileSystemException catch (e) {
          falla = e;
        }
        for (final archivo in <File>[
          f,
          File('${f.path}.bak'),
          File('${f.path}.tmp'),
          ...copias,
        ]) {
          try {
            if (await archivo.exists()) await archivo.delete();
          } on FileSystemException catch (e) {
            falla = e;
          }
        }
        if (falla != null) throw falla;
      });

  @override
  Future<void> apartarCopia() => _encolar(() async {
        final f = await _archivo();
        if (await f.exists()) await _copiar(f);
      });

  static const _copiasQueSeGuardan = 5;

  static Future<void> _copiar(File f) async {
    final previas = await _copias(f);
    // Repetir la misma copia sacaría a las anteriores.
    if (previas.isNotEmpty &&
        listEquals(await previas.last.readAsBytes(), await f.readAsBytes())) {
      return;
    }
    await f.copy('${f.path}.copia-${DateTime.now().millisecondsSinceEpoch}');
    final copias = await _copias(f);
    for (final vieja in copias.reversed.skip(_copiasQueSeGuardan)) {
      await vieja.delete();
    }
  }

  /// De la más vieja a la más nueva.
  static Future<List<File>> _copias(File f) async {
    if (!await f.parent.exists()) return <File>[];
    return (await f.parent.list().toList())
        .whereType<File>()
        .where((x) => x.path.startsWith('${f.path}.copia-'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }
}
