import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../servicios/cliente_red_doyang.dart';
import 'almacen_doyang.dart';
import 'controlador_doyang.dart';

/// El examen del sinodal se guarda aparte del estado de la academia. Si el
/// almacén principal es de memoria (pruebas), este también.
final almacenSinodalProvider = Provider<AlmacenDoyang>((ref) {
  final principal = ref.watch(almacenDoyangProvider);
  return principal is AlmacenArchivoDoyang
      ? AlmacenArchivoDoyang(nombreArchivo: 'mi_doyang_sinodal.json')
      : AlmacenMemoriaDoyang();
});

/// Cada cuánto la tablet intenta mandar lo pendiente. Las pruebas lo apagan.
final intervaloEnvioSinodalProvider = Provider<Duration?>(
  (ref) => const Duration(seconds: 15),
);

final controladorSinodalProvider =
    NotifierProvider<ControladorSinodal, EstadoSinodal>(ControladorSinodal.new);

class EstadoSinodal {
  /// `true` mientras se muestra la pantalla de escanear o el examen.
  final bool abierto;
  final ExamenSinodal? examen;
  final bool cargando;
  final bool enviando;
  final String? aviso;
  final String? error;
  final int revision;

  const EstadoSinodal({
    this.abierto = false,
    this.examen,
    this.cargando = false,
    this.enviando = false,
    this.aviso,
    this.error,
    this.revision = 0,
  });

  int get pendientes => examen?.pendientesDeEnviar ?? 0;

  EstadoSinodal copyWith({
    bool? abierto,
    ExamenSinodal? examen,
    bool quitarExamen = false,
    bool? cargando,
    bool? enviando,
    String? aviso,
    String? error,
  }) =>
      EstadoSinodal(
        abierto: abierto ?? this.abierto,
        examen: quitarExamen ? null : (examen ?? this.examen),
        cargando: cargando ?? this.cargando,
        enviando: enviando ?? this.enviando,
        aviso: aviso,
        error: error,
        revision: revision + 1,
      );
}

/// La tablet del sinodal: entra con el QR de la computadora, califica sin
/// señal si hace falta y manda lo pendiente en cuanto hay Wi-Fi.
class ControladorSinodal extends Notifier<EstadoSinodal> {
  Timer? _reloj;

  @override
  EstadoSinodal build() {
    ref.onDispose(_pararReloj);
    unawaited(_cargar());
    return const EstadoSinodal();
  }

  /// Solo hay reloj mientras hay un examen en la tablet.
  void _arrancarReloj() {
    final intervalo = ref.read(intervaloEnvioSinodalProvider);
    if (intervalo == null || _reloj != null) return;
    _reloj = Timer.periodic(
      intervalo,
      (_) => unawaited(enviarPendientes(silencioso: true)),
    );
  }

  void _pararReloj() {
    _reloj?.cancel();
    _reloj = null;
  }

  ClienteRedDoyang get _cliente => ref.read(clienteRedDoyangProvider);
  AlmacenDoyang get _almacen => ref.read(almacenSinodalProvider);

  Future<void> _cargar() async {
    final json = await _almacen.leer();
    if (json == null) return;
    try {
      final examen = ExamenSinodal.fromJson(json);
      // Un examen guardado abre directo en la tablet, aunque se haya cerrado la app.
      state = state.copyWith(abierto: true, examen: examen);
      _arrancarReloj();
    } on Object {
      // Archivo dañado: se vuelve a escanear.
    }
  }

  void _guardar() {
    final examen = state.examen;
    if (examen == null) return;
    unawaited(_almacen.guardar(examen.toJson()).catchError((Object _) {}));
  }

  String _ahora() => DateTime.now().toUtc().toIso8601String();

  void abrir() => state = state.copyWith(abierto: true);

  /// Regresa al inicio. Si hay un examen, se conserva: al volver sigue igual.
  void cerrar() => state = state.copyWith(abierto: false);

