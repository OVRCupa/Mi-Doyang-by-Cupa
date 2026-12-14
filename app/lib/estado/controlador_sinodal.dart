import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../servicios/cliente_red_doyang.dart';
import 'almacen_doyang.dart';
import 'controlador_doyang.dart';

/// Clave del último QR que se intentó, por si la respuesta se perdió.
final almacenCanjeProvider = Provider<AlmacenDoyang>((ref) {
  final principal = ref.watch(almacenDoyangProvider);
  return principal is AlmacenArchivoDoyang
      ? AlmacenArchivoDoyang(nombreArchivo: 'mi_doyang_canje.json')
      : AlmacenMemoriaDoyang();
});

/// El examen del sinodal se guarda aparte del estado de la academia. Si el
/// almacén principal es de memoria (pruebas), este también.
final almacenSinodalProvider = Provider<AlmacenDoyang>((ref) {
  final principal = ref.watch(almacenDoyangProvider);
  return principal is AlmacenArchivoDoyang
      ? AlmacenArchivoDoyang(nombreArchivo: 'mi_doyang_sinodal.json')
      : AlmacenMemoriaDoyang();
});

/// La hora de la tablet. Las pruebas la cambian.
final horaDeLaTabletProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// Cada cuánto la tablet intenta mandar lo pendiente. Las pruebas lo apagan.
final intervaloEnvioSinodalProvider = Provider<Duration?>(
  (ref) => const Duration(seconds: 15),
);

final controladorSinodalProvider =
    NotifierProvider<ControladorSinodal, EstadoSinodal>(ControladorSinodal.new);

String faltanCambios(int n) => n == 1 ? 'Falta 1 cambio' : 'Faltan $n cambios';

String noEntraron(int n) => n == 1 ? '1 cambio no entró' : '$n cambios no entraron';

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

  /// Cambios que la computadora no aceptó y nadie ha revisado.
  int get sinLeer => examen?.rechazados.length ?? 0;

  EstadoSinodal copyWith({
    bool? abierto,
    ExamenSinodal? examen,
    bool quitarExamen = false,
    bool? cargando,
    bool? enviando,
    String? aviso,
    String? error,
    bool conservarAvisos = false,
  }) =>
      EstadoSinodal(
        abierto: abierto ?? this.abierto,
        examen: quitarExamen ? null : (examen ?? this.examen),
        cargando: cargando ?? this.cargando,
        enviando: enviando ?? this.enviando,
        aviso: aviso ?? (conservarAvisos ? this.aviso : null),
        error: error ?? (conservarAvisos ? this.error : null),
        revision: revision + 1,
      );
}

/// La tablet del sinodal: entra con el QR de la computadora, califica sin
/// señal si hace falta y manda lo pendiente en cuanto hay Wi-Fi.
class ControladorSinodal extends Notifier<EstadoSinodal> {
  static const _cambiosPorEnvio = 50;

  /// Cada cuántas vueltas del reloj se pregunta si cambió algo en la
  /// computadora (alumnos que llegaron tarde, otro sinodal que ya calificó).
  static const _vueltasPorRefresco = 4;

  Timer? _reloj;
  late Future<void> _cargaInicial;

  /// El último guardado falló: se repite en la siguiente vuelta.
  bool _faltaGuardar = false;

  /// El servidor rechazó algo y todavía no se trae cómo quedó el examen.
  bool _faltaRefrescar = false;

  /// El servidor ya no acepta este acceso.
  bool _accesoVencido = false;
  int _vueltas = 0;

  @override
  EstadoSinodal build() {
    ref.onDispose(_pararReloj);
    _cargaInicial = Future<void>.microtask(_cargar);
    return const EstadoSinodal();
  }

  /// Solo hay reloj mientras hay un examen en la tablet.
  void _arrancarReloj() {
    final intervalo = ref.read(intervaloEnvioSinodalProvider);
    if (intervalo == null || _reloj != null) return;
    _reloj = Timer.periodic(intervalo, (_) => unawaited(_vuelta()));
  }

