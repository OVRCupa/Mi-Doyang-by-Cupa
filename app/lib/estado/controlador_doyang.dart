import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../servicios/cliente_red_doyang.dart';
import '../servicios/servicio_tickets_y_sync.dart';
import 'almacen_doyang.dart';
import 'conexion_servidor.dart';
import 'vista_familia.dart';
import 'vista_instructor.dart';

export 'conexion_servidor.dart';

final almacenDoyangProvider = Provider<AlmacenDoyang>(
  (ref) => AlmacenArchivoDoyang(),
);

final clienteRedDoyangProvider = Provider<ClienteRedDoyang>(
  (ref) => const ClienteRedDoyang(),
);

/// Cada aparato de recepción (la computadora o una tablet que hace de
/// recepción) sincroniza solo cada 30 segundos: así le llegan las
/// calificaciones del sinodal y lo que cobró otra caja sin apretar nada. Un
/// celular de familia o de instructor nunca sube el estado de la academia: fuera
/// de la computadora, la vuelta solo corre con el rol de dueño o recepción. Las
/// pruebas lo apagan.
final sincronizacionAutomaticaProvider = Provider<bool>(
  (ref) => kIsWeb ? ref.watch(puenteLocalProvider) != null : true,
);

/// Prefijo que este aparato le pide al servidor la primera vez: la computadora
/// usa el de la caja de la academia y las tablets cuentan aparte.
final prefijoSugeridoProvider = Provider<String Function(MotorDoyang)>(
  (ref) => (motor) {
    final esTablet = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return esTablet ? 'TAB1' : motor.academia.prefijoCaja;
  },
);

/// Esta computadora y el servidor tienen datos distintos y hay que decidir con
/// cuáles quedarse. Mientras tanto no se sube nada.
class ChoqueDeDatos {
  final String identidadServidor;
  final Map<String, dynamic> estadoServidor;
  final int alumnosServidor;
  final int alumnosAqui;

  const ChoqueDeDatos({
    required this.identidadServidor,
    required this.estadoServidor,
    required this.alumnosServidor,
    required this.alumnosAqui,
  });
}

/// En la app real siempre arranca en la Pantalla de Inicio amigable.
/// Las pruebas que evalúan directamente una vista pueden sobreescribirlo a `false`.
final iniciarEnPantallaInicioProvider = Provider<bool>((ref) => true);

final controladorDoyangProvider =
    NotifierProvider<ControladorDoyang, EstadoAppDoyang>(
  ControladorDoyang.new,
);

/// Estado reactivo compartido entre las vistas de **Mi Doyang by Cupa**:
/// 1. Escritorio Windows / Recepción y Administración (`dueno` / `recepcion`)
/// 2. App Móvil Android — Portal del Padre de Familia (`tutor`)
/// 3. App Móvil Android — Instructor / Sabonim en Tatami (`instructor`)
class EstadoAppDoyang {
  final MotorDoyang motor;
  final bool mostrarInicio;
  final RolUsuario rolActivo;

  /// Rol que fija la sesión del dispositivo (login de recepción, QR del
  /// instructor o link de la familia). Mientras no sea `null`, la app no deja
  /// cambiar de rol con botones: para entrar como otra persona hay que usar
  /// "Cambiar de usuario", que cierra la sesión. `null` = modo demostración.
  final RolUsuario? rolDeSesion;

  /// Se pidió abrir Tatami en "Crear y organizar" (desde Inicio, por ejemplo).
  final bool abrirOrganizarExamen;

  /// Quien usa el aparato es el dueño, aunque esté viendo Tatami. Sin sesión
  /// por QR el aparato es del dueño.
  bool get esDueno => rolDeSesion == null || rolDeSesion == RolUsuario.dueno;

  /// Crear, organizar y cobrar exámenes: dueño y recepción (20 dic).
  bool get puedeOrganizarExamenes =>
      esDueno || rolDeSesion == RolUsuario.recepcion;
  final int seccionRecepcionIndex;
  final int pestanaPadreIndex;
  final String tutorSeleccionadoId;
  final String hijoSeleccionadoId;
  final String? ticketSeleccionadoId;
  final int anchoTicketColumnas;
  final String filtroBusqueda;
  final String filtroExamenes;
  final bool sincronizando;
  final int solicitudFocoBusqueda;
  final String? avisoExito;
  final String? avisoError;
  final String? textoExportadoReciente;
  final ChoqueDeDatos? choqueDeDatos;

  /// Se dejó para después elegir entre los datos de aquí y los del servidor.
  final bool faltaElegirDatos;
  final int revision;

  String get usuarioIdActual => rolActivo == RolUsuario.dueno
      ? 'dueno-1'
      : (rolActivo == RolUsuario.instructor ? 'inst-1' : 'recepcion-1');

  const EstadoAppDoyang({
    required this.motor,
    this.mostrarInicio = true,
    required this.rolActivo,
    this.rolDeSesion,
    this.abrirOrganizarExamen = false,
    required this.seccionRecepcionIndex,
    required this.pestanaPadreIndex,
    required this.tutorSeleccionadoId,
    required this.hijoSeleccionadoId,
    this.ticketSeleccionadoId,
    required this.anchoTicketColumnas,
    required this.filtroBusqueda,
    required this.filtroExamenes,
    this.sincronizando = false,
    this.solicitudFocoBusqueda = 0,
    this.avisoExito,
    this.avisoError,
    this.textoExportadoReciente,
    this.choqueDeDatos,
    this.faltaElegirDatos = false,
    this.revision = 0,
  });

  static final TutorFamilia _tutorRespaldoVacio = TutorFamilia(
    id: 'tutor-vacio',
    academiaId: 'academia-vacia',
    nombreCompleto: 'Sin familias activas',
    telefonoWhatsapp: '-',
    correo: '-',
    parentesco: 'Tutor',
    bloqueadoArco: true,
    consentimiento: const ConsentimientoTutor(
      tutorId: 'tutor-vacio',
      declaracionPatriaPotestad: true,
      aceptoAvisoIntegral: true,
      consentimientoSaludExpreso: false,
      consentimientoFotoInterna: false,
      consentimientoPromociones: false,
      versionAviso: 'v2026.1',
      registradoEnIso: '2026-01-01T00:00:00Z',
    ),
  );

  /// BUG-011: Prioriza tutores activos no bloqueados por ARCO y jamás lanza `No element`.
  TutorFamilia get tutorActual {
    final activos = motor.tutores.where((t) => !t.bloqueadoArco).toList();
    final coincidenciaActiva =
        activos.where((t) => t.id == tutorSeleccionadoId);
    if (coincidenciaActiva.isNotEmpty) {
      return coincidenciaActiva.first;
    }
    if (activos.isNotEmpty) {
      return activos.first;
    }
    final cualquiera = motor.tutores.where((t) => t.id == tutorSeleccionadoId);
    if (cualquiera.isNotEmpty) {
      return cualquiera.first;
    }
    return motor.tutores.isNotEmpty ? motor.tutores.first : _tutorRespaldoVacio;
  }

  List<Alumno> get hijosTutorActual {
    if (tutorActual.id == _tutorRespaldoVacio.id) return const <Alumno>[];
    return motor.hijosDeTutor(
      tutorActual.id,
      incluirBloqueados: false,
    );
  }

  Alumno? get hijoActual {
    final hijos = hijosTutorActual;
    if (hijos.isEmpty) return null;
    final encontrados = hijos.where((h) => h.id == hijoSeleccionadoId);
    return encontrados.isNotEmpty ? encontrados.first : hijos.first;
  }

  TicketPago? get ticketActual {
    if (motor.tickets.isEmpty) return null;
    if (ticketSeleccionadoId != null) {
      final m = motor.tickets.where((t) => t.id == ticketSeleccionadoId);
      if (m.isNotEmpty) return m.first;
    }
    return motor.tickets.last;
  }

  EstadoAppDoyang copyWith({
    MotorDoyang? motor,
    bool? mostrarInicio,
    RolUsuario? rolActivo,
    RolUsuario? rolDeSesion,
    bool? abrirOrganizarExamen,
    bool limpiarRolDeSesion = false,
    int? seccionRecepcionIndex,
    int? pestanaPadreIndex,
    String? tutorSeleccionadoId,
    String? hijoSeleccionadoId,
    String? ticketSeleccionadoId,
    int? anchoTicketColumnas,
    String? filtroBusqueda,
    String? filtroExamenes,
    bool? sincronizando,
    int? solicitudFocoBusqueda,
    String? avisoExito,
    bool limpiarAvisoExito = false,
    String? avisoError,
    bool limpiarAvisoError = false,
    String? textoExportadoReciente,
    bool limpiarTextoExportado = false,
    ChoqueDeDatos? choqueDeDatos,
    bool limpiarChoque = false,
    bool? faltaElegirDatos,
  }) {
    return EstadoAppDoyang(
      motor: motor ?? this.motor,
      mostrarInicio: mostrarInicio ?? this.mostrarInicio,
      rolActivo: rolActivo ?? this.rolActivo,
      abrirOrganizarExamen: abrirOrganizarExamen ?? this.abrirOrganizarExamen,
      rolDeSesion:
          limpiarRolDeSesion ? null : (rolDeSesion ?? this.rolDeSesion),
      seccionRecepcionIndex:
          seccionRecepcionIndex ?? this.seccionRecepcionIndex,
      pestanaPadreIndex: pestanaPadreIndex ?? this.pestanaPadreIndex,
      tutorSeleccionadoId: tutorSeleccionadoId ?? this.tutorSeleccionadoId,
      hijoSeleccionadoId: hijoSeleccionadoId ?? this.hijoSeleccionadoId,
      ticketSeleccionadoId: ticketSeleccionadoId ?? this.ticketSeleccionadoId,
      anchoTicketColumnas: anchoTicketColumnas ?? this.anchoTicketColumnas,
      filtroBusqueda: filtroBusqueda ?? this.filtroBusqueda,
      filtroExamenes: filtroExamenes ?? this.filtroExamenes,
      sincronizando: sincronizando ?? this.sincronizando,
      solicitudFocoBusqueda:
          solicitudFocoBusqueda ?? this.solicitudFocoBusqueda,
      avisoExito:
          limpiarAvisoExito ? null : (avisoExito ?? this.avisoExito),
      avisoError:
          limpiarAvisoError ? null : (avisoError ?? this.avisoError),
      textoExportadoReciente: limpiarTextoExportado
          ? null
          : (textoExportadoReciente ?? this.textoExportadoReciente),
      choqueDeDatos:
          limpiarChoque ? null : (choqueDeDatos ?? this.choqueDeDatos),
      faltaElegirDatos: faltaElegirDatos ?? this.faltaElegirDatos,
      revision: revision + 1,
    );
  }
}

/// `true` en Mi Doyang Familia: solo acepta el QR de una familia.
final esAppFamiliaProvider = Provider<bool>((ref) => false);

class ControladorDoyang extends Notifier<EstadoAppDoyang> {
  late Future<void> _cargado;
  Future<void>? _sincronizacionEnCurso;

  /// Conexión con la que la vuelta automática no insiste: el servidor rechazó
  /// la contraseña (insistir bloquea la cuenta) o falta decidir un choque.
  ConfigBackendDoyang? _automaticaEnPausa;

  /// Termina cuando ya se abrió lo guardado en esta computadora.
  Future<void> get cargado => _cargado;

  @override
  EstadoAppDoyang build() {
    final motor = MotorDoyang.demo();
    final iniciarEnInicio = ref.watch(iniciarEnPantallaInicioProvider);
    _porLeer = true;
    _cargado = Future<void>.microtask(cargarDesdeAlmacen);
    ref.onDispose(() => _reintento?.cancel());
    if (ref.watch(sincronizacionAutomaticaProvider)) {
      final reloj = Timer.periodic(
        const Duration(seconds: 30),
        (_) {
          // La computadora siempre (como antes); un celular o tablet solo
          // mientras hace de recepción.
          final siempre =
              kIsWeb || defaultTargetPlatform == TargetPlatform.windows;
          if (siempre ||
              _esRecepcion(state.rolActivo) ||
              state.rolDeSesion == RolUsuario.tutor) {
            unawaited(sincronizarConServidorDoyang(silencioso: true));
          }
        },
      );
      ref.onDispose(reloj.cancel);
    }
    return EstadoAppDoyang(
      motor: motor,
      mostrarInicio: iniciarEnInicio,
      rolActivo: RolUsuario.dueno,
      seccionRecepcionIndex: 0,
      pestanaPadreIndex: 0,
      tutorSeleccionadoId: 'tutor-laura',
      hijoSeleccionadoId: 'alumno-mateo',
      ticketSeleccionadoId:
          motor.tickets.isNotEmpty ? motor.tickets.first.id : null,
      anchoTicketColumnas: 48,
      filtroBusqueda: '',
      filtroExamenes: 'todos',
    );
  }

  /// `true` si lo guardado reemplazó lo que había en pantalla. Solo hay una
  /// lectura a la vez: quien llegue a media lectura espera la misma.
  Future<bool> cargarDesdeAlmacen() => _lectura ??=
      _leerGuardado().whenComplete(() => _lectura = null);

  Future<bool>? _lectura;

  Future<bool> _leerGuardado() async {
    final almacen = ref.read(almacenDoyangProvider);
    const aviso = 'El archivo de datos de esta computadora estaba dañado. Se guardó '
        'una copia y, si hay servidor, los datos se traen de ahí.';
    final Map<String, dynamic>? json;
    try {
      json = await leerConReintentos(almacen);
    } on ArchivoDanadoException {
      _porLeer = false;
      if (ref.mounted) state = state.copyWith(avisoError: aviso);
      return false;
    } on Object catch (e) {
      _avisarQueNoSeAbrio(e);
      return false;
    }
    if (json == null || !ref.mounted) {
      _porLeer = false;
      if (ref.mounted) {
        await _restaurarSesionGuardadaSiExiste();
      }
      return false;
    }
    final MotorDoyang motor;
    try {
      motor = MotorDoyang.fromJson(json);
    } on Object {
      // Se entiende como JSON pero no como academia: se aparta, no se pisa.
      try {
        await almacen.apartarCopia();
      } on Object catch (e) {
        _avisarQueNoSeAbrio(e);
        return false;
      }
      _porLeer = false;
      if (ref.mounted) state = state.copyWith(avisoError: aviso);
      return false;
    }
    _porLeer = false;
    if (!ref.mounted) return false;
    try {
      // Un examen sin costo que antes quedó como pendiente ya se abre pagado.
      motor.promoverPendientesPagados(
        fechaIso: hoyIso(),
      );
    } on Object {
      // No debe impedir abrir: se vuelve a intentar con el siguiente cobro.
    }
    _ponerMotor(motor);
    await _restaurarSesionGuardadaSiExiste();
    return true;
  }

  Future<void> _restaurarSesionGuardadaSiExiste() async {
    final connNotifier = ref.read(conexionServidorProvider.notifier);
    await connNotifier.lista.catchError((Object _) {});
    if (!ref.mounted) return;
    final rolGuardado = connNotifier.rolDeSesionGuardado;
    final tutorGuardado = connNotifier.tutorIdGuardado;
    final tieneToken =
        (ref.read(conexionServidorProvider).tokenJwt ?? '').trim().isNotEmpty;
    if (tieneToken && rolGuardado != null) {
      entrarConRolDeSesion(rolGuardado, tutorId: tutorGuardado);
    }
  }

  void _avisarQueNoSeAbrio(Object e) {
    if (!ref.mounted) return;
    state = state.copyWith(
      avisoError: '$_noSeAbrio (${mensajeDeError(e)}). No registres nada '
          'todavía: cierra la app y vuelve a abrirla.',
    );
  }

  static const _noSeAbrio = 'No se pudo abrir lo guardado';
  static const _noSeGuardo = 'No se pudo guardar en esta computadora';

