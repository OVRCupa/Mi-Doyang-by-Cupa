import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../servicios/cliente_red_doyang.dart';
import '../servicios/servicio_tickets_y_sync.dart';
import 'almacen_doyang.dart';

final almacenDoyangProvider = Provider<AlmacenDoyang>(
  (ref) => AlmacenArchivoDoyang(),
);

final configBackendDoyangProvider = Provider<ConfigBackendDoyang>(
  (ref) => ConfigBackendDoyang.desdeEntorno(),
);

final clienteRedDoyangProvider = Provider<ClienteRedDoyang>(
  (ref) => const ClienteRedDoyang(),
);

/// La computadora de recepción (Windows) sincroniza sola cada 30 segundos
/// cuando se compiló con la dirección del servidor (`--dart-define
/// MI_DOYANG_API_URL=...`). Así le llegan las calificaciones del sinodal sin
/// apretar nada. Celulares y tablets nunca suben el estado de la academia.
final sincronizacionAutomaticaProvider = Provider<bool>(
  (ref) =>
      const bool.hasEnvironment('MI_DOYANG_API_URL') &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.windows,
);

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
  final int revision;

  const EstadoAppDoyang({
    required this.motor,
    this.mostrarInicio = true,
    required this.rolActivo,
    this.rolDeSesion,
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
  }) {
    return EstadoAppDoyang(
      motor: motor ?? this.motor,
      mostrarInicio: mostrarInicio ?? this.mostrarInicio,
      rolActivo: rolActivo ?? this.rolActivo,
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
      revision: revision + 1,
    );
  }
}