  Future<void> _vuelta() async {
    _vueltas++;
    if (_faltaGuardar) _guardar();
    if (await borrarSiYaTermino()) return;
    if (state.pendientes > 0 || _faltaRefrescar) {
      await enviarPendientes(silencioso: true);
    } else if (_vueltas % _vueltasPorRefresco == 0) {
      await actualizarExamen(silencioso: true);
    }
  }

  void _pararReloj() {
    _reloj?.cancel();
    _reloj = null;
  }

  ClienteRedDoyang get _cliente => ref.read(clienteRedDoyangProvider);
  AlmacenDoyang get _almacen => ref.read(almacenSinodalProvider);

  /// Hay un examen guardado que no se dejó leer: puede traer calificaciones sin
  /// mandar, así que no se guarda nada encima.
  bool _sinLeer = false;

  Future<void> _cargar() async {
    final Map<String, dynamic>? json;
    try {
      json = await leerConReintentos(_almacen);
      _sinLeer = false;
    } on ArchivoDanadoException {
      // En la tablet nadie puede reparar la copia, y trae nombres y
      // calificaciones de menores: no se queda. Se vuelve a escanear.
      _sinLeer = false;
      await _borrarDanado();
      return;
    } on Object {
      _sinLeer = true;
      return;
    }
    if (json == null) {
      // Pudo quedar una copia que la vez pasada no se dejó borrar.
      try {
        await _almacen.borrar();
      } on Object {
        // Se vuelve a intentar la próxima vez que se abra la app.
      }
      return;
    }
    try {
      if (!ref.mounted || state.examen != null) return;
      final examen = ExamenSinodal.fromJson(json);
      // Un examen guardado abre directo en la tablet, aunque se haya cerrado la app.
      state = state.copyWith(abierto: true, examen: examen);
      if (!await borrarSiYaTermino()) _arrancarReloj();
    } on Object {
      // Lo guardado no tiene forma de examen: se vuelve a escanear.
      if (state.examen == null) await _borrarDanado();
    }
  }

  Future<void> _borrarDanado() async {
    final borrado = await _borrarArchivos();
    if (!ref.mounted) return;
    state = state.copyWith(
      abierto: true,
      error: 'El examen guardado en esta tablet se dañó'
          '${borrado ? ' y se borró' : ', pero no se pudo borrar: cierra la app y vuelve a abrirla'}. '
          'Pide un QR nuevo y revisa en recepción qué calificaciones llegaron.',
    );
  }

  /// Pasado el día del examen, los datos de los alumnos no se quedan en la
  /// tablet. Si algo no se ha mandado se conserva hasta que salga, con límite: 7
  /// días si el servidor ya no lo acepta, 30 si no hay forma de preguntarle.
  Future<bool> borrarSiYaTermino() async {
    final examen = state.examen;
    final ahora = ref.read(horaDeLaTabletProvider)();
    if (examen == null || !examen.sesion.vencida(ahora)) return false;
    bool pasaron(int dias) =>
        examen.sesion.vencida(ahora.subtract(Duration(days: dias)));
    if (examen.pendientesDeEnviar > 0) {
      if (!pasaron(7)) return false;
      // Puede ser que solo esté mal la hora de la tablet: se pregunta antes de
      // tirar calificaciones.
      await enviarPendientes(silencioso: true);
      if (!ref.mounted || !identical(state.examen?.sesion, examen.sesion)) return false;
      if (state.pendientes > 0 && !_accesoVencido && !pasaron(30)) return false;
    }
    final rechazados = state.examen?.rechazados.length ?? 0;
    // Lo que no entró no llega a la computadora: solo aquí se puede saber qué es.
    if (rechazados > 0 && !pasaron(7)) return false;
    final perdidos = state.pendientes + rechazados;
    await _olvidar(
      perdidos == 0
          ? 'El examen terminó y se borró de esta tablet.'
          : null,
      error: perdidos == 0
          ? null
          : 'El examen fue hace más de 7 días y se borró de esta tablet. '
              '${perdidos == 1 ? '1 cambio no entró' : '$perdidos cambios no entraron'} '
              'a la computadora: avisa en recepción para capturarlos a mano.',
    );
    return true;
  }