  /// Se registró algo sobre los datos de ejemplo y no se pudo guardar.
  bool _hayAlgoSinGuardar = false;

  /// Mientras se aparta una copia no se guarda encima de lo que se va a copiar.
  Future<void>? _apartando;

  /// Todavía no se lee lo guardado (o no se dejó leer). Lo que está en pantalla
  /// son los datos de ejemplo: no se guardan ni se suben.
  bool _porLeer = true;

  /// El último guardado falló: se vuelve a intentar solo.
  Timer? _reintento;

  /// `true` si ya se puede guardar. Si lo guardado por fin se deja leer, lo pone
  /// en pantalla en lugar de los datos de ejemplo.
  ///
  /// [guardando]: alguien registró algo sobre los datos de ejemplo. Si se
  /// reemplazan, hay que decirle que lo repita.
  Future<bool> _listoParaGuardar({bool guardando = false}) async {
    if (!_porLeer) return true;
    _hayAlgoSinGuardar |= guardando;
    final reemplazo = await cargarDesdeAlmacen();
    if (_porLeer || !ref.mounted) return false;
    if (!reemplazo) {
      _hayAlgoSinGuardar = false;
      return true;
    }
    if (_hayAlgoSinGuardar) {
      _hayAlgoSinGuardar = false;
      state = state.copyWith(
        limpiarAvisoExito: true,
        avisoError: 'Ya se abrieron los datos guardados. Lo último que hiciste no '
            'se guardó: vuelve a registrarlo.',
      );
    } else if (state.avisoError?.startsWith(_noSeAbrio) ?? false) {
      state = state.copyWith(limpiarAvisoError: true);
    }
    return !guardando;
  }

  /// Cambia todo el estado por [motor] y deja seleccionada a su primera familia.
  void _ponerMotor(MotorDoyang motor) {
    final tutores = motor.tutores.where((t) => !t.bloqueadoArco).toList();
    final tutorId = tutores.isNotEmpty
        ? tutores.first.id
        : (motor.tutores.isNotEmpty ? motor.tutores.first.id : 'tutor-laura');
    final hijos = motor.hijosDeTutor(tutorId, incluirBloqueados: false);
    state = state.copyWith(
      motor: motor,
      tutorSeleccionadoId: tutorId,
      hijoSeleccionadoId: hijos.isNotEmpty
          ? hijos.first.id
          : (motor.alumnosActivos.isNotEmpty
              ? motor.alumnosActivos.first.id
              : 'alumno-mateo'),
    );
  }

  void _persistir({
    String? exito,
    String? error,
    String? textoExportado,
    String? ticketId,
    String? tutorSeleccionadoId,
    String? hijoSeleccionadoId,
  }) {
    state = state.copyWith(
      tutorSeleccionadoId: tutorSeleccionadoId,
      hijoSeleccionadoId: hijoSeleccionadoId,
      ticketSeleccionadoId: ticketId ?? state.ticketSeleccionadoId,
      avisoExito: exito,
      limpiarAvisoExito: exito == null,
      avisoError: error,
      limpiarAvisoError: error == null,
      textoExportadoReciente: textoExportado,
    );
    unawaited(_guardarEnDisco());
  }

  Future<void> _guardarEnDisco() async {
    if (!await _listoParaGuardar(guardando: true) || !ref.mounted) return;
    await _apartando;
    if (!ref.mounted) return;
    try {
      await ref.read(almacenDoyangProvider).guardar(state.motor.toJson());
      _reintento?.cancel();
      if (ref.mounted && (state.avisoError?.startsWith(_noSeGuardo) ?? false)) {
        state = state.copyWith(limpiarAvisoError: true);
      }
    } on Object catch (e) {
      if (!ref.mounted) return;
      _reintento?.cancel();
      _reintento = Timer(
        const Duration(seconds: 10),
        () => unawaited(_guardarEnDisco()),
      );
      state = state.copyWith(
        avisoError: '$_noSeGuardo (${mensajeDeError(e)}). No la apagues y revisa el espacio en disco.',
      );
    }
  }

  void limpiarAvisos() {
    state = state.copyWith(
      limpiarAvisoExito: true,
      limpiarAvisoError: true,
    );
  }

  // ── Navegación y selectores de vista ────────────────────────────────────

  /// Papás e instructores con sesión no ven el tablero del dueño.
  bool get _sesionSinAccesoAdministrativo =>
      state.rolDeSesion == RolUsuario.tutor ||
      state.rolDeSesion == RolUsuario.instructor;

  /// Entra con el rol que dio el servidor (login, QR del instructor o link de
  /// la familia). Desde aquí ya no hay botones para cambiar de rol.
  void entrarConRolDeSesion(RolUsuario rol, {String? tutorId}) {
    final token = ref.read(conexionServidorProvider).tokenJwt;
    if (token != null && token.trim().isNotEmpty) {
      ref.read(conexionServidorProvider.notifier).guardarTokenSesion(
            token,
            rolDeSesion: rol,
            tutorId: tutorId,
          );
    }
    var nuevoTutor = state.tutorSeleccionadoId;
    var nuevoHijo = state.hijoSeleccionadoId;
    if (rol == RolUsuario.tutor && tutorId != null) {
      nuevoTutor = tutorId;
      final hijos = state.motor.hijosDeTutor(tutorId, incluirBloqueados: false);
      if (hijos.isNotEmpty) nuevoHijo = hijos.first.id;
    }
    state = state.copyWith(
      mostrarInicio: false,
      rolActivo: rol,
      rolDeSesion: rol,
      seccionRecepcionIndex: 0,
      pestanaPadreIndex: 0,
      tutorSeleccionadoId: nuevoTutor,
      hijoSeleccionadoId: nuevoHijo,
      limpiarAvisoExito: true,
      limpiarAvisoError: true,
    );
  }

  /// "Cambiar de usuario": cierra la sesión y vuelve a la entrada.
  void cerrarSesion() {
    ref.read(conexionServidorProvider.notifier).limpiarSesion();
    // El celular de una familia no se queda con los datos de sus hijos.
    final deFamilia = esVistaFamilia(state.motor);
    if (deFamilia) _ponerMotor(MotorDoyang.demo());
    state = state.copyWith(
      mostrarInicio: true,
      rolActivo: RolUsuario.dueno,
      limpiarRolDeSesion: true,
      limpiarAvisoExito: true,
      limpiarAvisoError: true,
    );
  }

  void irAInicio() {
    if (_sesionSinAccesoAdministrativo) return;
    state = state.copyWith(
      mostrarInicio: true,
      // Al volver de Tatami, Inicio se ve con el rol de la sesión.
      rolActivo: state.rolDeSesion,
      limpiarAvisoExito: true,
      limpiarAvisoError: true,
    );
  }

  void salirDeInicio() {
    state = state.copyWith(
      mostrarInicio: false,
      limpiarAvisoExito: true,
      limpiarAvisoError: true,
    );
  }

  void abrirRecepcionSeccion(
    int seccionIndex, {
    String? ticketId,
    String? tutorId,
    String? alumnoId,
  }) {
    if (_sesionSinAccesoAdministrativo) return;
    // Exámenes vive en Tatami (20 dic).
    if (seccionIndex == 2) return abrirOrganizarExamen();
    var nuevoTutor = tutorId ?? state.tutorSeleccionadoId;
    var nuevoHijo = alumnoId ?? state.hijoSeleccionadoId;
    if (tutorId != null && alumnoId == null) {
      final hijos = state.motor.hijosDeTutor(tutorId, incluirBloqueados: false);
      if (hijos.isNotEmpty) {
        nuevoHijo = hijos.first.id;
      }
    }
    state = state.copyWith(
      mostrarInicio: false,
      rolActivo: _rolOperativoAdmin,
      seccionRecepcionIndex: seccionIndex,
      tutorSeleccionadoId: nuevoTutor,
      hijoSeleccionadoId: nuevoHijo,
      ticketSeleccionadoId: ticketId ?? state.ticketSeleccionadoId,
      limpiarAvisoExito: true,
      limpiarAvisoError: true,
    );
  }

  void solicitarFocoBusqueda() {
    final seccionDestino = (state.seccionRecepcionIndex == 0 ||
            state.seccionRecepcionIndex == 1)
        ? state.seccionRecepcionIndex
        : 1;
    state = state.copyWith(
      mostrarInicio: false,
      seccionRecepcionIndex: seccionDestino,
      solicitudFocoBusqueda: state.solicitudFocoBusqueda + 1,
    );
  }

  void actualizarColorPrimarioRapido(String colorHex) {
    try {
      final actual = state.motor.academia;
      state.motor.actualizarAcademia(
        actual.copyWith(colorPrimarioHex: colorHex),
      );
      _persistir(exito: 'Color institucional actualizado.');
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
    }
  }

  void cambiarRolActivo(RolUsuario nuevoRol) {
    // Con sesión, el rol lo decide el servidor, no un botón. Dueño y recepción
    // también entran a Tatami: ahí se crean y organizan los exámenes.
    final rolSesion = state.rolDeSesion;
    if (rolSesion != null && nuevoRol != rolSesion) {
      final esAdmin = rolSesion == RolUsuario.dueno || rolSesion == RolUsuario.recepcion;
      if (!esAdmin || nuevoRol == RolUsuario.tutor) return;
    }
    state = state.copyWith(
      // Los menús piden "dueño"; con sesión de recepción sigue siendo recepción.
      rolActivo: nuevoRol == RolUsuario.dueno ? _rolOperativoAdmin : nuevoRol,
      limpiarAvisoExito: true,
      limpiarAvisoError: true,
    );
  }

  /// Abre Tatami › Exámenes › Crear y organizar.
  void abrirOrganizarExamen() {
    if (_sesionSinAccesoAdministrativo) return;
    state = state.copyWith(
      mostrarInicio: false,
      rolActivo: RolUsuario.instructor,
      abrirOrganizarExamen: true,
      limpiarAvisoExito: true,
      limpiarAvisoError: true,
    );
  }

  /// Tatami ya se abrió donde se pidió.
  void organizarExamenAbierto() =>
      state = state.copyWith(abrirOrganizarExamen: false);

  void cambiarSeccionRecepcion(int index) {
    if (index == 2) return abrirOrganizarExamen();
    state = state.copyWith(
      seccionRecepcionIndex: index,
      limpiarAvisoError: true,
    );
  }

  void cambiarPestanaPadre(int index) {
    state = state.copyWith(
      pestanaPadreIndex: index,
      limpiarAvisoError: true,
    );
  }

  void seleccionarTutor(String tutorId) {
    final hijos =
        state.motor.hijosDeTutor(tutorId, incluirBloqueados: false);
    state = state.copyWith(
      tutorSeleccionadoId: tutorId,
      hijoSeleccionadoId:
          hijos.isNotEmpty ? hijos.first.id : state.hijoSeleccionadoId,
    );
  }

  void seleccionarHijo(String alumnoId) {
    state = state.copyWith(hijoSeleccionadoId: alumnoId);
  }

  void seleccionarTicket(String ticketId) {
    state = state.copyWith(ticketSeleccionadoId: ticketId);
  }

  void cambiarAnchoTicket(int columnas) {
    state = state.copyWith(anchoTicketColumnas: columnas);
  }

  void actualizarFiltroBusqueda(String texto) {
    state = state.copyWith(filtroBusqueda: texto);
  }

  void actualizarFiltroExamenes(String filtro) {
    state = state.copyWith(filtroExamenes: filtro);
  }

  // ── M1 · Personalización de la academia y grados ─────────────────────────