  /// Lee lo que trae el QR (o el enlace pegado) y entra al examen.
  Future<bool> entrarCon(String texto) async {
    if (state.cargando) return false;
    final enlace = EnlaceEntrada.leer(texto);
    if (enlace == null) {
      state = state.copyWith(
        error: 'Ese código no es de Mi Doyang. Escanea el QR del sinodal que '
            'muestra la computadora de recepción.',
      );
      return false;
    }
    if (enlace.soloFuncionaEnEstaComputadora) {
      state = state.copyWith(
        error: 'Ese QR apunta a la misma computadora (127.0.0.1) y la tablet no '
            'puede llegar ahí. En la computadora abre el servidor con '
            '"npm run academia" y usa la dirección que muestra.',
      );
      return false;
    }
    state = state.copyWith(cargando: true);
    try {
      final sesion = await _cliente.vincular(
        enlace,
        nombreDispositivo: 'Tablet del sinodal',
      );
      if (sesion.rol != 'sinodal') {
        state = state.copyWith(
          cargando: false,
          error: 'Ese QR es para otra persona (${sesion.rol}). '
              'Pide en recepción el QR del sinodal.',
        );
        return false;
      }
      final vista = await _cliente.miVista(sesion);
      final examen = ExamenSinodal.desdeVista(sesion: sesion, snapshot: vista);
      state = state.copyWith(
        cargando: false,
        abierto: true,
        examen: examen,
        aviso: 'Listo, ${sesion.nombre}. Ya puedes calificar.',
      );
      _guardar();
      _arrancarReloj();
      return true;
    } on ErrorRedDoyang catch (e) {
      state = state.copyWith(cargando: false, error: e.mensaje);
      return false;
    } on StateError catch (e) {
      state = state.copyWith(cargando: false, error: e.message);
      return false;
    } on Object catch (e) {
      state = state.copyWith(cargando: false, error: 'No se pudo entrar: $e');
      return false;
    }
  }

  void _cambio(void Function(ExamenSinodal examen) accion) {
    final examen = state.examen;
    if (examen == null) return;
    try {
      accion(examen);
      state = state.copyWith(examen: examen);
      _guardar();
      unawaited(enviarPendientes(silencioso: true));
    } on Object catch (e) {
      state = state.copyWith(
        error: e is StateError
            ? e.message
            : e is ArgumentError
                ? '${e.message}'
                : '$e',
      );
    }
  }

  void calificar(String inscripcionId, SeccionExamen seccion, double valor, {String? nota}) =>
      _cambio((x) => x.calificar(
            inscripcionId: inscripcionId,
            seccion: seccion,
            calificacion: valor,
            nota: nota,
            ahoraIso: _ahora(),
          ));

  void comentar(String inscripcionId, String observaciones) =>
      _cambio((x) => x.comentar(
            inscripcionId: inscripcionId,
            observaciones: observaciones,
            ahoraIso: _ahora(),
          ));

  void firmarBloque(int bloque) {
    _cambio((x) => x.firmarBloque(bloque: bloque, ahoraIso: _ahora()));
    if (state.error == null) {
      state = state.copyWith(
        aviso: 'Bloque $bloque firmado. La computadora sube de grado a quien aprobó.',
      );
    }
  }

  /// Manda a la computadora lo calificado. Lo que no se pudo mandar se queda
  /// guardado en la tablet y se vuelve a intentar.
  Future<void> enviarPendientes({bool silencioso = false}) async {
    final examen = state.examen;
    if (examen == null || state.enviando) return;
    final lote = List<EventoOutbox>.from(examen.porEnviar);
    if (lote.isEmpty) {
      if (!silencioso) state = state.copyWith(aviso: 'Todo está enviado.');
      return;
    }
    state = state.copyWith(enviando: true);
    try {
      final confirmados = await _cliente.enviarEventos(examen.sesion, lote);
      examen.marcarEnviados(confirmados);
      _guardar();
      state = state.copyWith(
        enviando: false,
        examen: examen,
        aviso: silencioso ? null : 'Enviado a la computadora.',
      );
    } on ErrorRedDoyang catch (e) {
      final String? mensaje;
      if (e.estado == 401) {
        mensaje = 'Tu acceso de sinodal ya venció o fue retirado. Lo calificado '
            'sigue guardado en la tablet; pide un QR nuevo en recepción.';
      } else if (e.sinConexion) {
        mensaje = silencioso
            ? null
            : 'Sin conexión. Lo calificado sigue guardado en la tablet y se '
                'manda solo cuando vuelva el Wi-Fi.';
      } else {
        mensaje = e.mensaje;
      }
      state = state.copyWith(enviando: false, error: mensaje);
    } on Object catch (e) {
      state = state.copyWith(enviando: false, error: silencioso ? null : '$e');
    }
  }

  /// Termina en esta tablet. Si queda algo sin mandar, no deja salir salvo que
  /// se confirme ([perderPendientes]).
  Future<bool> terminar({bool perderPendientes = false}) async {
    if (state.pendientes > 0 && !perderPendientes) {
      state = state.copyWith(
        error: 'Faltan ${state.pendientes} cambio(s) por mandar a la computadora.',
      );
      return false;
    }
    _pararReloj();
    await _almacen.borrar();
    state = const EstadoSinodal();
    return true;
  }

  void limpiarAvisos() => state = state.copyWith(examen: state.examen);
}