  Future<void> _olvidar(String? aviso, {String? error}) async {
    _pararReloj();
    _faltaGuardar = _faltaRefrescar = _accesoVencido = false;
    state = EstadoSinodal(
      abierto: aviso != null || error != null,
      aviso: aviso,
      error: error,
    );
    if (await _borrarArchivos() || !ref.mounted) return;
    state = state.copyWith(
      abierto: true,
      error: <String>[
        ?error,
        'No se pudo borrar todo el examen de esta tablet. Cierra la app y vuelve '
            'a abrirla; si el examen sigue ahí, toca el ícono de salir, arriba a '
            'la derecha.',
      ].join(' '),
    );
  }

  /// El examen y la clave con la que se canjeó el QR.
  Future<bool> _borrarArchivos() async {
    var bien = true;
    for (final a in <AlmacenDoyang>[_almacen, ref.read(almacenCanjeProvider)]) {
      try {
        await a.borrar();
      } on Object {
        bien = false;
      }
    }
    return bien;
  }

  void _guardar() {
    final examen = state.examen;
    if (examen == null) return;
    unawaited(
      _almacen.guardar(examen.toJson()).then((_) {
        _faltaGuardar = false;
        if (ref.mounted && state.error == _noSeGuardo) state = state.copyWith();
      }, onError: (Object _) {
        _faltaGuardar = true;
        if (!ref.mounted) return;
        state = state.copyWith(error: _noSeGuardo);
      }),
    );
  }

  String _ahora() => DateTime.now().toUtc().toIso8601String();

  void abrir() {
    state = state.copyWith(abierto: true);
    unawaited(_revisarGuardado());
  }

  static const _noSeGuardo = 'La tablet no pudo guardar. Libera espacio y no '
      'cierres la app hasta que diga "Todo enviado".';

  static const _noSeAbrio = 'No se pudo abrir el examen guardado en esta tablet. '
      'Cierra la app y vuelve a abrirla antes de escanear.';