  bool actualizarConfiguracionAcademia(AcademiaConfig nuevaConfig) {
    try {
      state.motor.actualizarAcademia(
        nuevaConfig,
        rolActor: RolUsuario.dueno,
      );
      _persistir(exito: 'Configuración del dojang actualizada con éxito.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool guardarGradoPersonalizado(GradoCinta grado) {
    try {
      state.motor.guardarGradoCinta(grado, rolActor: RolUsuario.dueno);
      _persistir(exito: 'Grado ${grado.codigo} (${grado.nombre}) guardado.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool eliminarGradoPersonalizado(String gradoId) {
    try {
      state.motor.eliminarGrado(gradoId);
      _persistir(exito: 'Grado eliminado del escalafón.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool guardarPaseDeLista({
    required String fechaDiaIso,
    required Map<String, EstadoAsistencia> estadosPorAlumnoId,
    Map<String, String>? grupoPorAlumnoId,
    Set<String> leidosConQr = const <String>{},
  }) {
    try {
      state.motor.guardarPaseDeLista(
        leidosConQr: leidosConQr,
        fechaDiaIso: fechaDiaIso,
        estadosPorAlumnoId: estadosPorAlumnoId,
        grupoPorAlumnoId: grupoPorAlumnoId,
        registradaPorUsuarioId: state.usuarioIdActual,
      );
      _persistir(exito: 'Pase de lista guardado (${estadosPorAlumnoId.length} alumnos).');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  // ── M2 · Alta de Familias, Alumnos, Privacidad LFPDPPP 2025 y Asistencia ─

  /// En la app de la familia, lo que pide sale en ese momento.
  void _mandarSiEsFamilia() {
    if (state.rolDeSesion == RolUsuario.tutor) {
      unawaited(sincronizarConServidorDoyang(silencioso: true));
    }
  }

  bool solicitarInscripcion({
    required String nombre,
    required String apellidos,
    required String fechaNacimiento,
    required SexoRama rama,
    required String gradoId,
    required bool patriaPotestad,
    required bool aceptoAviso,
    required bool consentimientoSalud,
    String? tipoSangre,
    String? alergias,
  }) {
    final tutor = state.tutorActual;
    final ok = _hacer(() {
      final s = state.motor.solicitarInscripcion(
        (id) => SolicitudInscripcion(
          id: id,
          creadaEnIso: ahoraIso(),
          tutorIdOpcional: tutor.id,
          nombreTutor: tutor.nombreCompleto,
          whatsappTutor: tutor.telefonoWhatsapp,
          correoTutor: tutor.correo,
          parentesco: tutor.parentesco,
          nombre: nombre.trim(),
          apellidos: apellidos.trim(),
          fechaNacimientoIso: diaDeTexto(fechaNacimiento) ?? '',
          rama: rama,
          gradoIdOpcional: gradoId,
          declaracionPatriaPotestad: patriaPotestad,
          aceptoAviso: aceptoAviso,
          consentimientoSalud: consentimientoSalud,
          tipoSangreOpcional: consentimientoSalud ? tipoSangre : null,
          alergiasOpcional: consentimientoSalud ? alergias : null,
        ),
      );
      return 'Se mandó la solicitud de ${s.nombreCompleto}. La academia te confirma.';
    });
    if (ok) _mandarSiEsFamilia();
    return ok;
  }

  void atenderSolicitud(String id, {required bool inscrita}) {
    state.motor.atenderSolicitud(id, inscrita: inscrita);
    _persistir(exito: inscrita ? null : 'Solicitud descartada.');
  }

  bool guardarProspecto({
    String? id,
    required String nombreContacto,
    required String whatsapp,
    String nombreInteresado = '',
    int? edad,
    required OrigenProspecto origen,
    String? fechaClaseIso,
    String? grupoId,
    String notas = '',
    required bool conocioAviso,
  }) =>
      _hacer(() {
        state.motor.guardarProspecto(
          id: id,
          nombreContacto: nombreContacto,
          whatsapp: whatsapp,
          nombreInteresado: nombreInteresado,
          edad: edad,
          origen: origen,
          fechaClaseIso: fechaClaseIso,
          grupoId: grupoId,
          notas: notas,
          conocioAviso: conocioAviso,
        );
        return 'Prospecto guardado';
      });

  bool marcarProspectoAsistio(String id) => _hacer(() {
        state.motor.marcarProspectoAsistio(id);
        return 'Anotado: vino a su clase';
      });

  bool cerrarProspecto(String id, {required bool inscrito}) => _hacer(() {
        state.motor.cerrarProspecto(id, inscrito: inscrito);
        return inscrito ? 'Alumno inscrito' : 'Se borraron sus datos';
      });

  bool guardarSaludFamilia({
    required String alumnoId,
    required Map<String, String?> salud,
    required bool autoriza,
  }) {
    final ok = _hacer(() {
      state.motor.actualizarSaludDesdeFamilia(
        alumnoId: alumnoId,
        salud: salud,
        autoriza: autoriza,
      );
      return 'Datos médicos guardados. Se mandan a la academia.';
    });
    if (ok) _mandarSiEsFamilia();
    return ok;
  }

  /// La familia (o el dueño, si se lo piden) retira el permiso: se borran los
  /// datos médicos de todos los hijos de ese tutor.
  bool retirarPermisoMedico(String tutorId) {
    final ok = _hacer(() {
      state.motor.revocarConsentimientoSaludTutor(
        tutorId,
        actorUsuarioId: state.esDueno ? state.usuarioIdActual : tutorId,
        rolActor: state.esDueno ? RolUsuario.dueno : state.rolActivo,
      );
      return 'Permiso retirado. Los datos médicos se borraron.';
    });
    if (ok) _mandarSiEsFamilia();
    return ok;
  }

  bool registrarFamiliaYAlumno({
    required String nombreTutor,
    required String telefonoWhatsapp,
    String? telefonoAlternoOpcional,
    required String correoTutor,
    required String parentesco,
    required bool declaracionPatriaPotestad,
    required bool aceptoAvisoIntegral,
    required bool consentimientoSaludExpreso,
    required bool consentimientoFotoInterna,
    required bool consentimientoPromociones,
    required String nombreAlumno,
    required String apellidosAlumno,
    required String fechaNacimientoIso,
    required SexoRama? sexoRama,
    required String? gradoActualId,
    required String horarioGrupo,
    required String fechaUltimoGradoIso,
    int asistenciasEnGradoActual = 0,
    String? tipoSangreOpcional,
    String? alergiasCuidadosOpcional,
    String? tipoSeguroOpcional,
    String? numeroSeguroOpcional,
    String? diagnosticoOpcional,
    String? infoMedicaImportanteOpcional,
    List<String> gruposIds = const <String>[],
    String? tutorExistenteId,
    int inscripcionCentavos = 0,
  }) {
    try {
      final motor = state.motor;
      final nacimiento = diaDeTexto(fechaNacimientoIso);
      final ultimoGrado = diaDeTexto(fechaUltimoGradoIso);
      if (nacimiento == null) {
        throw ArgumentError(
          'Escribe la fecha de nacimiento así: 15/08/2016 (día/mes/año).',
        );
      }
      if (ultimoGrado == null) {
        throw ArgumentError(
          'Escribe desde cuándo tiene su cinta así: 15/06/2026 (día/mes/año).',
        );
      }
      if (nacimiento.compareTo(hoyIso()) > 0) {
        throw ArgumentError('La fecha de nacimiento todavía no llega. Revisa el año.');
      }
      if (ultimoGrado.compareTo(hoyIso()) > 0) {
        throw ArgumentError('La fecha de su cinta todavía no llega. Revisa el año.');
      }
      if (ultimoGrado.compareTo(nacimiento) < 0) {
        throw ArgumentError('La fecha de su cinta es anterior a su nacimiento.');
      }
      if (gradoActualId == null || sexoRama == null) {
        throw ArgumentError('Elige la cinta actual y la rama del alumno.');
      }
      if (asistenciasEnGradoActual < 0) {
        throw ArgumentError('Escribe las clases en su cinta con números.');
      }
      final esHermano = tutorExistenteId != null && tutorExistenteId.isNotEmpty;
      if (!esHermano &&
          normalizarWhatsapp10Digitos(telefonoWhatsapp) == null) {
        throw ArgumentError('Escribe el WhatsApp del tutor a 10 dígitos.');
      }
      final alternoLimpio = (telefonoAlternoOpcional ?? '').trim();
      String? alternoNormalizado;
      if (!esHermano && alternoLimpio.isNotEmpty) {
        alternoNormalizado = normalizarWhatsapp10Digitos(alternoLimpio);
        if (alternoNormalizado == null) {
          throw ArgumentError(
            'El WhatsApp alterno debe tener exactamente 10 dígitos.',
          );
        }
      }
      late final TutorFamilia tutor;
      if (tutorExistenteId != null && tutorExistenteId.isNotEmpty) {
        final base = motor.obtenerTutorPorId(tutorExistenteId);
        final escribioSalud = (tipoSangreOpcional ?? '').trim().isNotEmpty ||
            (alergiasCuidadosOpcional ?? '').trim().isNotEmpty;
        if (escribioSalud && !consentimientoSaludExpreso) {
          throw ArgumentError(
            'Marca el consentimiento de salud de este alumno o deja vacíos esos datos.',
          );
        }
        // Lo que ya autorizó por sus otros hijos se conserva: no marcarlo aquí
        // no es retirarlo.
        tutor = base.copyWith(
          consentimiento: base.consentimiento.copyWith(
            declaracionPatriaPotestad: declaracionPatriaPotestad ||
                base.consentimiento.declaracionPatriaPotestad,
            aceptoAvisoIntegral: aceptoAvisoIntegral,
            consentimientoSaludExpreso: consentimientoSaludExpreso ||
                base.consentimiento.consentimientoSaludExpreso,
            consentimientoFotoInterna: consentimientoFotoInterna ||
                base.consentimiento.consentimientoFotoInterna,
            consentimientoPromociones: consentimientoPromociones ||
                base.consentimiento.consentimientoPromociones,
            versionAviso: _versionAviso,
            registradoEnIso: ahoraIso(),
          ),
        );
      } else {
        final nuevoTutorId = motor.nuevoIdDeFamilia('tutor');
        tutor = TutorFamilia(
          id: nuevoTutorId,
          academiaId: motor.academia.id,
          nombreCompleto: nombreTutor.trim(),
          telefonoWhatsapp:
              normalizarWhatsapp10Digitos(telefonoWhatsapp) ??
              telefonoWhatsapp.trim(),
          telefonoAlternoOpcional: alternoNormalizado,
          correo: correoTutor.trim(),
          parentesco: parentesco.trim(),
          consentimiento: ConsentimientoTutor(
            tutorId: nuevoTutorId,
            declaracionPatriaPotestad: declaracionPatriaPotestad,
            aceptoAvisoIntegral: aceptoAvisoIntegral,
            consentimientoSaludExpreso: consentimientoSaludExpreso,
            consentimientoFotoInterna: consentimientoFotoInterna,
            consentimientoPromociones: consentimientoPromociones,
            versionAviso: _versionAviso,
            registradoEnIso: ahoraIso(),
          ),
        );
      }

      final nuevoAlumnoId = motor.nuevoIdDeFamilia('alumno');
      final alumno = Alumno(
        id: nuevoAlumnoId,
        academiaId: motor.academia.id,
        tutorId: tutor.id,
        nombre: nombreAlumno.trim(),
        apellidos: apellidosAlumno.trim(),
        fechaNacimientoIso: nacimiento,
        sexoRama: sexoRama,
        gradoActualId: gradoActualId,
        fechaUltimoGradoIso: ultimoGrado,
        asistenciasEnGradoActual: asistenciasEnGradoActual,
        horarioGrupo: horarioGrupo.trim(),
        tipoSangreOpcional:
            (tipoSangreOpcional != null && tipoSangreOpcional.trim().isNotEmpty)
                ? tipoSangreOpcional.trim()
                : null,
        alergiasCuidadosOpcional: (alergiasCuidadosOpcional != null &&
                alergiasCuidadosOpcional.trim().isNotEmpty)
            ? alergiasCuidadosOpcional.trim()
            : null,
        tipoSeguroOpcional: (tipoSeguroOpcional != null &&
                tipoSeguroOpcional.trim().isNotEmpty)
            ? tipoSeguroOpcional.trim()
            : null,
        numeroSeguroOpcional: (numeroSeguroOpcional != null &&
                numeroSeguroOpcional.trim().isNotEmpty)
            ? numeroSeguroOpcional.trim()
            : null,
        diagnosticoOpcional: (diagnosticoOpcional != null &&
                diagnosticoOpcional.trim().isNotEmpty)
            ? diagnosticoOpcional.trim()
            : null,
        infoMedicaImportanteOpcional: (infoMedicaImportanteOpcional != null &&
                infoMedicaImportanteOpcional.trim().isNotEmpty)
            ? infoMedicaImportanteOpcional.trim()
            : null,
        telefonoEmergenciaOpcional: tutor.telefonoWhatsapp,
        codigoQr: 'DOYANG-QR-${nuevoAlumnoId.toUpperCase()}',
      );

      // Cada menor necesita su propia declaración, aunque la familia ya la haya
      // dado por otro hijo.
      if (alumno.esMenorDeEdad() && !declaracionPatriaPotestad) {
        throw ViolacionPrivacidadException(
          'Para alumnos menores de 18 años es obligatoria la declaración de patria potestad o tutela legal.',
        );
      }
      // Validar LFPDPPP 2025 antes de mutar el padrón para evitar tutores huérfanos.
      validarPrivacidadAlumno(alumno: alumno, tutor: tutor);
      motor.registrarTutor(tutor);
      motor.registrarAlumno(alumno);
      if (inscripcionCentavos > 0) {
        motor.agregarCargo(
          tutorId: tutor.id,
          alumnoId: alumno.id,
          tipo: TipoCargo.inscripcion,
          concepto: 'Inscripción · ${alumno.nombre}',
          montoCentavos: inscripcionCentavos,
        );
      }
      _persistir(
        tutorSeleccionadoId: tutor.id,
        hijoSeleccionadoId: alumno.id,
        exito:
            'Expediente de ${alumno.nombreCompleto} registrado conforme a LFPDPPP 2025.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool registrarAsistenciaAlumno({
    required String alumnoId,
    String? fechaDiaIso,
    MetodoAsistencia metodo = MetodoAsistencia.qr,
  }) {
    try {
      final asistencia = state.motor.registrarAsistencia(
        alumnoId: alumnoId,
        fechaDiaIso: fechaDiaIso ?? hoyIso(),
        metodo: metodo,
      );
      final alumno = state.motor.obtenerAlumnoPorId(alumnoId);
      _persistir(
        exito:
            'Asistencia registrada (${asistencia.metodo.name.toUpperCase()}) para ${alumno.nombreCompleto}.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  // ── M3 · Caja Offline-First, Mensualidades, Cobros y Tickets ─────────────

  void generarMensualidadesFamiliaSeleccionada({String? periodo}) {
    final periodoEfectivo = periodo ?? periodoActual();
    try {
      final generados = state.motor.generarMensualidadesFamilia(
        tutorId: state.tutorActual.id,
        periodo: periodoEfectivo,
      );
      _persistir(
        exito: generados.isEmpty
            ? 'Las mensualidades del periodo $periodoEfectivo ya estaban generadas.'
            : 'Se generaron ${generados.length} cargo(s) de mensualidad con descuento familiar.',
      );
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
    }
  }

  bool _hacer(String Function() accion) {
    try {
      final exito = accion();
      _persistir(exito: exito);
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool generarMensualidadesAcademia(String periodo) => _hacer(() {
        final n = state.motor.generarMensualidadesAcademia(periodo).length;
        return 'Se cargaron $n mensualidad(es).';
      });

  bool agregarCargo({
    required String tutorId,
    String? alumnoId,
    required TipoCargo tipo,
    required String concepto,
    required int montoCentavos,
  }) =>
      _hacer(() {
        final c = state.motor.agregarCargo(
          tutorId: tutorId,
          alumnoId: alumnoId,
          tipo: tipo,
          concepto: concepto,
          montoCentavos: montoCentavos,
        );
        return '${c.concepto}: ${formatearMxn(c.totalCentavos)} agregado a la cuenta.';
      });

  bool anularCargo({required String cargoId, required String motivo}) => _hacer(() {
        final c = state.motor.anularCargo(
          cargoId: cargoId,
          motivo: motivo,
          rolActor: _rolOperativoAdmin,
        );
        return 'Se anuló ${c.concepto}.';
      });

  bool cerrarCaja({
    required int fondoInicialCentavos,
    required int contadoCentavos,
    String nota = '',
  }) =>
      _hacer(() {
        final c = state.motor.cerrarCaja(
          fondoInicialCentavos: fondoInicialCentavos,
          contadoCentavos: contadoCentavos,
          nota: nota,
          cerradoPor: state.esDueno ? 'Dueño' : 'Recepción',
        );
        return c.diferenciaCentavos == 0
            ? 'Caja cerrada. El efectivo cuadra.'
            : 'Caja cerrada. ${c.diferenciaCentavos > 0 ? 'Sobran' : 'Faltan'} '
                '${formatearMxn(c.diferenciaCentavos.abs())}.';
      });

  bool darDeBajaAlumno({required String alumnoId, required String motivo}) =>
      _hacer(() {
        final a = state.motor.editarAlumno(
          alumnoId: alumnoId,
          activo: false,
          motivoBaja: motivo,
          actorNombre: state.motor.academia.nombre,
          rolActor: _rolOperativoAdmin,
        );
        return '${a.nombreCompleto} quedó inactivo. Está en Integrantes, en Inactivos.';
      });

  bool reactivarAlumno(String alumnoId) => _hacer(() {
        final a = state.motor.editarAlumno(
          alumnoId: alumnoId,
          activo: true,
          actorNombre: state.motor.academia.nombre,
          rolActor: _rolOperativoAdmin,
        );
        return '${a.nombreCompleto} está activo otra vez.';
      });

  void aplicarMoraVencidos({String? fechaCorteIso}) {
    final aplicados = state.motor.aplicarRecargosMora(
      fechaCorteIso: fechaCorteIso ?? hoyIso(),
    );
    _persistir(
      exito: 'Recargo por mora aplicado a $aplicados mensualidad(es) vencida(s).',
    );
  }

  TicketPago? cobrarCargos({
    required String tutorId,
    required Map<String, int> abonosPorCargoId,
    required MetodoPago metodoPago,
    String? referenciaPagoOpcional,
    int? recibidoCentavosOpcional,
    String? cobradoPorNombreOpcional,
  }) {
    try {
      final ticket = state.motor.registrarCobro(
        tutorId: tutorId,
        abonosPorCargoId: abonosPorCargoId,
        metodoPago: metodoPago,
        referenciaPagoOpcional: referenciaPagoOpcional,
        recibidoCentavosOpcional: recibidoCentavosOpcional,
        cobradoPorNombreOpcional: cobradoPorNombreOpcional ??
            (state.rolActivo == RolUsuario.dueno ? 'Dueño' : 'Recepción'),
      );
      final subio = _fraseDePromociones();
      _persistir(
        exito:
            'Ticket ${ticket.folio} emitido por ${formatearMxn(ticket.totalPagadoCentavos)}.'
            '${subio == null ? '' : ' $subio'}',
        ticketId: ticket.id,
      );
      return ticket;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return null;
    }
  }

  TicketPago? cobrarTodoFamiliaSeleccionada({
    MetodoPago metodoPago = MetodoPago.efectivo,
    String? referenciaPagoOpcional,
  }) {
    final tutor = state.tutorActual;
    final pendientes = state.motor.cargosPendientesTutor(tutor.id);
    if (pendientes.isEmpty) {
      _persistir(error: 'La familia seleccionada no tiene cargos por cobrar.');
      return null;
    }
    return cobrarCargos(
      tutorId: tutor.id,
      abonosPorCargoId: <String, int>{
        for (final c in pendientes) c.id: c.saldoCentavos,
      },
      metodoPago: metodoPago,
      referenciaPagoOpcional: referenciaPagoOpcional,
    );
  }

  bool cancelarTicketConReverso({
    required String ticketId,
    required String motivo,
  }) {
    try {
      final cancelado = state.motor.cancelarTicket(
        ticketId: ticketId,
        motivo: motivo,
        actorUsuarioId: 'dueno-1',
        rolActor: RolUsuario.dueno,
      );
      final hecho =
          'Ticket ${cancelado.folio} cancelado (${cancelado.folioReversoOpcional}).';
      final motor = state.motor;
      // El grado no se quita solo: cancelar un cobro suele ser para corregirlo.
      final yaSubieron = state.motor.inscripcionesExamen
          .where((i) =>
              motor.yaSubioConExamen(i) && cancelado.lineas.any((l) => l.cargoId == i.cargoId))
          .map((i) => motor.obtenerAlumnoPorId(i.alumnoId).nombreCompleto)
          .toList();
      _persistir(
        // Sí se canceló, así que no va como error: quien cobra lo repetiría.
        exito: yaSubieron.isEmpty
            ? hecho
            : yaSubieron.length == 1
                ? '$hecho ${yaSubieron.single} ya subió de grado con este pago y '
                    'conserva su cinta: cobra de nuevo su examen.'
                : '$hecho ${yaSubieron.join(', ')} ya subieron de grado con este '
                    'pago y conservan su cinta: cobra de nuevo sus exámenes.',
        ticketId: cancelado.id,
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  void sincronizarColaOutbox() {
    unawaited(sincronizarConServidorDoyang());
  }

  /// Guarda con qué servidor hablar y prueba de una vez. Regresa qué está mal,
  /// o `null` si quedó conectada.
  Future<String?> conectarConServidor({
    required String direccion,
    required String correo,
    required String password,
  }) async {
    final anterior = ref.read(conexionServidorProvider);
    final mal = ref.read(conexionServidorProvider.notifier).conectar(
          direccion: direccion,
          correo: correo,
          password: password,
        );
    if (mal != null) return mal;
    _automaticaEnPausa = null;
    final falla = await _probarConexion();
    if (falla == null) {
      unawaited(sincronizarConServidorDoyang());
    } else {
      ref.read(conexionServidorProvider.notifier).regresarA(anterior);
    }
    return falla;
  }

  Future<String?> _probarConexion() async {
    try {
      final token = await ref
          .read(clienteRedDoyangProvider)
          .iniciarSesionComputadora(ref.read(conexionServidorProvider));
      final rol = datosDeSesion(token).rol;
      if (rol == 'tutor') {
        return 'Esa cuenta es de una familia: entra desde la app Mi Doyang Familia.';
      }
      // Antes, una cuenta de recepción o de instructor quedaba como dueño.
      final rolLimitado = switch (rol) {
        'instructor' => RolUsuario.instructor,
        'recepcion' => RolUsuario.recepcion,
        _ => null,
      };
      ref.read(conexionServidorProvider.notifier).guardarTokenSesion(
            token,
            rolDeSesion:
                rolLimitado ?? (rol == 'dueno' ? RolUsuario.dueno : null),
          );
      if (rolLimitado != null) entrarConRolDeSesion(rolLimitado);
      return null;
    } on Object catch (e) {
      return mensajeDeError(e);
    }
  }

  /// Inicia sesión en este dispositivo escaneando o pegando el código QR
  /// generado desde otra cuenta con sesión iniciada.
  Future<String?> conectarConQr(
    String textoQr, {
    String? nombreDispositivo,
  }) async {
    final limpio = textoQr.trim();
    if (limpio.isEmpty) {
      return 'Escanea el código QR o pega el enlace de vinculación.';
    }
    final appFamilia = ref.read(esAppFamiliaProvider);
    const noEsAqui = 'Ese QR es de una familia: ábrelo en Mi Doyang Familia.';
    // Se revisa antes de canjearlo, porque solo sirve una vez.
    if (!appFamilia && EnlaceEntrada.esDeFamilia(limpio)) return noEsAqui;
    final enlace = EnlaceEntrada.leer(limpio) ??
        EnlaceEntrada(
          servidor: ConfigBackendDoyang.servidorFijoPorDefecto,
          codigo: limpio,
        );
    final anterior = ref.read(conexionServidorProvider);
    try {
      final res = await ref
          .read(clienteRedDoyangProvider)
          .vincularDispositivoConQr(
            enlace,
            // Con este nombre lo busca el dueño si se pierde.
            nombreDispositivo: nombreDispositivo ??
                (kIsWeb
                    ? 'Navegador'
                    : switch (defaultTargetPlatform) {
                        TargetPlatform.android => 'Celular o tablet Android',
                        TargetPlatform.iOS => 'iPhone o iPad',
                        _ => 'Computadora',
                      }),
          );
      if (appFamilia != (res.rol == 'tutor')) {
        return appFamilia
            ? 'Ese QR no es de una familia. Pide el tuyo en recepción.'
            : noEsAqui;
      }
      final mal = ref
          .read(conexionServidorProvider.notifier)
          .establecerSesionPorQr(
            direccion: enlace.servidor,
            tokenJwt: res.token,
          );
      if (mal != null) {
        ref.read(conexionServidorProvider.notifier).regresarA(anterior);
        return mal;
      }
      // El aparato queda con el rol que dio el QR (antes todo quedaba como
      // dueño) y lo recuerda al volver a abrir la app.
      final rolQr = switch (res.rol) {
        'dueno' => RolUsuario.dueno,
        'instructor' => RolUsuario.instructor,
        'recepcion' => RolUsuario.recepcion,
        'tutor' => RolUsuario.tutor,
        _ => null,
      };
      if (rolQr != null) {
        ref
            .read(conexionServidorProvider.notifier)
            .guardarTokenSesion(res.token, rolDeSesion: rolQr);
        entrarConRolDeSesion(
          rolQr,
          tutorId: rolQr == RolUsuario.tutor
              ? datosDeSesion(res.token).usuarioId.replaceFirst('tutor:', '')
              : null,
        );
      }
      _automaticaEnPausa = null;
      unawaited(sincronizarConServidorDoyang());
      return null;
    } on Object catch (e) {
      ref.read(conexionServidorProvider.notifier).regresarA(anterior);
      return mensajeDeError(e);
    }
  }

  /// Genera un código QR de un solo uso desde una cuenta ya iniciada para
  /// enlazar otro dispositivo (celular, tablet o computadora).
  Future<({EnlaceEntrada enlace, String expiraEnIso, String rol})>
      generarQrDispositivo({
    String rolDestino = 'recepcion',
    String? instructorUsuarioId,
    String? tutorId,
  }) =>
          _conSesion(
            (cliente, config, token) => cliente.pedirQrDispositivo(
              config,
              token,
              rolDestino: rolDestino,
              instructorUsuarioId: instructorUsuarioId,
              tutorId: tutorId,
            ),
          );

  Future<List<CuentaAcademia>> traerCuentas() =>
      _conSesion((cliente, config, token) => cliente.cuentas(config, token));

  Future<void> crearCuenta({
    required String nombre,
    required String correo,
    required String rol,
    required String password,
  }) =>
      _conSesion(
        (cliente, config, token) => cliente.crearCuenta(
          config,
          token,
          nombre: nombre,
          correo: correo,
          rol: rol,
          password: password,
        ),
      );

  /// Activa, desactiva, cambia la contraseña o, sin nada de eso, saca a la
  /// cuenta de todos sus aparatos.
  Future<void> cambiarCuenta(String cuentaId, {bool? activo, String? password}) =>
      _conSesion((cliente, config, token) async {
        final nuevo = await cliente.cambiarCuenta(
          config,
          token,
          cuentaId: cuentaId,
          activo: activo,
          password: password,
        );
        if (nuevo != null && ref.mounted) {
          ref.read(conexionServidorProvider.notifier).guardarTokenSesion(nuevo);
        }
      });

  Future<List<AparatoEnlazado>> traerAparatos() =>
      _conSesion((cliente, config, token) => cliente.aparatos(config, token));

  Future<void> desvincularAparato(String id) => _conSesion(
        (cliente, config, token) => cliente.desvincularAparato(config, token, id),
      );

  Future<void> cambiarPasswordPropia({
    required String actual,
    required String nueva,
  }) =>
      _conSesion((cliente, config, token) async {
        final nuevo = await cliente.cambiarPasswordPropia(
          config,
          token,
          actual: actual,
          nueva: nueva,
        );
        if (ref.mounted) {
          ref.read(conexionServidorProvider.notifier).guardarTokenSesion(nuevo);
        }
      });

  Future<String> crearCodigoRecuperacion(String actual) => _conSesion(
        (cliente, config, token) =>
            cliente.crearCodigoRecuperacion(config, token, actual: actual),
      );

  /// `null` si la contraseña quedó cambiada; si no, qué pasó.
  Future<String?> recuperarPassword({
    required String direccion,
    required String correo,
    required String codigo,
    required String nueva,
  }) async {
    final apiUrl = ConexionServidor.normalizarDireccion(direccion);
    if (apiUrl == null) return 'Revisa la dirección del servidor.';
    try {
      await ref.read(clienteRedDoyangProvider).recuperarPassword(
            apiUrl,
            correo: correo,
            codigo: codigo,
            nueva: nueva,
          );
      return null;
    } on ErrorRedDoyang catch (e) {
      return e.estado == 404 || e.estado == 401
          ? 'Este servidor todavía no recupera contraseñas desde la app.'
          : mensajeDeError(e);
    } on Object catch (e) {
      return mensajeDeError(e);
    }
  }

  Future<T> _conSesion<T>(
    Future<T> Function(ClienteRedDoyang, ConfigBackendDoyang, String) pedir,
  ) async {
    await ref.read(conexionServidorProvider.notifier).lista;
    final config = ref.read(conexionServidorProvider);
    if (!config.estaConfigurado) {
      throw const ErrorRedDoyang(
        'Inicia sesión primero con tu correo y contraseña.',
      );
    }
    final cliente = ref.read(clienteRedDoyangProvider);
    try {
      final token = await cliente.iniciarSesionComputadora(config);
      return await pedir(cliente, config, token);
    } on ErrorRedDoyang catch (e) {
      // Sesión vencida: se olvida para que la app pida entrar otra vez.
      if (e.estado == 401 && config.password.isEmpty) {
        ref.read(conexionServidorProvider.notifier).limpiarSesion();
      }
      rethrow;
    }
  }

  /// BUG-008: Candado anti-reentrada `sincronizando` y separación real entre éxito y rechazo HTTP.
  ///
  /// Ida y vuelta con el servidor de la academia:
  /// 1. revisa que sea el mismo servidor de siempre (o uno sin datos);
  /// 2. sube lo que hizo esta computadora y su estado completo;
  /// 3. trae lo que mandaron tablets y celulares (calificaciones y firmas del
  ///    sinodal, asistencias) y lo aplica;
  /// 4. si llegó algo, vuelve a subir el estado para que todos lo vean.
  ///
  /// [silencioso]: la vuelta automática de cada 30 segundos solo avisa cuando
  /// llega algo o cuando el servidor rechaza algo, no cada vez.
  Future<void> sincronizarConServidorDoyang({bool silencioso = false}) async {
    if (state.sincronizando) return;
    if (!silencioso) state = state.copyWith(sincronizando: true);
    if (_sincronizacionEnCurso != null) {
      await _sincronizacionEnCurso;
      if (!ref.mounted) return;
      if (silencioso) return;
    }
    final tarea = _sincronizar(silencioso);
    _sincronizacionEnCurso = tarea;
    try {
      await tarea;
    } finally {
      if (identical(_sincronizacionEnCurso, tarea)) _sincronizacionEnCurso = null;
      if (ref.mounted && !silencioso) state = state.copyWith(sincronizando: false);
    }
  }

  Future<void> _sincronizar(bool silencioso) async {
    await _cargado;
    if (!ref.mounted || !await _listoParaGuardar() || !ref.mounted) return;
    await ref.read(conexionServidorProvider.notifier).lista;
    if (!ref.mounted) return;
    final config = ref.read(conexionServidorProvider);
    if (!config.estaConfigurado) {
      if (!silencioso) {
        _persistir(
          error: 'Esta computadora no está conectada a un servidor. Todo se guarda '
              'aquí; para usar tablets toca "Conectar servidor".',
        );
      }
      return;
    }
    // Con la pregunta en pantalla no se hace nada hasta que la contesten.
    if (state.choqueDeDatos != null ||
        (silencioso && identical(config, _automaticaEnPausa))) {
      return;
    }
    final cliente = ref.read(clienteRedDoyangProvider);
    if (state.rolDeSesion == RolUsuario.instructor ||
        state.rolDeSesion == RolUsuario.tutor) {
      return _sincronizarRecortado(
        cliente,
        config,
        silencioso,
        familia: state.rolDeSesion == RolUsuario.tutor,
      );
    }
    final pendientes =
        state.motor.colaOutbox.where((e) => !e.sincronizado).length;
    var resultado = const ResultadoCambiosRemotos(
      aplicados: 0,
      omitidos: <CambioOmitido>[],
      firmas: <ResultadoFirmaBloque>[],
      ultimaSecuencia: 0,
    );
    final rechazos = <RechazoEnvio>[];
    String? falla;
    try {
      final token = await cliente.iniciarSesionComputadora(config);
      _automaticaEnPausa = null;
      if (!await _mismoServidor(cliente, config, token)) return;
      if (state.faltaElegirDatos) state = state.copyWith(faltaElegirDatos: false);
      final motor = state.motor;
      await _asegurarPrefijo(cliente, config, token);
      // Primero lo pendiente, luego lo de los demás y al final el estado ya junto.
      rechazos.addAll(
        await cliente.subirEstado(config, token, motor, conEstado: false),
      );
      for (var vuelta = 0; vuelta < 100; vuelta++) {
        final paquete = await cliente.traerCambios(
          config,
          token,
          desde: motor.ultimaSecuenciaCambiosRemotos,
        );
        if (paquete.cambios.isEmpty) break;
        final r = motor.aplicarCambiosRemotos(paquete.cambios);
        resultado = ResultadoCambiosRemotos(
          aplicados: resultado.aplicados + r.aplicados,
          omitidos: <CambioOmitido>[...resultado.omitidos, ...r.omitidos],
          firmas: <ResultadoFirmaBloque>[...resultado.firmas, ...r.firmas],
          ultimaSecuencia: r.ultimaSecuencia,
          avisos: <String>[...resultado.avisos, ...r.avisos],
        );
        if (!paquete.hayMas) break;
      }
      rechazos.addAll(await cliente.subirEstado(config, token, motor));
    } on ErrorRedDoyang catch (e) {
      // Lo que ya se aplicó se avisa abajo aunque lo último haya fallado.
      if (e.estado == 401) _automaticaEnPausa = config;
      if (!(silencioso && e.sinConexion)) {
        falla = e.sinConexion ? 'Sin conexión con el servidor.' : e.mensaje;
      }
    } on Object catch (e) {
      falla = 'No se pudo sincronizar: ${mensajeDeError(e)}';
    }
    if (!ref.mounted) return;

    final partes = <String>[
      ?resultado.resumen,
      ?_fraseDePromociones(),
      if (rechazos.isNotEmpty)
        rechazos.length == 1
            ? 'El servidor no aceptó 1 operación: ${rechazos.first.motivo}.'
            : 'El servidor no aceptó ${rechazos.length} operaciones '
                '(la primera: ${rechazos.first.motivo}).',
      if (falla != null) '$falla Todo sigue guardado en esta computadora.',
    ];
    final atencion =
        falla != null || rechazos.isNotEmpty || resultado.necesitaAtencion;
    if (partes.isNotEmpty) {
      final texto = partes.join(' ');
      _persistir(exito: atencion ? null : texto, error: atencion ? texto : null);
    } else if (!silencioso) {
      _persistir(
        exito: pendientes == 0
            ? 'Todo está al día con el servidor de la academia.'
            : 'Sincronizado con el servidor: $pendientes operación(es) enviadas.',
      );
    } else {
      // Sin nada que avisar no se tocan los mensajes que haya en pantalla.
      await _guardarEnDisco();
      // Para que la pantalla deje de decir que falta subir lo que ya subió.
      if (ref.mounted && pendientes > 0) state = state.copyWith();
    }
  }

  static const _eventosInstructorPorEnvio = 200;

  /// El instructor manda su pase de lista y sus calificaciones; la familia, sus
  /// solicitudes. Los dos bajan lo que les toca ver y nunca suben el estado
  /// completo: su copia está recortada.
  Future<void> _sincronizarRecortado(
    ClienteRedDoyang cliente,
    ConfigBackendDoyang config,
    bool silencioso, {
    required bool familia,
  }) async {
    var enviados = 0;
    final rechazos = <RechazoEnvio>[];
    String? falla;
    try {
      final token = await cliente.iniciarSesionComputadora(config);
      _automaticaEnPausa = null;
      final datos = datosDeSesion(token);
      final sesion = SesionDispositivo(
        servidor: config.apiUrl,
        token: token,
        dispositivoId: '',
        rol: familia ? 'tutor' : 'instructor',
        nombre: '',
        academiaId: datos.academiaId,
      );
      final propia = (familia ? identidadVistaFamilia : identidadVistaInstructor)(
        datos.academiaId,
        datos.usuarioId,
      );
      final esSuya = state.motor.identidadServidorOpcional == propia;
      if (!esSuya &&
          !_sinEstrenar(state.motor) &&
          state.motor.colaOutbox.any((e) => !e.sincronizado)) {
        throw const ErrorRedDoyang(
          'Este aparato tiene datos de otra cuenta sin enviar. Entra con esa '
          'cuenta y sincroniza antes de usarlo con esta.',
          estado: 409,
        );
      }
      if (esSuya) {
        final motor = state.motor;
        while (true) {
          final lote = motor.colaOutbox
              .where((e) => !e.sincronizado)
              .take(_eventosInstructorPorEnvio)
              .toList();
          if (lote.isEmpty) break;
          final r = await cliente.enviarEventos(sesion, lote);
          motor.marcarOutboxSincronizado(idsEventos: r.aceptados);
          for (final x in r.rechazados) {
            motor.apartarEventoRechazado(x.id, x.motivo);
          }
          enviados += r.aceptados.length;
          rechazos.addAll(r.rechazados);
          if (r.aceptados.isEmpty && r.rechazados.isEmpty) break;
        }
        motor.limpiarOutboxConfirmado();
      }
      final vista = await cliente.miVista(sesion);
      if (!ref.mounted) return;
      final actual = state.motor;
      // Lo marcado mientras llegaba la respuesta se manda en la siguiente vuelta.
      if (!esSuya || !actual.colaOutbox.any((e) => !e.sincronizado)) {
        if (familia && (vista['tutores'] as List<dynamic>? ?? const <dynamic>[]).isEmpty) {
          throw const ErrorRedDoyang(
            'Tu familia ya no aparece en la academia. Pregunta en recepción.',
            estado: 404,
          );
        }
        final nuevo = (familia ? motorDesdeVistaFamilia : motorDesdeVistaInstructor)(
          vista,
          academiaId: datos.academiaId,
          usuarioId: datos.usuarioId,
          prefijo: esSuya ? actual.prefijoAparato : _prefijoAlAzar(familia ? 'FAM' : 'INS'),
          secuenciaInterna: esSuya ? actual.secuenciaInterna : 100,
          enviados: esSuya ? actual.colaOutbox : const <EventoOutbox>[],
        );
        if (!esSuya) {
          final aqui = jsonEncode(actual.toJson());
          await ref.read(almacenDoyangProvider).apartarCopia();
          if (!ref.mounted) return;
          if (jsonEncode(state.motor.toJson()) != aqui) {
            throw StateError('se registró algo mientras llegaban los datos');
          }
        }
        final hijo = state.hijoSeleccionadoId;
        _ponerMotor(nuevo);
        if (familia && nuevo.alumnos.any((a) => a.id == hijo)) {
          state = state.copyWith(hijoSeleccionadoId: hijo);
        }
      }
    } on ErrorRedDoyang catch (e) {
      if (e.estado == 401) _automaticaEnPausa = config;
      if (!(silencioso && e.sinConexion)) {
        falla = e.sinConexion ? 'Sin conexión con el servidor.' : e.mensaje;
      }
    } on Object catch (e) {
      falla = 'No se pudo sincronizar: ${mensajeDeError(e)}';
    }
    if (!ref.mounted) return;
    if (falla != null || rechazos.isNotEmpty) {
      _persistir(
        error: <String>[
          if (rechazos.isNotEmpty)
            'El servidor no aceptó ${rechazos.length} cambio(s): '
                '${rechazos.first.motivo}.',
          if (falla != null) '$falla Lo registrado sigue guardado en este aparato.',
        ].join(' '),
      );
    } else if (!silencioso) {
      _persistir(
        exito: enviados == 0
            ? 'Todo está al día con la academia.'
            : 'Se enviaron $enviados cambio(s) a la academia.',
      );
    } else {
      await _guardarEnDisco();
      if (ref.mounted) state = state.copyWith();
    }
  }

  /// Al azar: los ids de dos celulares no pueden repetirse.
  static String _prefijoAlAzar(String inicio) {
    const letras = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final azar = math.Random.secure();
    return '$inicio${List<String>.generate(8, (_) => letras[azar.nextInt(letras.length)]).join()}';
  }

  static bool _esRecepcion(RolUsuario rol) =>
      rol == RolUsuario.dueno || rol == RolUsuario.recepcion;

  /// La primera vez que este aparato se junta con el servidor pide su propio
  /// prefijo, para que sus folios nunca choquen con los de otra caja. Un
  /// servidor de antes (sin prefijos) se deja como estaba.
  Future<void> _asegurarPrefijo(
    ClienteRedDoyang cliente,
    ConfigBackendDoyang config,
    String token,
  ) async {
    final motor = state.motor;
    if (motor.prefijoApartado) return;
    // La nube antes regresaba el mismo prefijo a todos: se vuelve a pedir una
    // vez. El servidor local siempre los apartó.
    final deAntes = motor.prefijoAparatoOpcional;
    if (deAntes != null && !ClienteRedDoyang.esServidorNube(config.apiUrl)) return;
    final sugerido = (deAntes ?? ref.read(prefijoSugeridoProvider)(motor))
        .trim()
        .toUpperCase();
    // Con la cola de envíos se sabe si este aparato ya emitió con ese prefijo:
    // los datos traídos del servidor llegan con la cola vacía.
    final yaLoUsaba = deAntes != null ||
        motor.colaOutbox.any((e) => e.id.startsWith('outbox-$sugerido-'));
    try {
      final r = await cliente.pedirPrefijoAparato(
        config,
        token,
        sugerido: sugerido,
        yaLoUsaba: yaLoUsaba,
      );
      if (!identical(state.motor, motor)) return;
      motor.asignarPrefijoAparato(r.prefijo, apartado: r.apartado);
    } on ErrorRedDoyang catch (e) {
      if (e.estado != 404) rethrow;
    }
  }

  /// Quién subió solo al pagar o al completarse su calificación.
  String? _fraseDePromociones() {
    final subieron = state.motor.tomarPromocionesRecientes();
    if (subieron.isEmpty) return null;
    final nombres = subieron
        .map((i) => state.motor.obtenerAlumnoPorId(i.alumnoId).nombreCompleto)
        .join(', ');
    return subieron.length == 1
        ? '$nombres subió de grado.'
        : 'Subieron de grado: $nombres.';
  }

  /// Evita el peor error posible: que una computadora recién instalada (o con
  /// otros datos) borre lo que ya tiene el servidor de la academia.
  ///
  /// `false` = no seguir: hay que decidir en pantalla con qué datos quedarse.
  Future<bool> _mismoServidor(
    ClienteRedDoyang cliente,
    ConfigBackendDoyang config,
    String token,
  ) async {
    final motor = state.motor;
    final paquete = await cliente.traerCambios(
      config,
      token,
      desde: motor.ultimaSecuenciaCambiosRemotos,
    );
    final identidad = paquete.identidadServidor;
    if (esVistaInstructor(motor) || esVistaFamilia(motor)) {
      // Aquí entró antes un instructor: su copia está recortada y nunca debe
      // reemplazar los datos completos del servidor.
      if (motor.colaOutbox.any((e) => !e.sincronizado)) {
        await cliente.subirEstado(config, token, motor, conEstado: false);
      }
      final completo =
          await cliente.traerEstado(config, token, motor.academia.id);
      if (!ref.mounted) return false;
      if (completo == null) {
        throw const ErrorRedDoyang(
          'El servidor todavía no tiene los datos de la academia. Sincroniza '
          'primero la computadora de recepción.',
          estado: 409,
        );
      }
      await _adoptar(completo, identidad);
      return ref.mounted;
    }
    // La identidad cambia cuando alguien empieza sin datos de ejemplo. Si fue
    // este equipo, sigue siendo su servidor; los demás tienen que elegir.
    final esElMismo = identidad == motor.identidadServidorOpcional ||
        (_baseDe(identidad) == _baseDe(motor.identidadServidorOpcional ?? '') &&
            _comienzoDe(identidad) == motor.empezadoEnIsoOpcional);
    if (identidad.isNotEmpty && esElMismo) {
      motor.identidadServidorOpcional = identidad;
      final actual = paquete.secuenciaActual;
      final local = motor.ultimaSecuenciaCambiosRemotos;
      final ultimoId = motor.ultimoCambioRemotoIdOpcional;
      if (actual != null &&
          (actual < local || (ultimoId != null && ultimoId != paquete.idEnDesde))) {
        // Es el mismo servidor, pero se restauró de un respaldo: sus números se
        // repiten con otros cambios. Se regresa a lo que esta computadora ya
        // tenía cuando se hizo el respaldo; lo ya recibido no se repite.
        final remoto = await cliente.traerEstado(config, token, motor.academia.id);
        motor.volverASecuencia(
          math.min(math.min(actual, local), _secuenciaDe(remoto)),
        );
      } else {
        motor.ultimoCambioRemotoIdOpcional ??= paquete.idEnDesde;
      }
      if (_comienzoDe(identidad) == null) {
        return _saltarLoDeEjemplo(cliente, config, token, identidad);
      }
      return true;
    }
    final remoto = await cliente.traerEstado(config, token, motor.academia.id);
    if (!ref.mounted) return false;
    if (remoto == null) {
      motor.ligarAServidor(identidad, desde: 0);
      return true;
    }
    if (_yaContiene(motor, remoto)) {
      // Se sigue desde donde iba la última vez que se subió a este servidor.
      motor.ligarAServidor(
        identidad,
        desde: _secuenciaDe(remoto),
      );
      return true;
    }
    if (_sinEstrenar(motor)) {
      await _adoptar(remoto, identidad);
      if (!ref.mounted) return false;
      _persistir(
        exito: 'Se trajeron los datos de la academia desde el servidor.',
      );
      return true;
    }
    _preguntarConCualesDatos(identidad, remoto);
    return false;
  }

  /// Si aquí ya se quitaron los datos de ejemplo y el servidor todavía los
  /// tiene, los cambios que guarda son de antes: se dan por vistos sin aplicar.
  /// Se mira el estado y no la identidad, porque un servidor sin actualizar
  /// nunca la cambia y se perderían calificaciones.
  ///
  /// `false` = otro aparato empezó de nuevo o restauró un respaldo después que
  /// este: hay que decidir con qué datos quedarse.
  Future<bool> _saltarLoDeEjemplo(
    ClienteRedDoyang cliente,
    ConfigBackendDoyang config,
    String token,
    String identidad,
  ) async {
    final motor = state.motor;
    final aqui = motor.empezadoEnIsoOpcional;
    if (aqui == null) return true;
    final remoto = await cliente.traerEstado(config, token, motor.academia.id);
    if (!ref.mounted) return false;
    final alla = remoto?['empezadoEnIsoOpcional'];
    if (remoto == null || alla == aqui) return true;
    if (alla is String && alla.compareTo(aqui) > 0) {
      _preguntarConCualesDatos(identidad, remoto);
      return false;
    }
    for (var hayMas = true; hayMas;) {
      final paquete = await cliente.traerCambios(
        config,
        token,
        desde: motor.ultimaSecuenciaCambiosRemotos,
      );
      motor.saltarCambiosRemotos(paquete.cambios);
      hayMas = paquete.hayMas && paquete.cambios.isNotEmpty;
    }
    return true;
  }

  void _preguntarConCualesDatos(String identidad, Map<String, dynamic> remoto) {
    state = state.copyWith(
      choqueDeDatos: ChoqueDeDatos(
        identidadServidor: identidad,
        estadoServidor: remoto,
        alumnosServidor: MotorDoyang.fromJson(remoto).alumnosActivos.length,
        alumnosAqui: state.motor.alumnosActivos.length,
      ),
    );
  }

  static String _baseDe(String identidad) => identidad.split('#').first;

  static String? _comienzoDe(String identidad) =>
      identidad.contains('#') ? identidad.substring(identidad.indexOf('#') + 1) : null;

  static int _secuenciaDe(Map<String, dynamic>? estado) =>
      (estado?['ultimaSecuenciaCambiosRemotos'] as num?)?.toInt() ?? 0;

  /// Nadie ha registrado nada: son los datos de ejemplo tal como vienen.
  static bool _sinEstrenar(MotorDoyang motor) =>
      jsonEncode(motor.toJson()) == jsonEncode(MotorDoyang.demo().toJson());

  /// Todo lo que tiene el servidor también está aquí, e igual, así que subir no
  /// borra nada. No basta comparar ids: son consecutivos, y dos computadoras con
  /// alumnos distintos usan los mismos.
  static bool _yaContiene(MotorDoyang motor, Map<String, dynamic> remoto) {
    // Los datos de ejemplo nunca ganan sobre lo que ya tenga el servidor.
    if (_sinEstrenar(motor)) return false;
    // Estos cambian solos en cada computadora y no son datos de la academia.
    const propios = <String>{
      'colaOutbox',
      'cambiosOmitidos',
      'secuenciaInterna',
      'ultimaSecuenciaCambiosRemotos',
      'ultimoCambioRemotoIdOpcional',
      'idsCambiosRemotos',
      'identidadServidorOpcional',
    };
    final local = motor.toJson();
    return remoto.keys.where((c) => !propios.contains(c)).every((campo) {
      final alla = remoto[campo];
      final aqui = local[campo];
      if (alla is! List) return _canonico(alla) == _canonico(aqui);
      if (aqui is! List) return alla.isEmpty;
      return aqui.map(_canonico).toSet().containsAll(alla.map(_canonico));
    });
  }

  /// El mismo texto para los mismos datos, sin importar el orden de las llaves
  /// ni si un 7 viene como 7.0.
  static String _canonico(Object? x) => switch (x) {
        final Map<dynamic, dynamic> m => '{${(m.entries.where((e) => e.value != null).map((e) => '${jsonEncode('${e.key}')}:${_canonico(e.value)}').toList()..sort()).join(',')}}',
        final List<dynamic> l => '[${l.map(_canonico).join(',')}]',
        final num n => '${n.toDouble()}',
        _ => jsonEncode(x),
      };

  /// [aqui]: cómo estaban los datos de aquí cuando se decidió cambiarlos. Si
  /// alguien registró algo mientras tanto, no se descarta sin avisar.
  Future<void> _adoptar(
    Map<String, dynamic> remoto,
    String identidad, {
    String? aqui,
  }) async {
    aqui ??= jsonEncode(state.motor.toJson());
    final motor = MotorDoyang.fromJson(remoto)
      ..marcarOutboxSincronizado()
      ..ligarAServidor(identidad, desde: _secuenciaDe(remoto));
    await ref.read(almacenDoyangProvider).apartarCopia();
    if (!ref.mounted) return;
    if (jsonEncode(state.motor.toJson()) != aqui) {
      throw StateError(
        'Se registró algo en esta computadora mientras llegaban los datos.',
      );
    }
    _ponerMotor(motor);
    await _guardarEnDisco();
  }

  /// Respuesta de recepción al choque de datos. Lo que se descarta queda en una
  /// copia en esta computadora.
  Future<void> resolverChoque({required bool usarLosDelServidor}) async {
    if (_resolviendo) return;
    _resolviendo = true;
    // Desde aquí: lo que se registre durante la espera tampoco se descarta.
    final aqui = jsonEncode(state.motor.toJson());
    try {
      // Pudo contestarse con otra vuelta en curso: se espera, no se ignora.
      while (_sincronizacionEnCurso != null || state.sincronizando) {
        await _sincronizacionEnCurso;
        await Future<void>.delayed(Duration.zero);
        if (!ref.mounted) return;
      }
      await _resolverChoque(usarLosDelServidor, aqui);
    } finally {
      _resolviendo = false;
    }
  }

  bool _resolviendo = false;

  Future<void> _resolverChoque(bool usarLosDelServidor, String aqui) async {
    final choque = state.choqueDeDatos;
    if (choque == null) return;
    state = state.copyWith(sincronizando: true);
    try {
      // Mientras se decidía pudo cambiar: se trabaja con lo que hay ahora.
      final cliente = ref.read(clienteRedDoyangProvider);
      final config = ref.read(conexionServidorProvider);
      final token = await cliente.iniciarSesionComputadora(config);
      final paquete = await cliente.traerCambios(config, token, desde: 0);
      final remoto = await cliente.traerEstado(
        config,
        token,
        state.motor.academia.id,
      );
      if (!ref.mounted) return;
      if (paquete.identidadServidor != choque.identidadServidor || remoto == null) {
        throw const ErrorRedDoyang('El servidor cambió mientras elegías.');
      }
      if (usarLosDelServidor) {
        await _adoptar(remoto, choque.identidadServidor, aqui: aqui);
      } else {
        // Los cambios de tablets que ya tiene eran de los otros datos: no aplican.
        final actual = await _ultimoCambio(cliente, config, token, paquete);
        // Se guarda lo del servidor un momento para apartarlo como copia.
        final almacen = ref.read(almacenDoyangProvider);
        final listo = Completer<void>();
        _apartando = listo.future;
        try {
          await almacen.guardar(remoto);
          await almacen.apartarCopia();
        } finally {
          _apartando = null;
          listo.complete();
        }
        if (!ref.mounted) return;
        state.motor.ligarAServidor(
          choque.identidadServidor,
          desde: actual,
        );
        final alla = remoto['empezadoEnIsoOpcional'];
        if (alla is String &&
            alla.compareTo(state.motor.empezadoEnIsoOpcional ?? '') > 0) {
          // Se quedan estos: el aparato que puso los otros ahora pregunta.
          state.motor.empezadoEnIsoOpcional = ahoraIso();
        }
        await _guardarEnDisco();
      }
    } on Object catch (e) {
      if (!ref.mounted) return;
      // Se cierra la pregunta para que Sincronizar la pueda volver a hacer.
      _automaticaEnPausa = ref.read(conexionServidorProvider);
      state = state.copyWith(
        limpiarChoque: true,
        faltaElegirDatos: true,
        sincronizando: false,
      );
      _persistir(
        error: 'No se pudo: ${mensajeDeError(e)} No se cambió ni se envió nada. '
            '$_comoElegir',
      );
      return;
    }
    if (!ref.mounted) return;
    _automaticaEnPausa = null;
    state = state.copyWith(
      limpiarChoque: true,
      faltaElegirDatos: false,
      sincronizando: false,
    );
    await sincronizarConServidorDoyang();
  }

  Future<int> _ultimoCambio(
    ClienteRedDoyang cliente,
    ConfigBackendDoyang config,
    String token,
    PaqueteCambios primero,
  ) async {
    var p = primero;
    var desde = -1;
    while (p.hayMas && p.ultimaSecuencia > desde) {
      desde = p.ultimaSecuencia;
      p = await cliente.traerCambios(config, token, desde: desde);
    }
    return p.ultimaSecuencia;
  }

  /// Cierra la pregunta sin decidir: no se sube nada hasta que alguien toque
  /// Sincronizar.
  void posponerChoque() {
    _automaticaEnPausa = ref.read(conexionServidorProvider);
    state = state.copyWith(limpiarChoque: true, faltaElegirDatos: true);
    _persistir(
      error: 'Esta computadora y el servidor tienen datos distintos. No se envía '
          'nada hasta que elijas con cuáles seguir. $_comoElegir',
    );
  }

  static const _comoElegir = 'En Recepción toca "Elegir datos", abajo a la izquierda.';

  /// QR para la tablet del sinodal. Primero sube el estado, para que el
  /// servidor tenga los bloques y números de ese examen.
  Future<QrSinodal> generarQrSinodal({
    required String convocatoriaId,
    required String nombreSinodal,
  }) async {
    if (nombreSinodal.trim().isEmpty) {
      throw const ErrorRedDoyang('Escribe el nombre del sinodal: con él firma.');
    }
    await _cargado;
    if (!await _listoParaGuardar()) {
      throw const ErrorRedDoyang(
        'Todavía no se abren los datos guardados. Cierra la app y vuelve a abrirla.',
      );
    }
    await ref.read(conexionServidorProvider.notifier).lista;
    // No se cruza con la vuelta automática.
    await _sincronizacionEnCurso;
    final config = ref.read(conexionServidorProvider);
    if (!config.estaConfigurado) {
      throw const ErrorRedDoyang(
        'Primero conecta esta computadora con el servidor de la academia: '
        'botón "Conectar servidor".',
      );
    }
    final cliente = ref.read(clienteRedDoyangProvider);
    final token = await cliente.iniciarSesionComputadora(config);
    if (!await _mismoServidor(cliente, config, token)) {
      throw const ErrorRedDoyang(
        'Esta computadora y el servidor tienen datos distintos. Elige primero con '
        'cuáles seguir.',
      );
    }
    await cliente.subirEstado(config, token, state.motor);
    state = state.copyWith();
    final qr = await cliente.pedirQrSinodal(
      config,
      token,
      convocatoriaId: convocatoriaId,
      nombreSinodal: nombreSinodal.trim(),
    );
    await _guardarEnDisco();
    return qr;
  }

  /// Abre el servidor de esta computadora a las tablets del Wi-Fi.
  Future<List<String>> permitirTablets() async =>
      await ref.read(puenteLocalProvider)?.permitirTablets() ??
      const <String>[];

  bool registrarNuevoGasto({
    required String concepto,
    required CategoriaGasto categoria,
    required int montoCentavos,
    MetodoPago metodoPago = MetodoPago.efectivo,
    String? referenciaOpcional,
    String? fechaIso,
  }) {
    try {
      final gasto = state.motor.registrarGasto(
        concepto: concepto,
        categoria: categoria,
        montoCentavos: montoCentavos,
        metodoPago: metodoPago,
        referenciaOpcional: referenciaOpcional,
        fechaIso: fechaIso ?? hoyIso(),
      );
      _persistir(
        exito:
            'Gasto registrado: ${gasto.concepto} (${formatearMxn(gasto.montoCentavos)}).',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool cancelarGastoOperativo({
    required String gastoId,
    String motivo = 'Cancelación de egreso autorizada',
  }) {
    try {
      final rolOperativo = (state.rolActivo == RolUsuario.dueno ||
              state.rolActivo == RolUsuario.recepcion)
          ? state.rolActivo
          : RolUsuario.dueno;
      final cancelado = state.motor.cancelarGasto(
        gastoId: gastoId,
        motivo: motivo,
        rolActor: rolOperativo,
      );
      _persistir(
        exito:
            'Gasto cancelado: ${cancelado.concepto} (${formatearMxn(cancelado.montoCentavos)}).',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  // ── M4 · Grados y Exámenes Internos ──────────────────────────────────────

  InscripcionExamen? inscribirAExamen({
    required String convocatoriaId,
    required String alumnoId,
    required bool consentimientoTutorAceptado,
    bool excepcionAutorizada = false,
    String? motivoExcepcionOpcional,
  }) {
    try {
      final insc = state.motor.inscribirAlumnoExamen(
        convocatoriaId: convocatoriaId,
        alumnoId: alumnoId,
        consentimientoTutorAceptado: consentimientoTutorAceptado,
        excepcionAutorizada: excepcionAutorizada,
        motivoExcepcionOpcional: motivoExcepcionOpcional,
        rolActor: _rolOperativoAdmin,
      );
      _persistir(
        exito:
            'Alumno inscrito a examen. Cargo generado en caja listo para cobro.',
      );
      return insc;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return null;
    }
  }

  void deshacerInscripcionExamen(String inscripcionId) {
    try {
      state.motor.deshacerInscripcionExamen(
        inscripcionId: inscripcionId,
        rolActor: _rolOperativoAdmin,
      );
      _persistir(exito: 'Inscripción al examen deshecha.');
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
    }
  }

  void guardarPrecioUnicoExamen(int centavos) {
    try {
      final nueva = state.motor.academia.copyWith(
        precioUnicoExamenCentavosOpcional: centavos,
      );
      state.motor.actualizarAcademia(nueva, rolActor: state.rolActivo);
      _persistir(exito: 'Precio único de examen guardado.');
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
    }
  }

  void guardarPreciosExamenPorGrado(Map<String, int> preciosPorGradoId) {
    try {
      final nueva = state.motor.academia.copyWith(
        limpiarPrecioUnicoExamen: true,
      );
      state.motor.actualizarAcademia(nueva, rolActor: state.rolActivo);
      for (final entry in preciosPorGradoId.entries) {
        final actual = state.motor.obtenerGradoPorId(entry.key);
        if (actual.costoExamenCentavos != entry.value) {
          state.motor.guardarGradoCinta(
            actual.copyWith(costoExamenCentavos: entry.value),
            rolActor: state.rolActivo,
          );
        }
      }
      _persistir(exito: 'Precios de examen por grado guardados.');
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
    }
  }

  String _ahoraIso() => ahoraIso();

  static const _versionAviso = 'v2026.1-LFPDPPP';

  bool editarAlumno({
    required String alumnoId,
    String? nombre,
    String? apellidos,
    String? fechaNacimientoIso,
    String? gradoActualId,
    String? horarioGrupo,
    String? tutorId,
    bool? activo,
  }) {
    try {
      final antes = state.motor.obtenerAlumnoPorId(alumnoId).gradoActualId;
      state.motor.editarAlumno(
        alumnoId: alumnoId,
        nombre: nombre,
        apellidos: apellidos,
        fechaNacimientoIso: fechaNacimientoIso,
        gradoActualId: gradoActualId,
        horarioGrupo: horarioGrupo,
        tutorId: tutorId,
        activo: activo,
        actorNombre: state.motor.academia.nombre,
        rolActor: _rolOperativoAdmin,
      );
      _persistir(
        exito: (gradoActualId != null && gradoActualId != antes)
            ? 'Atleta actualizado. Cambio de cinta registrado como ajuste manual.'
            : 'Datos del atleta actualizados.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  /// `null` es el precio de todos y 0 es beca completa.
  bool guardarCuotasAlumno({
    required String alumnoId,
    required int? mensualidadCentavos,
    required int? examenCentavos,
    required int? torneoCentavos,
    required bool ajustarSinPagar,
  }) {
    try {
      final a = state.motor.guardarCuotasAlumno(
        alumnoId: alumnoId,
        mensualidadCentavos: mensualidadCentavos,
        examenCentavos: examenCentavos,
        torneoCentavos: torneoCentavos,
        ajustarSinPagar: ajustarSinPagar,
        actorNombre: state.motor.academia.nombre,
        rolActor: _rolOperativoAdmin,
      );
      _persistir(exito: 'Se guardó lo que paga ${a.nombreCompleto}.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  /// Crea un examen. Regresa su id, o qué hay que corregir.
  ({String? id, String? error}) crearExamen({
    required String titulo,
    required String fechaIso,
    required String sinodal,
    List<SeccionExamen>? rubrosActivos,
    double calificacionMinima = 7.0,
  }) {
    if (!state.puedeOrganizarExamenes) {
      return (id: null, error: 'Solo el dueño o recepción pueden crear exámenes.');
    }
    final fecha = diaDeTexto(fechaIso);
    if (fecha != null && fecha.compareTo(hoyIso()) < 0) {
      return (id: null, error: 'Esa fecha ya pasó. Elige hoy o una posterior.');
    }
    try {
      final examen = state.motor.crearExamen(
        titulo: titulo,
        fechaIso: fechaIso,
        sinodal: sinodal,
        rubrosActivos: rubrosActivos,
        calificacionMinima: calificacionMinima,
      );
      _persistir(exito: 'Examen creado. Ahora inscribe a los alumnos.');
      return (id: examen.id, error: null);
    } on Object catch (e) {
      return (id: null, error: mensajeDeError(e));
    }
  }

  bool actualizarRubrosExamen({
    required String convocatoriaId,
    required List<SeccionExamen> rubrosActivos,
    double? calificacionMinima,
  }) {
    try {
      state.motor.actualizarRubrosExamen(
        convocatoriaId: convocatoriaId,
        rubrosActivos: rubrosActivos,
        calificacionMinima: calificacionMinima,
      );
      _persistir(exito: 'Rubros y mínima aprobatoria actualizados.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool guardarAfiliacionYPlantilla({
    String? afiliacionTextoOpcional,
    String? afiliacionLogo1Base64Opcional,
    String? afiliacionLogo2Base64Opcional,
    String? plantillaFormatoBase64Opcional,
    bool limpiarPlantillaFormato = false,
  }) {
    try {
      final actual = state.motor.academia;
      final nueva = actual.copyWith(
        afiliacionTextoOpcional: afiliacionTextoOpcional,
        afiliacionLogo1Base64Opcional: afiliacionLogo1Base64Opcional,
        afiliacionLogo2Base64Opcional: afiliacionLogo2Base64Opcional,
        plantillaFormatoBase64Opcional: plantillaFormatoBase64Opcional,
        limpiarPlantillaFormato: limpiarPlantillaFormato,
      );
      state.motor.actualizarAcademia(nueva, rolActor: _rolOperativoAdmin);
      _persistir(exito: 'Formato de examen y afiliación guardados.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  /// Regresa qué impidió empezar, o `null` si ya quedó vacía. Antes guarda una
  /// copia de lo que había.
  Future<String?> empezarSinDatosDeEjemplo(String nombreAcademia) async {
    if (nombreAcademia.trim().isEmpty) return 'Escribe el nombre de tu academia.';
    return _reemplazarDatos(
      () {
        state.motor.empezarSinDatosDeEjemplo(nombreAcademia: nombreAcademia);
        return state.motor;
      },
      exito: (m) => 'Listo: ${m.academia.nombre} empieza sin datos de ejemplo.',
    );
  }

  /// Cambia los datos de este aparato por los de [respaldo]. Regresa qué lo
  /// impidió, o `null` si ya quedó. Antes guarda una copia de lo que había.
  Future<String?> restaurarRespaldo(MotorDoyang respaldo) async {
    if (!state.esDueno) return 'Solo el dueño puede restaurar un respaldo.';
    final error = await _reemplazarDatos(
      () => prepararRestauracion(
        respaldo: respaldo,
        actual: state.motor,
        ahoraIso: ahoraIso(),
      ),
      exito: (m) => 'Respaldo restaurado: ${m.alumnosActivos.length} alumnos activos.',
    );
    if (error == null && ref.mounted) {
      unawaited(sincronizarConServidorDoyang(silencioso: true));
    }
    return error;
  }

  /// Anota que ya se guardó un respaldo.
  void registrarRespaldo() {
    state.motor.registrarRespaldo();
    _persistir(exito: 'Respaldo guardado.');
  }

  Future<String?> _reemplazarDatos(
    MotorDoyang Function() armar, {
    required String Function(MotorDoyang) exito,
  }) async {
    if (state.choqueDeDatos != null || state.faltaElegirDatos) {
      return 'Primero elige con qué datos seguir.';
    }
    if (!await _listoParaGuardar() || !ref.mounted) {
      return 'Todavía no se abren los datos guardados. Inténtalo de nuevo.';
    }
    final candado = Completer<void>();
    try {
      // Una vuelta con el servidor a medias podría regresar lo que se quita.
      while (_sincronizacionEnCurso != null) {
        await _sincronizacionEnCurso;
        await Future<void>.delayed(Duration.zero);
        if (!ref.mounted) return null;
      }
      // Ninguna vuelta nueva empieza con los datos a medio quitar.
      _sincronizacionEnCurso = candado.future;
      await ref.read(almacenDoyangProvider).apartarCopia();
      if (!ref.mounted) return null;
      _ponerMotor(armar());
      await _guardarEnDisco();
      if (!ref.mounted) return null;
      // Si no se pudo guardar, ese aviso es el que importa.
      if (state.avisoError?.startsWith(_noSeGuardo) ?? false) return null;
      state = state.copyWith(
        avisoExito: exito(state.motor),
        limpiarAvisoError: true,
      );
      return null;
    } on Object catch (e) {
      return mensajeDeError(e);
    } finally {
      if (identical(_sincronizacionEnCurso, candado.future)) {
        _sincronizacionEnCurso = null;
      }
      candado.complete();
    }
  }

  /// Registra el examen completo de un alumno de una vez (las 5 secciones y/o
  /// el dictamen). Si aprueba y su derecho a examen está pagado, sube de grado.
  bool evaluarAlumnoEnExamen({
    required String inscripcionExamenId,
    Map<SeccionExamen, double> calificaciones = const <SeccionExamen, double>{},
    bool? dictamen,
    String observaciones = '',
    bool exigirPagoDerechoExamen = true,
  }) {
    try {
      if (calificaciones.isEmpty && !state.esDueno) {
        throw StateError('Solo el dueño puede aprobar sin calificar.');
      }
      final insc0 = state.motor.inscripcionesExamen
          .firstWhere((i) => i.id == inscripcionExamenId);
      // Las notas del sinodal pudieron llegar con la confirmación abierta.
      if (calificaciones.isEmpty && insc0.evaluacionOpcional != null) {
        final nombre =
            state.motor.obtenerAlumnoPorId(insc0.alumnoId).nombreCompleto;
        throw StateError(
          'El sinodal ya empezó a calificar a $nombre. Sube de cinta cuando firme su bloque.',
        );
      }
      final minima = state.motor.convocatoriasExamen
          .firstWhere((c) => c.id == insc0.convocatoriaId)
          .calificacionMinima;
      final evaluacion = EvaluacionExamen(
        calificaciones: calificaciones,
        dictamenManualOpcional: dictamen,
        calificacionMinima: minima,
        observaciones: observaciones,
        evaluadoEnIso: _ahoraIso(),
      );
      final gradoAntes =
          state.motor.obtenerAlumnoPorId(insc0.alumnoId).gradoActualId;
      final insc = state.motor.registrarEvaluacionExamen(
        inscripcionExamenId: inscripcionExamenId,
        evaluacion: evaluacion,
        exigirPagoDerechoExamen: exigirPagoDerechoExamen,
      );
      final alumno = state.motor.obtenerAlumnoPorId(insc.alumnoId);
      final gradoNuevo = state.motor.obtenerGradoPorId(alumno.gradoActualId);
      _persistir(
        exito: alumno.gradoActualId != gradoAntes
            ? '¡Examen aprobado! ${alumno.nombreCompleto} ascendió a ${gradoNuevo.codigo} (${gradoNuevo.nombre}).'
            : evaluacion.aprobado
                ? '${alumno.nombreCompleto} aprobó. Sube de grado cuando pague su examen y se firme su bloque.'
                : 'Evaluación de examen registrada para ${alumno.nombreCompleto}.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  // ── Día del examen ────────────────────────────────────────────────────────

  /// Regresa qué hay que corregir, o `null` si se guardó.
  String? cambiarDatosExamen({
    required String convocatoriaId,
    required String titulo,
    required String fechaIso,
    required String sinodal,
  }) {
    final hoy = hoyIso();
    final fecha = diaDeTexto(fechaIso);
    final esLaMisma = state.motor.convocatoriasExamen
        .any((c) => c.id == convocatoriaId && c.fechaIso == fecha);
    if (!esLaMisma && fecha != null && fecha.compareTo(hoy) < 0) {
      return 'Esa fecha ya pasó. Elige hoy o una posterior.';
    }
    try {
      state.motor.cambiarDatosExamen(
        convocatoriaId: convocatoriaId,
        titulo: titulo,
        fechaIso: fechaIso,
        sinodal: sinodal,
      );
      _persistir(exito: 'Datos del examen guardados.');
      return null;
    } on Object catch (e) {
      return mensajeDeError(e);
    }
  }

  bool organizarBloquesExamen({
    required String convocatoriaId,
    required List<BloqueExamen> bloques,
    double? calificacionMinima,
  }) {
    try {
      state.motor.organizarBloquesExamen(
        convocatoriaId: convocatoriaId,
        bloques: bloques,
        calificacionMinima: calificacionMinima,
      );
      _persistir(exito: 'Bloques del examen guardados.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool asignarBloqueExamen({
    required String convocatoriaId,
    required int bloque,
    required List<String> inscripcionIdsEnOrden,
  }) {
    try {
      state.motor.asignarBloqueExamen(
        convocatoriaId: convocatoriaId,
        bloque: bloque,
        inscripcionIdsEnOrden: inscripcionIdsEnOrden,
      );
      _persistir(exito: 'Bloque $bloque numerado.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool fijarNumerosExamen(String convocatoriaId) {
    try {
      state.motor.fijarNumerosExamen(convocatoriaId);
      _persistir(exito: 'Números fijos. Ya puedes imprimir las pegatinas.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool reabrirBloqueExamen({
    required String convocatoriaId,
    required int bloque,
  }) {
    try {
      state.motor.reabrirBloqueExamen(
        convocatoriaId: convocatoriaId,
        bloque: bloque,
        rolActor: _rolOperativoAdmin,
      );
      _persistir(exito: 'Bloque $bloque reabierto para seguir editando.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool marcarPresenciaExamen(String inscripcionExamenId, bool presente) {
    try {
      state.motor.marcarPresenciaExamen(
        inscripcionExamenId: inscripcionExamenId,
        presente: presente,
      );
      _persistir();
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  /// Guarda al momento una sección de un alumno (el sinodal califica por fila).
  bool calificarSeccionExamen({
    required String inscripcionExamenId,
    required SeccionExamen seccion,
    required double calificacion,
    String? nota,
  }) {
    try {
      state.motor.calificarSeccionExamen(
        inscripcionExamenId: inscripcionExamenId,
        seccion: seccion,
        calificacion: calificacion,
        nota: nota,
        evaluadoEnIso: _ahoraIso(),
      );
      _persistir();
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool comentarExamen({
    required String inscripcionExamenId,
    String? observaciones,
    SeccionExamen? seccion,
    String? trazosSPenJson,
  }) {
    try {
      state.motor.comentarExamen(
        inscripcionExamenId: inscripcionExamenId,
        observaciones: observaciones,
        seccion: seccion,
        trazosSPenJson: trazosSPenJson,
        evaluadoEnIso: _ahoraIso(),
      );
      _persistir();
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool dictaminarExamen(String inscripcionExamenId, bool? aprobado) {
    try {
      state.motor.dictaminarExamen(
        inscripcionExamenId: inscripcionExamenId,
        aprobado: aprobado,
        evaluadoEnIso: _ahoraIso(),
      );
      _persistir();
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  ResultadoFirmaBloque? firmarBloqueExamen({
    required String convocatoriaId,
    required int bloque,
    required String firmadoPor,
    String? firmaPngBase64Opcional,
  }) {
    try {
      final r = state.motor.firmarBloqueExamen(
        convocatoriaId: convocatoriaId,
        bloque: bloque,
        firmadoPor: firmadoPor,
        firmadoEnIso: _ahoraIso(),
        firmaPngBase64Opcional: firmaPngBase64Opcional,
      );
      _persistir(
        exito: 'Bloque $bloque firmado: ${r.promovidos.length} suben de grado'
            '${r.pendientesDePago.isEmpty ? '' : ', ${r.pendientesDePago.length} esperan su pago'}'
            '${r.sinCalificar.isEmpty ? '' : ', ${r.sinCalificar.length} quedaron sin calificar completo'}.',
      );
      return r;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return null;
    }
  }

  bool descartarCambiosBloque({
    required String convocatoriaId,
    required int bloque,
  }) {
    try {
      state.motor.descartarCambiosBloque(
        convocatoriaId: convocatoriaId,
        bloque: bloque,
        rolActor: _rolOperativoAdmin,
      );
      _persistir(exito: 'Cambios descartados. El bloque $bloque volvió a su firma anterior.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool marcarDestacadoBloque({
    required String convocatoriaId,
    required int bloque,
    required String? inscripcionId,
  }) {
    try {
      state.motor.marcarDestacadoBloque(
        convocatoriaId: convocatoriaId,
        bloque: bloque,
        inscripcionId: inscripcionId,
      );
      _persistir();
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool guardarComentarioGeneralBloque({
    required String convocatoriaId,
    required int bloque,
    required String comentario,
  }) {
    try {
      state.motor.guardarComentarioGeneralBloque(
        convocatoriaId: convocatoriaId,
        bloque: bloque,
        comentario: comentario,
      );
      _persistir(exito: 'Comentario general del bloque guardado.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  // ── M5 · Equipo e Inventario del Dojang ──────────────────────────────────

  /// Regresa el motivo si no se pudo guardar.
  String? guardarProductoEquipo({
    String? productoId,
    required String nombre,
    required CategoriaEquipo categoria,
    required String talla,
    required int precioCentavos,
    required int existencias,
    bool activo = true,
  }) {
    try {
      final p = state.motor.guardarProductoEquipo(
        productoId: productoId,
        nombre: nombre,
        categoria: categoria,
        talla: talla,
        precioCentavos: precioCentavos,
        existencias: existencias,
        activo: activo,
      );
      _persistir(exito: '${p.nombre} talla ${p.talla} guardado.');
      return null;
    } on Object catch (e) {
      return mensajeDeError(e);
    }
  }

  ({String? id, String? error}) guardarTorneo({
    String? torneoId,
    required String nombre,
    required String sede,
    required String fechaEventoIso,
    required String fechaLimiteInscripcionIso,
    required int cuotaCentavos,
    bool abierto = true,
  }) {
    try {
      final t = state.motor.guardarTorneo(
        torneoId: torneoId,
        nombre: nombre,
        sede: sede,
        fechaEventoIso: fechaEventoIso,
        fechaLimiteInscripcionIso: fechaLimiteInscripcionIso,
        cuotaCentavos: cuotaCentavos,
        abierto: abierto,
      );
      _persistir(exito: 'Torneo ${t.nombre} guardado.');
      return (id: t.id, error: null);
    } on Object catch (e) {
      return (id: null, error: mensajeDeError(e));
    }
  }

  PedidoEquipo? solicitarEquipo({
    required String alumnoId,
    required String productoId,
    int cantidad = 1,
  }) {
    try {
      final pedido = state.motor.crearPedidoEquipo(
        alumnoId: alumnoId,
        productoId: productoId,
        cantidad: cantidad,
      );
      _persistir(
        exito:
            'Pedido de ${pedido.nombreProductoSnapshot} registrado. Cargo enviado a caja.',
      );
      _mandarSiEsFamilia();
      return pedido;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return null;
    }
  }

  bool entregarEquipoEnMostrador(String pedidoId) {
    try {
      final pedido = state.motor.entregarPedidoEquipo(pedidoId: pedidoId);
      _persistir(
        exito:
            '${pedido.nombreProductoSnapshot} (${pedido.tallaSnapshot}) marcado como ENTREGADO.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  // ── M6 · Torneos e Interoperabilidad CUPA (D-12) ─────────────────────────

  InscripcionTorneo? inscribirATorneo({
    required String torneoId,
    required String alumnoId,
    required ModalidadTorneo modalidad,
    required double pesoKg,
    required String categoriaDivision,
    required bool responsivaTutorAceptada,
  }) {
    try {
      final insc = state.motor.inscribirAlumnoTorneo(
        torneoId: torneoId,
        alumnoId: alumnoId,
        modalidad: modalidad,
        pesoKgRegistrado: pesoKg,
        categoriaDivision: categoriaDivision,
        responsivaTutorAceptada: responsivaTutorAceptada,
      );
      _persistir(
        exito:
            'Alumno inscrito al torneo con responsiva digital firmada. Cuota enviada a caja.',
      );
      _mandarSiEsFamilia();
      return insc;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return null;
    }
  }

  void registrarMedalla({
    required String inscripcionTorneoId,
    required MedallaTorneo medalla,
    String notas = '',
  }) {
    try {
      state.motor.registrarMedallaTorneo(
        inscripcionTorneoId: inscripcionTorneoId,
        medalla: medalla,
        notasResultado: notas,
      );
      _persistir(
        exito: 'Resultado de torneo (${medalla.name.toUpperCase()}) guardado.',
      );
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
    }
  }

  String exportarTorneoCupaJson(String torneoId) {
    final json = state.motor.exportarInscritosTorneoCupaJson(torneoId);
    _persistir(
      exito: 'Lista de integrantes pagados exportada en formato CUPA JSON.',
      textoExportado: json,
    );
    return json;
  }

  String exportarTorneoCupaCsv(String torneoId) {
    final csv = state.motor.exportarInscritosTorneoCupaCsv(torneoId);
    _persistir(
      exito: 'Lista de integrantes pagados exportada en formato CUPA CSV.',
      textoExportado: csv,
    );
    return csv;
  }

  String generarPlantillaExcelCsv() {
    final csv = generarPlantillaExcelCsvAlumnos();
    _persistir(
      exito:
          'Formato Excel (.csv) generado. Ábrelo en Excel, llena tus alumnos y pégalo en Importar.',
      textoExportado: csv,
    );
    return csv;
  }

  ResultadoImportacionCsv? importarAlumnosExcelCsv(String contenidoCsv) {
    try {
      final resultado = importarAlumnosDesdeCsv(
        state.motor,
        contenidoCsv,
        rolActor: state.rolActivo,
      );
      final resumenErrores = resultado.tuvoErrores
          ? ' (${resultado.errores.length} fila(s) con error: ${resultado.errores.first})'
          : '';
      if (resultado.alumnosRegistrados > 0) {
        _persistir(
          exito:
              'Se importaron ${resultado.alumnosRegistrados} alumno(s) y ${resultado.familiasCreadas} familia(s) desde Excel.$resumenErrores',
        );
      } else {
        _persistir(
          error: resultado.tuvoErrores
              ? 'No se importó ningún alumno: ${resultado.errores.first}'
              : 'No se encontraron filas de alumnos para importar.',
        );
      }
      return resultado;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return null;
    }
  }

  Future<void> exportarTicketImprimible(TicketPago ticket) async {
    try {
      final motor = state.motor;
      final tutor = motor.tutores
          .where((t) => t.id == ticket.tutorId)
          .firstOrNull;
      final cargoIds = ticket.lineas.map((l) => l.cargoId).toSet();
      final alumnoIds = motor.cargos
          .where((c) => cargoIds.contains(c.id))
          .map((c) => c.alumnoId)
          .toSet();
      final nombresAlumnos = motor.alumnos
          .where((a) => alumnoIds.contains(a.id))
          .map((a) => a.nombreCompleto)
          .toList();
      final aviso = await ExportadorComprobantesLocal.guardarComprobanteHtml(
        ticket: ticket,
        academia: motor.academia,
        nombreTutor: tutor?.nombreCompleto,
        nombreAlumno: nombresAlumnos.isEmpty ? null : nombresAlumnos.join(', '),
        nombreCajero: state.rolActivo.name,
      );
      _persistir(exito: aviso);
    } on Object catch (e) {
      _persistir(error: 'No se pudo abrir el comprobante: ${mensajeDeError(e)}');
    }
  }

  Future<void> exportarTicketEscPos(TicketPago ticket) async {
    try {
      final aviso = await ExportadorComprobantesLocal.guardarComprobanteEscPos(
        ticket: ticket,
        academia: state.motor.academia,
        anchoColumnas: state.anchoTicketColumnas,
      );
      _persistir(exito: aviso);
    } on Object catch (e) {
      _persistir(error: 'No se pudo generar el ticket ESC/POS: ${mensajeDeError(e)}');
    }
  }

  // ── Nómina, Puestos y Grupos ──────────────────────────────────────────────

  bool guardarPuestoPersonal({
    String? id,
    required String nombre,
    bool activo = true,
  }) {
    try {
      state.motor.guardarPuestoPersonal(
        id: id,
        nombre: nombre,
        activo: activo,
        rolActor: state.rolActivo,
      );
      _persistir(exito: 'Puesto "$nombre" guardado.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool guardarPersonalAcademia({
    String? id,
    required String nombre,
    required String puestoId,
    required int montoSueldoCentavos,
    required PeriodoSueldo periodoSueldo,
    bool activo = true,
  }) {
    try {
      state.motor.guardarPersonalAcademia(
        id: id,
        nombre: nombre,
        puestoId: puestoId,
        montoSueldoCentavos: montoSueldoCentavos,
        periodoSueldo: periodoSueldo,
        activo: activo,
        rolActor: state.rolActivo,
      );
      _persistir(exito: 'Personal "$nombre" guardado en nómina.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool registrarPagoSueldo({
    required String personalId,
    int? montoCentavosOpcional,
    String notas = '',
  }) {
    try {
      final pago = state.motor.registrarPagoSueldo(
        personalId: personalId,
        montoCentavosOpcional: montoCentavosOpcional,
        notas: notas,
        rolActor: state.rolActivo,
      );
      _persistir(
        exito:
            'Pago de sueldo registrado a ${pago.nombrePersonalSnapshot} (${formatearMxn(pago.montoCentavos)}).',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool marcarPagoMesPersonal({
    required String personalId,
    required int anio,
    required int mes,
    required int indiceCasilla,
    required String fechaCasillaIso,
  }) {
    try {
      final pago = state.motor.marcarPagoMesPersonal(
        personalId: personalId,
        anio: anio,
        mes: mes,
        indiceCasilla: indiceCasilla,
        fechaCasillaIso: fechaCasillaIso,
        marcadoPorNombre: state.motor.academia.nombre,
        rolActor: state.rolActivo,
      );
      _persistir(
        exito: 'Pago de ${pago.nombrePersonalSnapshot} ($fechaCasillaIso) marcado.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool desmarcarPagoMesPersonal({required String pagoSueldoId}) {
    try {
      state.motor.desmarcarPagoMesPersonal(
        pagoSueldoId: pagoSueldoId,
        rolActor: state.rolActivo,
      );
      _persistir(exito: 'Pago desmarcado del historial.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool guardarGrupoAcademia({
    String? id,
    required String nombre,
    NivelGrupo nivel = NivelGrupo.principiante,
    SexoRama? ramaOpcional,
    String diasTexto = '',
    String horaInicio = '',
    String horaFin = '',
    Map<int, HorarioDiaGrupo>? horarioPorDia,
    required String instructorId,
    List<String>? instructoresIds,
    bool activo = true,
  }) {
    try {
      state.motor.guardarGrupoAcademia(
        id: id,
        nombre: nombre,
        nivel: nivel,
        ramaOpcional: ramaOpcional,
        diasTexto: diasTexto,
        horaInicio: horaInicio,
        horaFin: horaFin,
        horarioPorDia: horarioPorDia,
        instructorId: instructorId,
        instructoresIds: instructoresIds,
        activo: activo,
        rolActor: state.rolActivo,
      );
      _persistir(exito: 'Grupo "$nombre" guardado.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  int? eliminarGrupoAcademia(String grupoId) {
    try {
      final sinGrupo = state.motor.eliminarGrupoAcademia(
        grupoId: grupoId,
        rolActor: state.rolActivo,
      );
      _persistir(
        exito: sinGrupo > 0
            ? 'Grupo eliminado. $sinGrupo alumno(s) quedaron sin grupo.'
            : 'Grupo eliminado.',
      );
      return sinGrupo;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return null;
    }
  }

  RolUsuario get _rolOperativoAdmin =>
      state.rolDeSesion == RolUsuario.dueno ||
              state.rolDeSesion == RolUsuario.recepcion ||
              state.rolDeSesion == null
          ? (state.rolDeSesion ?? RolUsuario.dueno)
          : state.rolActivo;

  bool guardarGrupoExamen({
    required String convocatoriaId,
    String? grupoExamenId,
    required String nombre,
    List<String> instructoresIds = const <String>[],
  }) {
    try {
      state.motor.guardarGrupoExamen(
        convocatoriaId: convocatoriaId,
        grupoExamenId: grupoExamenId,
        nombre: nombre,
        instructoresIds: instructoresIds,
        rolActor: _rolOperativoAdmin,
      );
      _persistir(exito: 'Grupo de examen "$nombre" guardado.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool eliminarGrupoExamen({
    required String convocatoriaId,
    required String grupoExamenId,
  }) {
    try {
      state.motor.eliminarGrupoExamen(
        convocatoriaId: convocatoriaId,
        grupoExamenId: grupoExamenId,
        rolActor: _rolOperativoAdmin,
      );
      _persistir(exito: 'Grupo de examen eliminado.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool moverInscripcionesAGrupoExamen({
    required String convocatoriaId,
    required List<String> inscripcionIds,
    required String? grupoExamenId,
  }) {
    try {
      state.motor.moverInscripcionesAGrupoExamen(
        convocatoriaId: convocatoriaId,
        inscripcionIds: inscripcionIds,
        grupoExamenId: grupoExamenId,
        rolActor: _rolOperativoAdmin,
      );
      _persistir(
        exito: inscripcionIds.length == 1
            ? 'Alumno movido de grupo de examen.'
            : '${inscripcionIds.length} alumnos movidos de grupo de examen.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  /// 18 · Interruptor "Usar grupos como bloques" de Ajustes del examen.
  bool cambiarGruposComoBloques({
    required String convocatoriaId,
    required bool activo,
  }) {
    try {
      state.motor.cambiarGruposComoBloques(
        convocatoriaId: convocatoriaId,
        activo: activo,
      );
      _persistir(
        exito: activo
            ? 'Cada grupo del examen es ahora su bloque.'
            : 'Los grupos ya no mueven a los alumnos de bloque.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool actualizarAlumnoEnGrupo({
    required String grupoId,
    required String alumnoId,
    required bool incluir,
  }) {
    try {
      state.motor.actualizarAlumnoEnGrupo(
        grupoId: grupoId,
        alumnoId: alumnoId,
        asignar: incluir,
        rolActor: state.rolActivo,
      );
      _persistir(exito: 'Grupos del alumno actualizados.');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  bool actualizarLogoYNombreAcademia({
    required String nombre,
    String? logoBase64Opcional,
    bool limpiarLogo = false,
  }) {
    final limpio = nombre.trim();
    if (limpio.isEmpty) {
      _persistir(error: 'Escribe el nombre de la academia.');
      return false;
    }
    return actualizarConfiguracionAcademia(
      state.motor.academia.copyWith(
        nombre: limpio,
        logoBase64Opcional: logoBase64Opcional,
        limpiarLogo: limpiarLogo,
      ),
    );
  }

  List<FilaPreviaImportacionCsv> previsualizarImportacionExcelCsv(
    String contenidoCsv,
  ) {
    return previsualizarImportacionCsv(state.motor, contenidoCsv);
  }

  void revalidarFilaPreviaCsv(
    FilaPreviaImportacionCsv fila,
    List<FilaPreviaImportacionCsv> todas,
  ) {
    final idx = todas.indexOf(fila);
    final anteriores = idx > 0 ? todas.sublist(0, idx) : <FilaPreviaImportacionCsv>[];
    validarFilaPrevia(state.motor, fila, anteriores);
  }

  void completarDatosRevisionAlumno({
    required String alumnoId,
    String? fechaNacimientoIso,
    String? nombreTutor,
    String? whatsappTutor,
  }) {
    state.motor.completarDatosRevisionAlumno(
      alumnoId: alumnoId,
      fechaNacimientoIso: fechaNacimientoIso,
      nombreTutor: nombreTutor,
      whatsappTutor: whatsappTutor,
      rolActor: state.rolActivo,
    );
    _persistir(
      exito: 'Datos del alumno actualizados.',
    );
  }

  ResultadoImportacionCsv? guardarFilasPreviaCsv(
    List<FilaPreviaImportacionCsv> filas, {
    bool permisoConfirmado = false,
  }) {
    try {
      final resultado = guardarFilasPreviaImportacion(
        state.motor,
        filas,
        permisoConfirmado: permisoConfirmado,
        rolActor: state.rolActivo,
      );
      final resumenErrores = resultado.tuvoErrores
          ? ' (${resultado.errores.length} fila(s) omitida(s))'
          : '';
      if (resultado.alumnosRegistrados > 0) {
        _persistir(
          exito:
              'Se importaron ${resultado.alumnosRegistrados} alumno(s) y ${resultado.familiasCreadas} familia(s).$resumenErrores',
        );
      } else {
        _persistir(
          error: resultado.tuvoErrores
              ? 'No se importó ningún alumno: ${resultado.errores.first}'
              : 'No hay filas válidas para importar.',
        );
      }
      return resultado;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return null;
    }
  }

  // ── Derechos ARCO (LFPDPPP 2025) ─────────────────────────────────────────

  String exportarExpedienteArco(String tutorId) {
    final json = state.motor.exportarExpedienteArcoJson(tutorId);
    _persistir(
      exito:
          'Expediente ARCO completo exportado en JSON (registrado en bitácora).',
      textoExportado: json,
    );
    return json;
  }

  void ejecutarBajaArco({String? alumnoId, String? tutorId}) {
    try {
      state.motor.ejecutarBajaArcoTutorOAlumno(
        alumnoId: alumnoId,
        tutorId: tutorId,
        ejecutadoPorId: 'dueno-1',
      );
      // BUG-011: Reasignar familia e hijo seleccionados si el actual quedó dado de baja ARCO
      final tutoresActivos =
          state.motor.tutores.where((t) => !t.bloqueadoArco).toList();
      final nuevoTutorId = tutoresActivos.isNotEmpty
          ? (tutoresActivos.any((t) => t.id == state.tutorSeleccionadoId)
              ? state.tutorSeleccionadoId
              : tutoresActivos.first.id)
          : state.tutorSeleccionadoId;
      final hijosRestantes = state.motor.hijosDeTutor(
        nuevoTutorId,
        incluirBloqueados: false,
      );
      final nuevoHijoId = hijosRestantes.isNotEmpty
          ? (hijosRestantes.any((h) => h.id == state.hijoSeleccionadoId)
              ? state.hijoSeleccionadoId
              : hijosRestantes.first.id)
          : state.hijoSeleccionadoId;

      _persistir(
        tutorSeleccionadoId: nuevoTutorId,
        hijoSeleccionadoId: nuevoHijoId,
        exito:
            'Baja y bloqueo ARCO ejecutado: datos sensibles purgados y folios contables disociados.',
      );
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
    }
  }

  bool guardarEventoCalendario({
    String? id,
    required String titulo,
    required TipoEventoCalendario tipo,
    required String fechaInicioIso,
    String? fechaFinIso,
    bool todoElDia = false,
    String? horaInicioOpcional,
    String? horaFinOpcional,
    String? lugarOpcional,
    String? descripcionOpcional,
    required DestinoEventoCalendario destino,
    List<String> gruposIds = const <String>[],
    List<String> alumnosIds = const <String>[],
    bool avisarFamilias = true,
  }) {
    try {
      state.motor.guardarEventoCalendario(
        id: id,
        titulo: titulo,
        tipo: tipo,
        fechaInicioIso: fechaInicioIso,
        fechaFinIso: fechaFinIso,
        todoElDia: todoElDia,
        horaInicioOpcional: horaInicioOpcional,
        horaFinOpcional: horaFinOpcional,
        lugarOpcional: lugarOpcional,
        descripcionOpcional: descripcionOpcional,
        destino: destino,
        gruposIds: gruposIds,
        alumnosIds: alumnosIds,
        avisarFamilias: avisarFamilias,
        rolActor: state.rolActivo,
        actorUsuarioId: state.rolActivo == RolUsuario.dueno ? 'dueno-1' : 'inst-1',
        actorNombre: state.motor.academia.nombre,
      );
      _persistir(exito: 'Evento guardado');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }

  /// Quién publica avisos: la cuenta con la que se entró, no la pestaña abierta.
  RolUsuario get _rolParaAvisos => state.rolDeSesion ?? RolUsuario.dueno;

  /// Publica o corrige un aviso a las familias. [gruposIds] vacío = a todas.
  EventoCalendario? guardarAviso({
    String? id,
    required String titulo,
    required String mensaje,
    required String hastaIso,
    Set<String> gruposIds = const <String>{},
  }) {
    final previo = state.motor.eventosCalendario.where((e) => e.id == id).firstOrNull;
    EventoCalendario? aviso;
    try {
      aviso = state.motor.guardarEventoCalendario(
        id: id,
        titulo: titulo,
        tipo: TipoEventoCalendario.aviso,
        fechaInicioIso: previo?.fechaInicioIso ?? hoyIso(),
        fechaFinIso: hastaIso,
        todoElDia: true,
        descripcionOpcional: mensaje,
        destino: gruposIds.isEmpty
            ? DestinoEventoCalendario.general
            : DestinoEventoCalendario.grupos,
        gruposIds: gruposIds.toList(),
        rolActor: _rolParaAvisos,
        actorUsuarioId: state.usuarioIdActual,
        actorNombre: state.motor.academia.nombre,
      );
      _persistir(exito: 'Aviso publicado');
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
    }
    return aviso;
  }

  void quitarAviso(String avisoId) {
    _hacer(() {
      state.motor.eliminarEventoCalendario(
        eventoId: avisoId,
        rolActor: _rolParaAvisos,
        actorUsuarioId: state.usuarioIdActual,
      );
      return 'Aviso retirado';
    });
  }

  bool eliminarEventoCalendario(String eventoId) {
    try {
      state.motor.eliminarEventoCalendario(
        eventoId: eventoId,
        rolActor: state.rolActivo,
        actorUsuarioId: state.rolActivo == RolUsuario.dueno ? 'dueno-1' : 'inst-1',
      );
      _persistir(exito: 'Evento eliminado');
      return true;
    } on Object catch (e) {
      _persistir(error: mensajeDeError(e));
      return false;
    }
  }
}