class ControladorDoyang extends Notifier<EstadoAppDoyang> {
  @override
  EstadoAppDoyang build() {
    final motor = MotorDoyang.demo();
    final iniciarEnInicio = ref.watch(iniciarEnPantallaInicioProvider);
    unawaited(cargarDesdeAlmacen());
    if (ref.watch(sincronizacionAutomaticaProvider)) {
      final reloj = Timer.periodic(
        const Duration(seconds: 30),
        (_) => unawaited(sincronizarConServidorDoyang(silencioso: true)),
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

  Future<void> cargarDesdeAlmacen() async {
    final almacen = ref.read(almacenDoyangProvider);
    final json = await almacen.leer();
    if (json == null) return;
    try {
      final motorRestaurado = MotorDoyang.fromJson(json);
      final tutoresActivos =
          motorRestaurado.tutores.where((t) => !t.bloqueadoArco).toList();
      final primerTutor = tutoresActivos.isNotEmpty
          ? tutoresActivos.first.id
          : (motorRestaurado.tutores.isNotEmpty
              ? motorRestaurado.tutores.first.id
              : 'tutor-laura');
      final hijosPrimerTutor = motorRestaurado.hijosDeTutor(
        primerTutor,
        incluirBloqueados: false,
      );
      final primerHijo = hijosPrimerTutor.isNotEmpty
          ? hijosPrimerTutor.first.id
          : (motorRestaurado.alumnosActivos.isNotEmpty
              ? motorRestaurado.alumnosActivos.first.id
              : 'alumno-mateo');
      state = state.copyWith(
        motor: motorRestaurado,
        tutorSeleccionadoId: primerTutor,
        hijoSeleccionadoId: primerHijo,
      );
    } on Object {
      // Si el archivo previo está corrupto, se mantiene el estado semilla limpio.
    }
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
    unawaited(
      ref
          .read(almacenDoyangProvider)
          .guardar(state.motor.toJson())
          .catchError((Object _) {}),
    );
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
      rolActivo: RolUsuario.dueno,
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
      _persistir(error: e.toString());
    }
  }

  void cambiarRolActivo(RolUsuario nuevoRol) {
    // Con sesión, el rol lo decide el servidor, no un botón.
    final rolSesion = state.rolDeSesion;
    if (rolSesion != null && nuevoRol != rolSesion) {
      final esAdmin = rolSesion == RolUsuario.dueno || rolSesion == RolUsuario.recepcion;
      final pideAdmin = nuevoRol == RolUsuario.dueno || nuevoRol == RolUsuario.recepcion;
      if (!(esAdmin && pideAdmin)) return;
    }
    state = state.copyWith(
      rolActivo: nuevoRol,
      limpiarAvisoExito: true,
      limpiarAvisoError: true,
    );
  }

  void cambiarSeccionRecepcion(int index) {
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
      _persistir(error: e.toString());
      return false;
    }
  }

  bool guardarGradoPersonalizado(GradoCinta grado) {
    try {
      state.motor.guardarGradoCinta(grado, rolActor: RolUsuario.dueno);
      _persistir(exito: 'Grado ${grado.codigo} (${grado.nombre}) guardado.');
      return true;
    } on Object catch (e) {
      _persistir(error: e.toString());
      return false;
    }
  }

  // ── M2 · Alta de Familias, Alumnos, Privacidad LFPDPPP 2025 y Asistencia ─

  String _generarTutorIdUnico() {
    var n = state.motor.tutores.length + 1;
    while (state.motor.tutores.any((t) => t.id == 'tutor-$n')) {
      n++;
    }
    return 'tutor-$n';
  }

  String _generarAlumnoIdUnico() {
    var n = state.motor.alumnos.length + 1;
    while (state.motor.alumnos.any((a) => a.id == 'alumno-$n')) {
      n++;
    }
    return 'alumno-$n';
  }

  bool registrarFamiliaYAlumno({
    required String nombreTutor,
    required String telefonoWhatsapp,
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
    required SexoRama sexoRama,
    required String gradoActualId,
    required String horarioGrupo,
    String? tipoSangreOpcional,
    String? alergiasCuidadosOpcional,
    String? tutorExistenteId,
  }) {
    try {
      final motor = state.motor;
      late final TutorFamilia tutor;
      if (tutorExistenteId != null && tutorExistenteId.isNotEmpty) {
        final base = motor.obtenerTutorPorId(tutorExistenteId);
        tutor = base.copyWith(
          consentimiento: base.consentimiento.copyWith(
            declaracionPatriaPotestad: declaracionPatriaPotestad,
            aceptoAvisoIntegral: aceptoAvisoIntegral,
            consentimientoSaludExpreso: consentimientoSaludExpreso,
            consentimientoFotoInterna: consentimientoFotoInterna,
            consentimientoPromociones: consentimientoPromociones,
          ),
        );
      } else {
        final nuevoTutorId = _generarTutorIdUnico();
        tutor = TutorFamilia(
          id: nuevoTutorId,
          academiaId: motor.academia.id,
          nombreCompleto: nombreTutor.trim(),
          telefonoWhatsapp: telefonoWhatsapp.trim(),
          correo: correoTutor.trim(),
          parentesco: parentesco.trim(),
          consentimiento: ConsentimientoTutor(
            tutorId: nuevoTutorId,
            declaracionPatriaPotestad: declaracionPatriaPotestad,
            aceptoAvisoIntegral: aceptoAvisoIntegral,
            consentimientoSaludExpreso: consentimientoSaludExpreso,
            consentimientoFotoInterna: consentimientoFotoInterna,
            consentimientoPromociones: consentimientoPromociones,
            versionAviso: 'v2026.1-LFPDPPP',
            registradoEnIso: '2026-11-23T18:30:00Z',
          ),
        );
      }

      final nuevoAlumnoId = _generarAlumnoIdUnico();
      final alumno = Alumno(
        id: nuevoAlumnoId,
        academiaId: motor.academia.id,
        tutorId: tutor.id,
        nombre: nombreAlumno.trim(),
        apellidos: apellidosAlumno.trim(),
        fechaNacimientoIso: fechaNacimientoIso.trim(),
        sexoRama: sexoRama,
        gradoActualId: gradoActualId,
        fechaUltimoGradoIso: '2026-11-23',
        asistenciasEnGradoActual: 0,
        horarioGrupo: horarioGrupo.trim(),
        tipoSangreOpcional:
            (tipoSangreOpcional != null && tipoSangreOpcional.trim().isNotEmpty)
                ? tipoSangreOpcional.trim()
                : null,
        alergiasCuidadosOpcional: (alergiasCuidadosOpcional != null &&
                alergiasCuidadosOpcional.trim().isNotEmpty)
            ? alergiasCuidadosOpcional.trim()
            : null,
        telefonoEmergenciaOpcional: tutor.telefonoWhatsapp,
        codigoQr: 'DOYANG-QR-${nuevoAlumnoId.toUpperCase()}',
      );

      // Validar LFPDPPP 2025 antes de mutar el padrón para evitar tutores huérfanos.
      validarPrivacidadAlumno(alumno: alumno, tutor: tutor);
      motor.registrarTutor(tutor);
      motor.registrarAlumno(alumno);
      _persistir(
        tutorSeleccionadoId: tutor.id,
        hijoSeleccionadoId: alumno.id,
        exito:
            'Expediente de ${alumno.nombreCompleto} registrado conforme a LFPDPPP 2025.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: e.toString());
      return false;
    }
  }

  bool registrarAsistenciaAlumno({
    required String alumnoId,
    String fechaDiaIso = '2026-11-23',
    MetodoAsistencia metodo = MetodoAsistencia.qr,
  }) {
    try {
      final asistencia = state.motor.registrarAsistencia(
        alumnoId: alumnoId,
        fechaDiaIso: fechaDiaIso,
        metodo: metodo,
      );
      final alumno = state.motor.obtenerAlumnoPorId(alumnoId);
      _persistir(
        exito:
            'Asistencia registrada (${asistencia.metodo.name.toUpperCase()}) para ${alumno.nombreCompleto}.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: e.toString());
      return false;
    }
  }

  // ── M3 · Caja Offline-First, Mensualidades, Cobros y Tickets ─────────────

  void generarMensualidadesFamiliaSeleccionada({String periodo = '2026-12'}) {
    try {
      final generados = state.motor.generarMensualidadesFamilia(
        tutorId: state.tutorActual.id,
        periodo: periodo,
      );
      _persistir(
        exito: generados.isEmpty
            ? 'Las mensualidades del periodo $periodo ya estaban generadas.'
            : 'Se generaron ${generados.length} cargo(s) de mensualidad con descuento familiar.',
      );
    } on Object catch (e) {
      _persistir(error: e.toString());
    }
  }

  void aplicarMoraVencidos({String fechaCorteIso = '2026-12-06'}) {
    final aplicados =
        state.motor.aplicarRecargosMora(fechaCorteIso: fechaCorteIso);
    _persistir(
      exito: 'Recargo por mora aplicado a $aplicados mensualidad(es) vencida(s).',
    );
  }

  TicketPago? cobrarCargos({
    required String tutorId,
    required Map<String, int> abonosPorCargoId,
    required MetodoPago metodoPago,
    String? referenciaPagoOpcional,
  }) {
    try {
      final ticket = state.motor.registrarCobro(
        tutorId: tutorId,
        abonosPorCargoId: abonosPorCargoId,
        metodoPago: metodoPago,
        referenciaPagoOpcional: referenciaPagoOpcional,
      );
      _persistir(
        exito:
            'Ticket ${ticket.folio} emitido por ${formatearMxn(ticket.totalPagadoCentavos)}.',
        ticketId: ticket.id,
      );
      return ticket;
    } on Object catch (e) {
      _persistir(error: e.toString());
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
      _persistir(
        exito:
            'Ticket ${cancelado.folio} cancelado (${cancelado.folioReversoOpcional}).',
        ticketId: cancelado.id,
      );
      return true;
    } on Object catch (e) {
      _persistir(error: e.toString());
      return false;
    }
  }

  void sincronizarColaOutbox() {
    unawaited(sincronizarConServidorDoyang());
  }

  /// BUG-008: Candado anti-reentrada `sincronizando` y separación real entre éxito y rechazo HTTP.
  ///
  /// Ida y vuelta con el servidor de la academia:
  /// 1. sube lo que hizo esta computadora y su estado completo;
  /// 2. trae lo que mandaron tablets y celulares (calificaciones y firmas del
  ///    sinodal, asistencias) y lo aplica;
  /// 3. si llegó algo, vuelve a subir el estado para que todos lo vean.
  ///
  /// [silencioso]: la vuelta automática de cada 30 segundos solo avisa cuando
  /// llega algo o cuando el servidor rechaza algo, no cada vez.
  Future<void> sincronizarConServidorDoyang({bool silencioso = false}) async {
    if (state.sincronizando) return;
    final config = ref.read(configBackendDoyangProvider);
    final motor = state.motor;
    final pendientes = motor.colaOutbox.where((e) => !e.sincronizado).length;
    if (!config.estaConfigurado) {
      if (!silencioso) {
        _persistir(
          exito: 'Modo local offline: $pendientes operación(es) resguardadas en disco.',
        );
      }
      return;
    }
    state = state.copyWith(sincronizando: true);
    final cliente = ref.read(clienteRedDoyangProvider);
    try {
      final token = await cliente.iniciarSesionComputadora(config);
      await cliente.subirEstado(config, token, motor);

      var aplicados = 0;
      var promovidos = 0;
      final omitidos = <CambioOmitido>[];
      var hayMas = true;
      var vueltas = 0;
      while (hayMas && vueltas < 20) {
        vueltas++;
        final paquete = await cliente.traerCambios(
          config,
          token,
          desde: motor.ultimaSecuenciaCambiosRemotos,
        );
        if (paquete.cambios.isEmpty) break;
        final r = motor.aplicarCambiosRemotos(paquete.cambios);
        aplicados += r.aplicados;
        promovidos += r.promovidos;
        omitidos.addAll(r.omitidos);
        hayMas = paquete.hayMas;
      }
      if (aplicados > 0 || omitidos.isNotEmpty) {
        await cliente.subirEstado(config, token, motor);
      }
      state = state.copyWith(sincronizando: false);

      final resumen = ResultadoCambiosRemotos(
        aplicados: aplicados,
        omitidos: omitidos,
        firmas: const <ResultadoFirmaBloque>[],
        ultimaSecuencia: motor.ultimaSecuenciaCambiosRemotos,
      ).resumen;
      final frasePromovidos = promovidos == 0
          ? ''
          : promovidos == 1
              ? ' 1 alumno subió de grado.'
              : ' $promovidos alumnos subieron de grado.';
      if (resumen != null) {
        if (omitidos.isNotEmpty) {
          _persistir(error: '$resumen$frasePromovidos');
        } else {
          _persistir(exito: '$resumen$frasePromovidos');
        }
      } else if (!silencioso) {
        _persistir(
          exito: pendientes == 0
              ? 'Todo está al día con el servidor de la academia.'
              : 'Sincronizado con el servidor: $pendientes operación(es) enviadas.',
        );
      }
    } on ErrorRedDoyang catch (e) {
      state = state.copyWith(sincronizando: false);
      if (silencioso && e.sinConexion) return;
      _persistir(
        error: e.sinConexion
            ? 'Servidor fuera de línea: $pendientes operación(es) seguras en disco local.'
            : '${e.mensaje} La cola local sigue protegida.',
      );
    } on Object catch (e) {
      state = state.copyWith(sincronizando: false);
      if (silencioso) return;
      _persistir(error: 'Error al sincronizar la cola: $e');
    }
  }

  /// QR para la tablet del sinodal. Primero sube el estado, para que el
  /// servidor tenga los bloques y números de ese examen.
  Future<QrSinodal> generarQrSinodal({
    required String convocatoriaId,
    required String nombreSinodal,
  }) async {
    final config = ref.read(configBackendDoyangProvider);
    if (!config.estaConfigurado) {
      throw const ErrorRedDoyang(
        'Esta computadora no tiene la dirección del servidor de la academia.',
      );
    }
    final cliente = ref.read(clienteRedDoyangProvider);
    final token = await cliente.iniciarSesionComputadora(config);
    await cliente.subirEstado(config, token, state.motor);
    final qr = await cliente.pedirQrSinodal(
      config,
      token,
      convocatoriaId: convocatoriaId,
      nombreSinodal: nombreSinodal,
    );
    _persistir();
    return qr;
  }

  bool registrarNuevoGasto({
    required String concepto,
    required CategoriaGasto categoria,
    required int montoCentavos,
    MetodoPago metodoPago = MetodoPago.efectivo,
    String? referenciaOpcional,
    String fechaIso = '2026-11-24',
  }) {
    try {
      final gasto = state.motor.registrarGasto(
        concepto: concepto,
        categoria: categoria,
        montoCentavos: montoCentavos,
        metodoPago: metodoPago,
        referenciaOpcional: referenciaOpcional,
        fechaIso: fechaIso,
      );
      _persistir(
        exito:
            'Gasto registrado: ${gasto.concepto} (${formatearMxn(gasto.montoCentavos)}).',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: e.toString());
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
      _persistir(error: e.toString());
      return false;
    }
  }

  // ── M4 · Grados y Exámenes Internos ──────────────────────────────────────

  InscripcionExamen? inscribirAExamen({
    required String convocatoriaId,
    required String alumnoId,
    bool consentimientoTutorAceptado = true,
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
      );
      _persistir(
        exito:
            'Alumno inscrito a examen. Cargo generado en caja listo para cobro.',
      );
      return insc;
    } on Object catch (e) {
      _persistir(error: e.toString());
      return null;
    }
  }

  String _ahoraIso() => DateTime.now().toUtc().toIso8601String();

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
      final insc0 = state.motor.inscripcionesExamen
          .firstWhere((i) => i.id == inscripcionExamenId);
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
      final insc = state.motor.registrarEvaluacionExamen(
        inscripcionExamenId: inscripcionExamenId,
        evaluacion: evaluacion,
        exigirPagoDerechoExamen: exigirPagoDerechoExamen,
      );
      final alumno = state.motor.obtenerAlumnoPorId(insc.alumnoId);
      final gradoNuevo = state.motor.obtenerGradoPorId(alumno.gradoActualId);
      _persistir(
        exito: evaluacion.aprobado
            ? '¡Examen aprobado! ${alumno.nombreCompleto} ascendió a ${gradoNuevo.codigo} (${gradoNuevo.nombre}).'
            : 'Evaluación de examen registrada para ${alumno.nombreCompleto}.',
      );
      return true;
    } on Object catch (e) {
      _persistir(error: e.toString());
      return false;
    }
  }