  /// `false` si hay un examen guardado que todavía no se deja leer.
  Future<bool> _revisarGuardado() async {
    await _cargaInicial;
    if (_sinLeer) await (_cargaInicial = _cargar());
    if (!ref.mounted) return false;
    if (_sinLeer) state = state.copyWith(cargando: false, error: _noSeAbrio);
    return !_sinLeer;
  }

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
        error: 'Ese QR solo funciona dentro de la computadora. En recepción '
            'permitan el uso de tablets en el Wi-Fi y generen otro QR.',
      );
      return false;
    }
    state = state.copyWith(cargando: true);
    if (!await _revisarGuardado()) return false;
    try {
      final entrada = await _cliente.entrarComoSinodal(
        enlace,
        claveCanje: await _claveParaCanjear(enlace.codigo),
      );
      final sesion = entrada.sesion;
      if (sesion.rol != 'sinodal') {
        state = state.copyWith(
          cargando: false,
          error: 'Ese QR es para otra persona. Pide en recepción el QR del sinodal.',
        );
        return false;
      }
      // El acceso se acaba de dar, así que está vigente: la que está mal es la
      // hora de la tablet, y con ella el examen se borraría antes de tiempo.
      if (sesion.vencida(ref.read(horaDeLaTabletProvider)())) {
        state = state.copyWith(
          cargando: false,
          error: 'La fecha o la hora de esta tablet está adelantada. Corrígela en '
              'los ajustes y vuelve a escanear el mismo QR.',
        );
        return false;
      }
      final vista = entrada.vista ?? await _cliente.miVista(sesion);
      if (!await _puedeReemplazar(sesion)) return false;
      final examen = ExamenSinodal.desdeVista(
        sesion: sesion,
        snapshot: vista,
        anterior: state.examen,
      );
      state = state.copyWith(
        cargando: false,
        abierto: true,
        examen: examen,
        aviso: 'Listo, ${sesion.nombre}. Ya puedes calificar.',
      );
      _accesoVencido = _faltaRefrescar = false;
      _guardar();
      _arrancarReloj();
      unawaited(enviarPendientes(silencioso: true));
      return true;
    } on Object catch (e) {
      if (ref.mounted) {
        state = state.copyWith(cargando: false, error: mensajeDeError(e));
      }
      return false;
    }
  }

  /// La misma clave para el mismo código, aunque la app se haya cerrado.
  Future<String> _claveParaCanjear(String codigo) async {
    final almacen = ref.read(almacenCanjeProvider);
    try {
      final previa = await almacen.leer();
      if (previa?['codigo'] == codigo && previa?['clave'] is String) {
        return previa!['clave'] as String;
      }
    } on Object {
      // Se hace una nueva.
    }
    final azar = Random.secure();
    final clave = base64Url.encode(
      List<int>.generate(33, (_) => azar.nextInt(256)),
    );
    await almacen.guardar(<String, dynamic>{'codigo': codigo, 'clave': clave});
    return clave;
  }

  /// Si la tablet trae otro examen con cambios sin mandar, primero los manda.
  /// Nunca se tiran por escanear un QR nuevo.
  Future<bool> _puedeReemplazar(SesionDispositivo nueva) async {
    final actual = state.examen;
    if (actual == null) return true;
    final mismaAcademia = actual.sesion.academiaId == nueva.academiaId;
    if (mismaAcademia &&
        actual.convocatoria.id == nueva.convocatoriaIdOpcional) {
      return true; // Mismo examen: lo pendiente se conserva.
    }
    // La computadora pudo cambiar de dirección desde el examen anterior.
    if (mismaAcademia) {
      actual.sesion = actual.sesion.conServidor(nueva.servidor);
    }
    if (actual.pendientesDeEnviar > 0) await enviarPendientes(silencioso: true);
    if (!ref.mounted) return false;
    final sinLeer = state.examen?.rechazados.length ?? 0;
    if (actual.pendientesDeEnviar == 0 && sinLeer > 0) {
      state = state.copyWith(
        cargando: false,
        error: '${noEntraron(sinLeer)} de "${actual.convocatoria.titulo}". Toca '
            '"Ver cuáles", revísalo con recepción y vuelve a escanear este mismo QR.',
      );
      return false;
    }
    if (actual.pendientesDeEnviar == 0) return true;
    state = state.copyWith(
      cargando: false,
      error: 'En esta tablet ${faltanCambios(actual.pendientesDeEnviar).toLowerCase()} '
          'por mandar de "${actual.convocatoria.titulo}". Envía lo que falta o termina ese examen, y '
          'vuelve a escanear este mismo QR.',
    );
    return false;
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
        error: mensajeDeError(e),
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

  void comentar(
    String inscripcionId,
    String observaciones, {
    SeccionExamen? seccion,
  }) =>
      _cambio((x) => x.comentar(
            inscripcionId: inscripcionId,
            seccion: seccion,
            observaciones: observaciones,
            ahoraIso: _ahora(),
          ));

  void firmarBloque(int bloque) {
    _cambio((x) => x.firmarBloque(bloque: bloque, ahoraIso: _ahora()));
    if (state.error == null) {
      state = state.copyWith(
        aviso: 'Bloque $bloque firmado. En la computadora sube de grado quien aprobó '
            'y ya pagó su examen.',
      );
    }
  }

  /// Manda a la computadora lo calificado. Lo que no se pudo mandar se queda
  /// guardado en la tablet y se vuelve a intentar.
  Future<void> enviarPendientes({bool silencioso = false}) async {
    if (state.examen == null || state.enviando) return;
    if (_faltaGuardar) _guardar();
    if (state.pendientes == 0 && _faltaRefrescar) {
      return actualizarExamen(silencioso: silencioso);
    }
    if (state.pendientes == 0) {
      if (!silencioso) state = state.copyWith(aviso: 'Todo está enviado.');
      return;
    }
    state = state.copyWith(enviando: true, conservarAvisos: silencioso);
    try {
      var rechazados = 0;
      while (true) {
        final examen = state.examen;
        if (examen == null || examen.porEnviar.isEmpty) break;
        final r = await _cliente.enviarEventos(
          examen.sesion,
          examen.porEnviar.take(_cambiosPorEnvio).toList(),
        );
        if (!ref.mounted) return;
        _accesoVencido = false;
        // Mientras se mandaba pudieron terminar el examen o volver a entrar:
        // se marca en el que esté abierto ahora, y si ya no hay, no revive.
        final ahora = state.examen;
        if (ahora == null) break;
        ahora.marcarEnviados(r.aceptados);
        for (final x in r.rechazados) {
          ahora.apartarRechazado(x.id, x.motivo);
        }
        rechazados += r.rechazados.length;
        _guardar();
        if (r.aceptados.isEmpty && r.rechazados.isEmpty) break;
      }
      state = state.copyWith(
        enviando: false,
        // Si algo no entró, el aviso de "firmado" ya no es cierto.
        conservarAvisos: silencioso && rechazados == 0,
        aviso: silencioso || rechazados > 0 ? null : 'Enviado a la computadora.',
      );
      // Lo rechazado se quita de la hoja: se ve lo que de verdad tiene el servidor.
      if (rechazados > 0) _faltaRefrescar = true;
      if (_faltaRefrescar) await actualizarExamen(silencioso: true);
    } on ErrorRedDoyang catch (e) {
      if (!ref.mounted) return;
      final String? mensaje;
      if (state.examen == null) {
        mensaje = null;
      } else if (e.estado == 401) {
        _accesoVencido = true;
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
      state = state.copyWith(
        enviando: false,
        error: mensaje,
        conservarAvisos: silencioso,
      );
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        enviando: false,
        error: silencioso ? null : mensajeDeError(e),
        conservarAvisos: silencioso,
      );
    }
  }

  /// Trae lo último de la computadora sin perder lo que falte por mandar.
  Future<void> actualizarExamen({bool silencioso = false}) async {
    final examen = state.examen;
    if (examen == null || state.enviando || state.cargando) return;
    // Comparte el candado con el envío: así no se cruza con algo a medio mandar.
    state = state.copyWith(enviando: true, conservarAvisos: silencioso);
    try {
      final vista = await _cliente.miVista(examen.sesion);
      if (!ref.mounted) return;
      final actual = state.examen;
      // Si mientras tanto terminaron o entraron a otro examen, esta respuesta
      // ya no le toca a nadie.
      final vigente = actual != null &&
          actual.sesion.dispositivoId == examen.sesion.dispositivoId;
      state = state.copyWith(
        enviando: false,
        conservarAvisos: silencioso,
        aviso: silencioso || !vigente ? null : 'Examen actualizado.',
        examen: vigente
            ? ExamenSinodal.desdeVista(
                sesion: actual.sesion,
                snapshot: vista,
                anterior: actual,
              )
            : null,
      );
      _faltaRefrescar = false;
      _guardar();
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(enviando: false, conservarAvisos: silencioso);
      if (state.examen == null) return;
      if (e is ErrorRedDoyang &&
          e.estado == 401 &&
          state.pendientes == 0 &&
          state.examen!.rechazados.isEmpty) {
        await _olvidar('Tu acceso a este examen terminó. Para volver a entrar pide '
            'un QR nuevo en recepción.');
      } else if (!silencioso) {
        state = state.copyWith(error: mensajeDeError(e));
      }
    }
  }

  void marcarAvisosLeidos() {
    final examen = state.examen;
    if (examen == null) return;
    examen.marcarAvisosLeidos();
    state = state.copyWith();
    _guardar();
  }

  /// Termina en esta tablet. Si queda algo sin mandar, no deja salir salvo que
  /// se confirme ([perderPendientes]).
  Future<bool> terminar({bool perderPendientes = false}) async {
    if (state.pendientes > 0 && !perderPendientes) {
      state = state.copyWith(
        error: '${faltanCambios(state.pendientes)} por mandar a la computadora.',
      );
      return false;
    }
    if (state.sinLeer > 0 && !perderPendientes) {
      state = state.copyWith(
        error: '${noEntraron(state.sinLeer)}. Toca "Ver cuáles" antes de terminar.',
      );
      return false;
    }
    await _olvidar(null);
    return true;
  }

  void limpiarAvisos() => state = state.copyWith();
}