  // ── Día del examen ────────────────────────────────────────────────────────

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
      _persistir(error: e.toString());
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
      _persistir(error: e.toString());
      return false;
    }
  }

  bool fijarNumerosExamen(String convocatoriaId) {
    try {
      state.motor.fijarNumerosExamen(convocatoriaId);
      _persistir(exito: 'Números fijos. Ya puedes imprimir las pegatinas.');
      return true;
    } on Object catch (e) {
      _persistir(error: e.toString());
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
      _persistir(error: e.toString());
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
      _persistir(error: e.toString());
      return false;
    }
  }

  bool comentarExamen({
    required String inscripcionExamenId,
    String? observaciones,
    String? trazosSPenJson,
  }) {
    try {
      state.motor.comentarExamen(
        inscripcionExamenId: inscripcionExamenId,
        observaciones: observaciones,
        trazosSPenJson: trazosSPenJson,
        evaluadoEnIso: _ahoraIso(),
      );
      _persistir();
      return true;
    } on Object catch (e) {
      _persistir(error: e.toString());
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
      _persistir(error: e.toString());
      return false;
    }
  }

  ResultadoFirmaBloque? firmarBloqueExamen({
    required String convocatoriaId,
    required int bloque,
    required String firmadoPor,
  }) {
    try {
      final r = state.motor.firmarBloqueExamen(
        convocatoriaId: convocatoriaId,
        bloque: bloque,
        firmadoPor: firmadoPor,
        firmadoEnIso: _ahoraIso(),
      );
      _persistir(
        exito: 'Bloque $bloque firmado: ${r.promovidos.length} suben de grado'
            '${r.pendientesDePago.isEmpty ? '' : ', ${r.pendientesDePago.length} esperan su pago'}.',
      );
      return r;
    } on Object catch (e) {
      _persistir(error: e.toString());
      return null;
    }
  }

  // ── M5 · Equipo e Inventario del Dojang ──────────────────────────────────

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
      return pedido;
    } on Object catch (e) {
      _persistir(error: e.toString());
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
      _persistir(error: e.toString());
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
      return insc;
    } on Object catch (e) {
      _persistir(error: e.toString());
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
      _persistir(error: e.toString());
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

  Future<void> exportarTicketImprimible(TicketPago ticket) async {
    try {
      final ruta = await ExportadorComprobantesLocal.guardarComprobanteHtml(
        ticket: ticket,
        academia: state.motor.academia,
      );
      _persistir(
        exito: 'Comprobante HTML/PDF guardado: $ruta',
      );
    } on Object catch (e) {
      _persistir(error: 'No se pudo exportar el comprobante: $e');
    }
  }

  Future<void> exportarTicketEscPos(TicketPago ticket) async {
    try {
      final ruta = await ExportadorComprobantesLocal.guardarComprobanteEscPos(
        ticket: ticket,
        academia: state.motor.academia,
        anchoColumnas: state.anchoTicketColumnas,
      );
      _persistir(
        exito:
            'Archivo térmico ESC/POS (${state.anchoTicketColumnas} col) listo: $ruta',
      );
    } on Object catch (e) {
      _persistir(error: 'No se pudo generar el ticket ESC/POS: $e');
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
      _persistir(error: e.toString());
    }
  }
}
