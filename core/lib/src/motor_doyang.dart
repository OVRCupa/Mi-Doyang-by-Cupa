import 'dart:convert';
import 'dart:math' as math;

import 'academia.dart';
import 'caja_tickets.dart';
import 'calendario.dart';
import 'dia_examen.dart';
import 'equipo.dart';
import 'examenes.dart';
import 'familia_alumnos.dart';
import 'cobranza.dart';
import 'solicitudes.dart';
import 'gastos.dart';
import 'grupos.dart';
import 'importador_alumnos_csv.dart' show normalizarWhatsapp10Digitos;
import 'nomina.dart';
import 'prospectos.dart';
import 'reloj.dart';
import 'reporte_mes.dart';
import 'sincronizacion.dart';
import 'torneos.dart';

/// Resumen de asistencia en porcentaje de un alumno desde su último examen.
class ResumenAsistenciaAlumno {
  final String alumnoId;
  final int presentes;
  final int faltas;
  final int justificadas;
  final String fechaInicioConteoIso;

  const ResumenAsistenciaAlumno({
    required this.alumnoId,
    required this.presentes,
    required this.faltas,
    required this.justificadas,
    required this.fechaInicioConteoIso,
  });

  int get totalComputables => presentes + faltas;

  /// Porcentaje = P / (P + F). La J no cuenta ni a favor ni en contra.
  int get porcentaje {
    if (totalComputables == 0) return 0;
    return ((presentes * 100) / totalComputables).round();
  }
}

/// Bloque de clase programado para un día específico; agrupa grupos que
/// entrenan a la misma hora ("Clase junta").
class ClaseProgramadaDia {
  final String fechaDiaIso;
  final String horaInicio;
  final String horaFin;
  final List<GrupoAcademia> grupos;

  const ClaseProgramadaDia({
    required this.fechaDiaIso,
    required this.horaInicio,
    required this.horaFin,
    required this.grupos,
  });

  bool get esClaseJunta => grupos.length > 1;
  String get horarioLegible => formatearRangoHorario(horaInicio, horaFin);
}

/// Evento de mutación en la cola local (`outbox`) para sincronización
/// offline-first idempotente con Supabase (D-05).
class EventoOutbox {
  final String id;
  final String academiaId;
  final String tipoOperacion;
  final String entidadId;
  final String creadoEnIso;
  final Map<String, dynamic> payload;
  final bool sincronizado;

  EventoOutbox({
    required this.id,
    required this.academiaId,
    required this.tipoOperacion,
    required this.entidadId,
    required this.creadoEnIso,
    required Map<String, dynamic> payload,
    this.sincronizado = false,
  }) : payload = Map<String, dynamic>.unmodifiable(payload);

  EventoOutbox copyWith({
    bool? sincronizado,
  }) {
    return EventoOutbox(
      id: id,
      academiaId: academiaId,
      tipoOperacion: tipoOperacion,
      entidadId: entidadId,
      creadoEnIso: creadoEnIso,
      payload: payload,
      sincronizado: sincronizado ?? this.sincronizado,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'academiaId': academiaId,
        'tipoOperacion': tipoOperacion,
        'entidadId': entidadId,
        'creadoEnIso': creadoEnIso,
        'payload': payload,
        'sincronizado': sincronizado,
      };

  factory EventoOutbox.fromJson(Map<String, dynamic> json) {
    return EventoOutbox(
      id: json['id'] as String,
      academiaId: json['academiaId'] as String,
      tipoOperacion: json['tipoOperacion'] as String,
      entidadId: json['entidadId'] as String,
      creadoEnIso: json['creadoEnIso'] as String,
      payload: Map<String, dynamic>.from(json['payload'] as Map),
      sincronizado: (json['sincronizado'] as bool?) ?? false,
    );
  }
}

/// Entrada inmutable en la bitácora de auditoría para acciones sensibles
/// (datos de salud, cancelación de tickets, exportación y baja ARCO).
class EntradaBitacoraAuditoria {
  final String id;
  final String academiaId;
  final String actorUsuarioId;
  final RolUsuario rolActor;
  final String accion;
  final String entidad;
  final String registroId;
  final String detalle;
  final String fechaIso;

  const EntradaBitacoraAuditoria({
    required this.id,
    required this.academiaId,
    required this.actorUsuarioId,
    required this.rolActor,
    required this.accion,
    required this.entidad,
    required this.registroId,
    required this.detalle,
    required this.fechaIso,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'academiaId': academiaId,
        'actorUsuarioId': actorUsuarioId,
        'rolActor': rolActor.name,
        'accion': accion,
        'entidad': entidad,
        'registroId': registroId,
        'detalle': detalle,
        'fechaIso': fechaIso,
      };

  factory EntradaBitacoraAuditoria.fromJson(Map<String, dynamic> json) {
    return EntradaBitacoraAuditoria(
      id: json['id'] as String,
      academiaId: json['academiaId'] as String,
      actorUsuarioId: json['actorUsuarioId'] as String,
      rolActor: RolUsuario.values.byName(json['rolActor'] as String),
      accion: json['accion'] as String,
      entidad: json['entidad'] as String,
      registroId: json['registroId'] as String,
      detalle: json['detalle'] as String,
      fechaIso: json['fechaIso'] as String,
    );
  }
}

/// Resumen financiero del corte de caja de la academia.
class ResumenCorteCaja {
  final int totalCobradoCentavos;
  final int totalEfectivoCentavos;
  final int totalTransferenciaCentavos;
  final int totalTerminalCentavos;
  final int ticketsVigentesCount;
  final int ticketsCanceladosCount;
  final Map<TipoCargo, int> ingresosPorTipoCentavos;

  const ResumenCorteCaja({
    required this.totalCobradoCentavos,
    required this.totalEfectivoCentavos,
    required this.totalTransferenciaCentavos,
    required this.totalTerminalCentavos,
    required this.ticketsVigentesCount,
    required this.ticketsCanceladosCount,
    required this.ingresosPorTipoCentavos,
  });
}

/// Orquestador del dominio de **Mi Doyang by Cupa** (M1 a M6, RBAC, ARCO y Outbox).
class MotorDoyang {
  AcademiaConfig academia;
  final List<GradoCinta> grados;
  final List<TutorFamilia> tutores;
  final List<Alumno> alumnos;
  final List<Asistencia> asistencias;
  final List<CargoCuenta> cargos;
  final List<TicketPago> tickets;
  final List<GastoAcademia> gastos;
  final List<CierreCaja> cierresCaja;

  /// Inscripciones que mandaron las familias y recepción no ha revisado.
  final List<SolicitudInscripcion> solicitudesInscripcion;

  /// Quienes preguntaron por clases y todavía no son alumnos.
  final List<Prospecto> prospectos;
  final List<ConvocatoriaExamen> convocatoriasExamen;
  final List<InscripcionExamen> inscripcionesExamen;
  final List<RegistroHistorialGrado> historialGrados;
  final List<ProductoEquipo> productosEquipo;
  final List<PedidoEquipo> pedidosEquipo;
  final List<Torneo> torneos;
  final List<InscripcionTorneo> inscripcionesTorneo;
  final List<EventoOutbox> colaOutbox;
  final List<EntradaBitacoraAuditoria> bitacoraAuditoria;
  final List<PuestoPersonal> puestosPersonal;
  final List<PersonalAcademia> personalAcademia;
  final List<PagoSueldo> pagosSueldo;
  final List<GrupoAcademia> gruposAcademia;
  final List<EventoCalendario> eventosCalendario;

  int _secuenciaInterna;

  /// Último consecutivo de ids que usó este aparato.
  int get secuenciaInterna => _secuenciaInterna;

  /// Última secuencia de cambios de tablets y celulares que esta computadora
  /// ya trajo del servidor. La siguiente vez pide solo lo que llegó después.
  int ultimaSecuenciaCambiosRemotos;

  /// Id del cambio que tiene esa secuencia, o `null` si no se sabe. Si el
  /// servidor tiene otro en ese número, se restauró de un respaldo.
  String? ultimoCambioRemotoIdOpcional;

  /// Ids de los últimos cambios recibidos. Si hay que volver a pedirlos, los que
  /// ya se aplicaron no pisan lo que recepción corrigió después.
  final List<String> idsCambiosRemotos;

  static const int _maxIdsCambiosRemotos = 2000;

  /// Base de datos del servidor con la que se comparte este estado, o `null` si
  /// nunca se ha sincronizado. Sirve para no encimar los datos de otra academia.
  String? identidadServidorOpcional;

  /// Lo que mandaron las tablets y no se aplicó. Viaja en el estado para que la
  /// tablet que lo mandó se entere.
  final List<CambioOmitido> cambiosOmitidos;

  /// Prefijo propio de este aparato (computadora o tablet de recepción) para
  /// ids y folios, o `null` si nunca se le dio uno. Dos aparatos que cobran a
  /// la vez sin internet nunca deben repetir un folio, así que cada uno tiene
  /// el suyo. Es de este aparato: no viaja al servidor.
  String? prefijoAparatoOpcional;

  /// El servidor ya apartó ese prefijo para este aparato.
  bool prefijoApartado;

  /// Cuándo se quitaron los datos de ejemplo. Con esto el servidor distingue el
  /// antes del después y los otros aparatos ya no regresan lo de ejemplo.
  String? empezadoEnIsoOpcional;

  /// Último consecutivo usado por prefijo y año (`CAJA1-2026-`) cuyos tickets
  /// ya no están. Un folio emitido nunca se repite.
  final Map<String, int> foliosUsados;

  static final RegExp _patronPrefijo = RegExp(r'^[A-Z0-9]{2,12}$');

  static const int _maxCambiosOmitidos = 200;

  MotorDoyang({
    required this.academia,
    List<GradoCinta>? grados,
    List<TutorFamilia>? tutores,
    List<Alumno>? alumnos,
    List<Asistencia>? asistencias,
    List<CargoCuenta>? cargos,
    List<TicketPago>? tickets,
    List<GastoAcademia>? gastos,
    List<CierreCaja>? cierresCaja,
    List<SolicitudInscripcion>? solicitudesInscripcion,
    List<Prospecto>? prospectos,
    List<ConvocatoriaExamen>? convocatoriasExamen,
    List<InscripcionExamen>? inscripcionesExamen,
    List<RegistroHistorialGrado>? historialGrados,
    List<ProductoEquipo>? productosEquipo,
    List<PedidoEquipo>? pedidosEquipo,
    List<Torneo>? torneos,
    List<InscripcionTorneo>? inscripcionesTorneo,
    List<EventoOutbox>? colaOutbox,
    List<EntradaBitacoraAuditoria>? bitacoraAuditoria,
    List<PuestoPersonal>? puestosPersonal,
    List<PersonalAcademia>? personalAcademia,
    List<PagoSueldo>? pagosSueldo,
    List<GrupoAcademia>? gruposAcademia,
    List<EventoCalendario>? eventosCalendario,
    int secuenciaInterna = 100,
    this.ultimaSecuenciaCambiosRemotos = 0,
    this.ultimoCambioRemotoIdOpcional,
    List<String>? idsCambiosRemotos,
    this.identidadServidorOpcional,
    List<CambioOmitido>? cambiosOmitidos,
    this.prefijoAparatoOpcional,
    this.prefijoApartado = false,
    this.empezadoEnIsoOpcional,
    Map<String, int>? foliosUsados,
  })  : foliosUsados = Map<String, int>.from(foliosUsados ?? const <String, int>{}),
        idsCambiosRemotos =
            List<String>.from(idsCambiosRemotos ?? const <String>[]),
        cambiosOmitidos =
            List<CambioOmitido>.from(cambiosOmitidos ?? const <CambioOmitido>[]),
        grados = List<GradoCinta>.from(
          grados ?? EscalafonGrados.taekwondoWtMexico(),
        )..sort((a, b) => a.orden.compareTo(b.orden)),
        tutores = List<TutorFamilia>.from(tutores ?? const <TutorFamilia>[]),
        alumnos = List<Alumno>.from(alumnos ?? const <Alumno>[]),
        asistencias =
            List<Asistencia>.from(asistencias ?? const <Asistencia>[]),
        cargos = List<CargoCuenta>.from(cargos ?? const <CargoCuenta>[]),
        tickets = List<TicketPago>.from(tickets ?? const <TicketPago>[]),
        gastos = List<GastoAcademia>.from(gastos ?? const <GastoAcademia>[]),
        cierresCaja = List<CierreCaja>.from(cierresCaja ?? const <CierreCaja>[]),
        solicitudesInscripcion = List<SolicitudInscripcion>.from(
          solicitudesInscripcion ?? const <SolicitudInscripcion>[],
        ),
        prospectos = List<Prospecto>.from(prospectos ?? const <Prospecto>[]),
        convocatoriasExamen = List<ConvocatoriaExamen>.from(
          convocatoriasExamen ?? const <ConvocatoriaExamen>[],
        ),
        inscripcionesExamen = List<InscripcionExamen>.from(
          inscripcionesExamen ?? const <InscripcionExamen>[],
        ),
        puestosPersonal = List<PuestoPersonal>.from(
          puestosPersonal ??
              <PuestoPersonal>[
                PuestoPersonal(
                  id: 'puesto-instructor',
                  academiaId: academia.id,
                  nombre: 'Instructor',
                ),
                PuestoPersonal(
                  id: 'puesto-asistente',
                  academiaId: academia.id,
                  nombre: 'Asistente',
                ),
                PuestoPersonal(
                  id: 'puesto-recepcion',
                  academiaId: academia.id,
                  nombre: 'Recepción',
                ),
              ],
        ),
        personalAcademia = List<PersonalAcademia>.from(
          personalAcademia ?? const <PersonalAcademia>[],
        ),
        pagosSueldo = List<PagoSueldo>.from(
          pagosSueldo ?? const <PagoSueldo>[],
        ),
        gruposAcademia = List<GrupoAcademia>.from(
          gruposAcademia ?? const <GrupoAcademia>[],
        ),
        eventosCalendario = List<EventoCalendario>.from(
          eventosCalendario ?? const <EventoCalendario>[],
        ),
        historialGrados = List<RegistroHistorialGrado>.from(
          historialGrados ?? const <RegistroHistorialGrado>[],
        ),
        productosEquipo = List<ProductoEquipo>.from(
          productosEquipo ?? const <ProductoEquipo>[],
        ),
        pedidosEquipo =
            List<PedidoEquipo>.from(pedidosEquipo ?? const <PedidoEquipo>[]),
        torneos = List<Torneo>.from(torneos ?? const <Torneo>[]),
        inscripcionesTorneo = List<InscripcionTorneo>.from(
          inscripcionesTorneo ?? const <InscripcionTorneo>[],
        ),
        colaOutbox =
            List<EventoOutbox>.from(colaOutbox ?? const <EventoOutbox>[]),
        bitacoraAuditoria = List<EntradaBitacoraAuditoria>.from(
          bitacoraAuditoria ?? const <EntradaBitacoraAuditoria>[],
        ),
        _secuenciaInterna = secuenciaInterna;

  /// Prefijo con el que este aparato arma ids y folios. Sin uno propio, usa el
  /// de la caja de la academia (como antes de tener varios aparatos).
  String get prefijoAparato {
    final propio = prefijoAparatoOpcional?.trim().toUpperCase() ?? '';
    if (propio.isNotEmpty) return propio;
    final caja = academia.prefijoCaja.trim().toUpperCase();
    return caja.isEmpty ? 'CAJA1' : caja;
  }

  /// Le da a este aparato su prefijo propio (por ejemplo `CAJA1` o `TAB1`).
  /// Solo letras mayúsculas y números, de 2 a 12.
  void asignarPrefijoAparato(String prefijo, {bool apartado = false}) {
    final limpio = prefijo.trim().toUpperCase();
    if (!_patronPrefijo.hasMatch(limpio)) {
      throw ArgumentError(
        'El prefijo del aparato debe tener de 2 a 12 letras o números, sin espacios.',
      );
    }
    prefijoAparatoOpcional = limpio;
    prefijoApartado = apartado;
  }

  /// Id para un tutor o alumno nuevo. Lleva el prefijo de este aparato: dos que
  /// dan de alta a la vez no se pisan.
  String nuevoIdDeFamilia(String tipo) => _siguienteId(tipo);

  String _siguienteId(String prefijo) {
    _secuenciaInterna++;
    return '$prefijo-$prefijoAparato-$_secuenciaInterna';
  }

  /// Siguiente consecutivo de folio de este aparato en ese año. Cuenta solo
  /// sus propios folios: los de otros aparatos llevan otro prefijo.
  int _siguienteConsecutivoFolio(String anio) {
    final inicio = '$prefijoAparato-$anio-';
    var mayor = foliosUsados[inicio] ?? 0;
    for (final t in tickets) {
      if (!t.folio.startsWith(inicio)) continue;
      final n = int.tryParse(t.folio.substring(inicio.length)) ?? 0;
      if (n > mayor) mayor = n;
    }
    return mayor + 1;
  }

  /// Mientras se aplica un cambio de otro aparato no se vuelve a mandar.
  bool _aplicandoRemoto = false;

  void _sinReenviar(void Function() accion) {
    _aplicandoRemoto = true;
    try {
      accion();
    } finally {
      _aplicandoRemoto = false;
    }
  }

  /// El registro completo más la lista de lo que cambió: así, si otro aparato
  /// tocó otro dato del mismo registro, no se pierde ninguno de los dos.
  static Map<String, dynamic> _conCampos(
    Map<String, dynamic> antes,
    Map<String, dynamic> despues,
  ) =>
      <String, dynamic>{
        ...despues,
        'camposCambiados': <String>[
          for (final k in <String>{...antes.keys, ...despues.keys})
            if (jsonEncode(antes[k]) != jsonEncode(despues[k])) k,
        ],
      };

  void _encolarOutbox({
    required String tipoOperacion,
    required String entidadId,
    required Map<String, dynamic> payload,
    String? fechaIso,
  }) {
    if (_aplicandoRemoto) return;
    colaOutbox.add(
      EventoOutbox(
        id: _siguienteId('outbox'),
        academiaId: academia.id,
        tipoOperacion: tipoOperacion,
        entidadId: entidadId,
        creadoEnIso: fechaIso ?? ahoraIso(),
        payload: payload,
      ),
    );
  }

  void _registrarBitacora({
    required String actorUsuarioId,
    required RolUsuario rolActor,
    required String accion,
    required String entidad,
    required String registroId,
    required String detalle,
    String? fechaIso,
  }) {
    bitacoraAuditoria.add(
      EntradaBitacoraAuditoria(
        id: _siguienteId('aud'),
        academiaId: academia.id,
        actorUsuarioId: actorUsuarioId,
        rolActor: rolActor,
        accion: accion,
        entidad: entidad,
        registroId: registroId,
        detalle: detalle,
        fechaIso: fechaIso ?? ahoraIso(),
      ),
    );
  }

  static const _accionRespaldo = 'CREAR_RESPALDO';
  static const _accionRestaurar = 'RESTAURAR_RESPALDO';

  /// Cuándo se hizo el último respaldo de estos datos, o `null` si nunca.
  String? get ultimoRespaldoIso => bitacoraAuditoria
      .where((e) => e.accion == _accionRespaldo || e.accion == _accionRestaurar)
      .lastOrNull
      ?.fechaIso;

  /// Anota que el dueño guardó un respaldo.
  void registrarRespaldo({String? fechaIso}) => _registrarBitacora(
        actorUsuarioId: 'dueno-1',
        rolActor: RolUsuario.dueno,
        accion: _accionRespaldo,
        entidad: 'academia',
        registroId: academia.id,
        detalle: 'Se guardó un respaldo con contraseña.',
        fechaIso: fechaIso,
      );

  /// Anota que estos datos salieron de un respaldo.
  void registrarRestauracion({String? fechaIso}) => _registrarBitacora(
        actorUsuarioId: 'dueno-1',
        rolActor: RolUsuario.dueno,
        accion: _accionRestaurar,
        entidad: 'academia',
        registroId: academia.id,
        detalle: 'Se restauraron los datos desde un respaldo.',
        fechaIso: fechaIso,
      );

  // ===========================================================================
  // M1 · PERSONALIZACIÓN DE LA ACADEMIA Y ESCALAFÓN DE GRADOS
  // ===========================================================================

  void actualizarAcademia(
    AcademiaConfig nuevaConfig, {
    String actorUsuarioId = 'dueno-1',
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno) {
      throw StateError(
        'Solo el rol Dueño puede modificar la configuración de la academia.',
      );
    }
    final antes = academia.toJson();
    academia = nuevaConfig;
    _encolarOutbox(
      tipoOperacion: 'ACTUALIZAR_ACADEMIA',
      entidadId: academia.id,
      payload: _conCampos(antes, academia.toJson()),
    );
  }

  /// Una familia pide inscribir a un alumno desde su app. Recepción decide.
  SolicitudInscripcion solicitarInscripcion(
    SolicitudInscripcion Function(String id) armar,
  ) {
    final s = armar(nuevoIdDeFamilia('sol'));
    _revisarSolicitud(s);
    solicitudesInscripcion.add(s);
    _encolarOutbox(
      tipoOperacion: 'SOLICITAR_INSCRIPCION',
      entidadId: s.id,
      payload: s.toJson(),
    );
    return s;
  }

  static void _revisarSolicitud(SolicitudInscripcion s) {
    if (s.nombre.isEmpty || s.apellidos.isEmpty || s.nombreTutor.isEmpty) {
      throw ArgumentError('Escribe el nombre del tutor y el nombre y apellidos del alumno.');
    }
    if (diaDeTexto(s.fechaNacimientoIso) == null) {
      throw ArgumentError('Escribe la fecha de nacimiento del alumno.');
    }
    if (!s.declaracionPatriaPotestad || !s.aceptoAviso) {
      throw ViolacionPrivacidadException(
        'Falta la autorización del tutor para inscribir al alumno.',
      );
    }
  }

  /// Recepción ya inscribió o descartó la solicitud: sus datos se borran.
  void atenderSolicitud(String id, {required bool inscrita}) {
    if (!solicitudesInscripcion.any((s) => s.id == id)) return;
    solicitudesInscripcion.removeWhere((s) => s.id == id);
    _encolarOutbox(
      tipoOperacion: 'ATENDER_SOLICITUD_INSCRIPCION',
      entidadId: id,
      payload: <String, dynamic>{'id': id, 'inscrita': inscrita},
    );
  }

  /// Guarda a quien preguntó por clases. Sin [id] es uno nuevo.
  Prospecto guardarProspecto({
    String? id,
    required String nombreContacto,
    required String whatsapp,
    String nombreInteresado = '',
    int? edad,
    OrigenProspecto origen = OrigenProspecto.otro,
    String? fechaClaseIso,
    String? grupoId,
    String notas = '',
    required bool conocioAviso,
    RolUsuario rolActor = RolUsuario.recepcion,
  }) {
    _exigirRecepcion(rolActor);
    final previo = id == null ? null : _prospectoAbierto(id);
    final telefono = normalizarWhatsapp10Digitos(whatsapp);
    if (nombreContacto.trim().isEmpty) {
      throw ArgumentError('Escribe el nombre de la persona con quien hablaste.');
    }
    if (telefono == null) {
      throw ArgumentError('Escribe su WhatsApp a 10 dígitos.');
    }
    if (edad != null && (edad < 2 || edad > 99)) {
      throw ArgumentError('Revisa la edad.');
    }
    if (!conocioAviso) {
      throw ArgumentError(
        'Antes de guardar sus datos, compártele el aviso de privacidad.',
      );
    }
    final anterior = previo?.estado;
    // Mover la clase a otro día vuelve a dejarla pendiente.
    final mismaFecha = previo?.fechaClaseIsoOpcional == fechaClaseIso;
    final p = Prospecto(
      id: previo?.id ?? _siguienteId('prospecto'),
      creadoEnIso: previo?.creadoEnIso ?? ahoraIso(),
      nombreContacto: nombreContacto.trim(),
      whatsapp: telefono,
      nombreInteresado: nombreInteresado.trim(),
      edadOpcional: edad,
      origen: origen,
      estado: anterior == EstadoProspecto.asistio && mismaFecha
          ? EstadoProspecto.asistio
          : fechaClaseIso == null
              ? EstadoProspecto.nuevo
              : EstadoProspecto.citado,
      fechaClaseIsoOpcional: fechaClaseIso,
      grupoIdOpcional: grupoId,
      notas: notas.trim(),
      conocioAviso: true,
    );
    return _anotarProspecto(p);
  }

  /// Vino a su clase muestra.
  Prospecto marcarProspectoAsistio(
    String id, {
    RolUsuario rolActor = RolUsuario.recepcion,
  }) {
    _exigirRecepcion(rolActor);
    return _anotarProspecto(
      _prospectoAbierto(id).conEstado(EstadoProspecto.asistio),
    );
  }

  /// Se inscribió o ya no quiso. Sus datos personales se borran, también de lo
  /// que falte por mandar.
  Prospecto cerrarProspecto(
    String id, {
    required bool inscrito,
    RolUsuario rolActor = RolUsuario.recepcion,
  }) {
    _exigirRecepcion(rolActor);
    final cerrado =
        _prospectoAbierto(id).cerrar(inscrito: inscrito, cuandoIso: ahoraIso());
    for (var i = 0; i < colaOutbox.length; i++) {
      final e = colaOutbox[i];
      if (e.tipoOperacion != 'GUARDAR_PROSPECTO' || e.entidadId != id) continue;
      colaOutbox[i] = EventoOutbox(
        id: e.id,
        academiaId: e.academiaId,
        tipoOperacion: e.tipoOperacion,
        entidadId: e.entidadId,
        creadoEnIso: e.creadoEnIso,
        payload: cerrado.toJson(),
        sincronizado: e.sincronizado,
      );
    }
    return _anotarProspecto(cerrado);
  }

  /// Los que siguen abiertos: primero los que tienen clase, por fecha.
  List<Prospecto> get prospectosAbiertos =>
      prospectos.where((p) => !p.estado.cerrado).toList()
        ..sort((a, b) {
          final porClase = (a.fechaClaseIsoOpcional ?? '9999')
              .compareTo(b.fechaClaseIsoOpcional ?? '9999');
          return porClase != 0 ? porClase : a.creadoEnIso.compareTo(b.creadoEnIso);
        });

  Prospecto _prospectoAbierto(String id) => prospectos.firstWhere(
        (p) => p.id == id && !p.estado.cerrado,
        orElse: () => throw StateError('Ese prospecto ya se cerró.'),
      );

  Prospecto _anotarProspecto(Prospecto p) {
    _reemplazarOAgregar(prospectos, p, (x) => x.id);
    _encolarOutbox(
      tipoOperacion: 'GUARDAR_PROSPECTO',
      entidadId: p.id,
      payload: p.toJson(),
    );
    return p;
  }

  static void _exigirRecepcion(RolUsuario rol) {
    if (rol != RolUsuario.dueno && rol != RolUsuario.recepcion) {
      throw StateError('Solo el dueño o recepción llevan los prospectos.');
    }
  }

  static const _camposSaludFamilia = <String>[
    'tipoSangreOpcional',
    'tipoSeguroOpcional',
    'numeroSeguroOpcional',
    'alergiasCuidadosOpcional',
    'diagnosticoOpcional',
    'infoMedicaImportanteOpcional',
  ];

  /// Como vienen en una solicitud de inscripción.
  static const _camposSaludSolicitud = <String>[
    'alergiasOpcional',
    'infoImportanteOpcional',
  ];

  /// El tutor actualiza los datos médicos de su hijo desde su app. Solo con su
  /// permiso expreso.
  void actualizarSaludDesdeFamilia({
    required String alumnoId,
    required Map<String, String?> salud,
    required bool autoriza,
  }) {
    final payload = <String, dynamic>{
      'alumnoId': alumnoId,
      'consentimientoSaludExpreso': autoriza,
      for (final k in _camposSaludFamilia)
        k: (salud[k] ?? '').trim().isEmpty ? null : salud[k]!.trim(),
    };
    final fecha = ahoraIso();
    _ponerSaludDeFamilia(payload, fecha);
    _encolarOutbox(
      tipoOperacion: 'ACTUALIZAR_SALUD_ALUMNO',
      entidadId: alumnoId,
      payload: payload,
      fechaIso: fecha,
    );
  }

  void _ponerSaludDeFamilia(Map<String, dynamic> payload, String fechaIso) {
    if (payload['consentimientoSaludExpreso'] != true) {
      throw ViolacionPrivacidadException(
        'Falta el permiso expreso del tutor para guardar datos de salud.',
      );
    }
    final alumno = obtenerAlumnoPorId(payload['alumnoId'] as String);
    final t = tutores.indexWhere((x) => x.id == alumno.tutorId);
    if (t < 0) throw StateError('la familia de ese alumno no está aquí');
    if (!tutores[t].consentimiento.consentimientoSaludExpreso) {
      tutores[t] = tutores[t].copyWith(
        consentimiento: tutores[t].consentimiento.copyWith(
              consentimientoSaludExpreso: true,
              registradoEnIso: fechaIso,
            ),
      );
    }
    alumnos[alumnos.indexWhere((a) => a.id == alumno.id)] =
        Alumno.fromJson(<String, dynamic>{
      ...alumno.toJson(),
      for (final k in _camposSaludFamilia) k: payload[k],
    });
  }

  /// `true` mientras sigan los alumnos inventados con los que se abre la app.
  bool get tieneDatosDeEjemplo => alumnos.any((a) => _alumnosDeEjemplo.contains(a.id));

  static const _alumnosDeEjemplo = <String>{
    'alumno-mateo',
    'alumno-sofia',
    'alumno-diego',
  };

  /// Quita todo lo registrado para empezar con la academia de verdad. Conserva
  /// cintas, tarifas, los consecutivos de ids y folios, y hasta dónde va con el
  /// servidor.
  void empezarSinDatosDeEjemplo({required String nombreAcademia}) {
    if (!tieneDatosDeEjemplo) {
      throw StateError('Los datos de ejemplo ya se habían quitado.');
    }
    final nueva = academia.copyWith(
      nombre: nombreAcademia.trim(),
      lema: '',
      telefono: '',
      direccion: '',
      limpiarRfc: true,
      sueldoSemanalPlantillaCentavos: 0,
    );
    for (final t in tickets) {
      final corte = t.folio.lastIndexOf('-') + 1;
      final n = int.tryParse(t.folio.substring(corte)) ?? 0;
      final inicio = t.folio.substring(0, corte);
      if (n > (foliosUsados[inicio] ?? 0)) foliosUsados[inicio] = n;
    }
    empezadoEnIsoOpcional = ahoraIso();
    for (final lista in <List<Object?>>[
      tutores,
      alumnos,
      asistencias,
      cargos,
      tickets,
      gastos,
      cierresCaja,
      solicitudesInscripcion,
      prospectos,
      convocatoriasExamen,
      inscripcionesExamen,
      historialGrados,
      productosEquipo,
      pedidosEquipo,
      torneos,
      inscripcionesTorneo,
      colaOutbox,
      bitacoraAuditoria,
      cambiosOmitidos,
    ]) {
      lista.clear();
    }
    _promocionesRecientes.clear();
    _registrarBitacora(
      actorUsuarioId: 'dueno-1',
      rolActor: RolUsuario.dueno,
      accion: 'QUITAR_DATOS_DE_EJEMPLO',
      entidad: 'academia',
      registroId: academia.id,
      detalle: 'Se quitaron los datos de ejemplo para empezar con ${nueva.nombre}.',
    );
    actualizarAcademia(nueva);
  }

  void guardarGradoCinta(
    GradoCinta grado, {
    String actorUsuarioId = 'dueno-1',
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno) {
      throw StateError(
        'Solo el rol Dueño puede personalizar el escalafón de grados y cintas.',
      );
    }
    final index = grados.indexWhere((g) => g.id == grado.id);
    if (index >= 0) {
      grados[index] = grado;
    } else {
      grados.add(grado);
    }
    grados.sort((a, b) => a.orden.compareTo(b.orden));
    _encolarOutbox(
      tipoOperacion: 'GUARDAR_GRADO_CINTA',
      entidadId: grado.id,
      payload: grado.toJson(),
    );
  }

  /// Resumen para compartir al terminar el examen (todos los bloques):
  /// cuántos lo presentaron, cuántos fue su primer examen (los que iban desde
  /// la primera cinta del escalafón) y el grado más avanzado que se presentó.
  /// Quien quedó marcado como falta no cuenta.
  ResumenExamen resumenDeExamen(String convocatoriaId) {
    final presentaron = inscripcionesExamen
        .where((i) => i.convocatoriaId == convocatoriaId && i.presenteOpcional != false)
        .toList();
    final porId = <String, GradoCinta>{for (final g in grados) g.id: g};
    final ordenInicial = grados.isEmpty
        ? null
        : grados.map((g) => g.orden).reduce((a, b) => a < b ? a : b);
    var primeraVez = 0;
    GradoCinta? masAvanzado;
    var enMasAvanzado = 0;
    for (final i in presentaron) {
      final grado = porId[i.gradoActualId];
      if (grado == null) continue;
      if (grado.orden == ordenInicial) primeraVez++;
      if (masAvanzado == null || grado.orden > masAvanzado.orden) {
        masAvanzado = grado;
        enMasAvanzado = 1;
      } else if (grado.orden == masAvanzado.orden) {
        enMasAvanzado++;
      }
    }
    return ResumenExamen(
      presentaron: presentaron.length,
      primeraVez: primeraVez,
      gradoMasAvanzado: masAvanzado,
      alumnosEnGradoMasAvanzado: enMasAvanzado,
    );
  }

  GradoCinta obtenerGradoPorId(String gradoId) {
    return grados.firstWhere(
      (g) => g.id == gradoId,
      orElse: () => throw ArgumentError('Grado no encontrado: $gradoId'),
    );
  }

  GradoCinta? obtenerSiguienteGrado(String gradoActualId) {
    final actual = obtenerGradoPorId(gradoActualId);
    final ordenados = List<GradoCinta>.from(grados)
      ..sort((a, b) => a.orden.compareTo(b.orden));
    for (final candidato in ordenados) {
      if (candidato.orden > actual.orden) {
        return candidato;
      }
    }
    return null;
  }

  // ===========================================================================
  // M2 · FAMILIAS, ALUMNOS, PRIVACIDAD LFPDPPP 2025 Y ASISTENCIAS
  // ===========================================================================

  TutorFamilia registrarTutor(
    TutorFamilia tutor, {
    String actorUsuarioId = 'recepcion-1',
    RolUsuario rolActor = RolUsuario.recepcion,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError(
        'Solo los roles Dueño o Recepción pueden registrar o editar tutores.',
      );
    }
    if (!tutor.consentimiento.aceptoAvisoIntegral) {
      throw ViolacionPrivacidadException(
        'El tutor debe aceptar el Aviso de Privacidad Integral para crear su cuenta.',
      );
    }
    final index = tutores.indexWhere((t) => t.id == tutor.id);
    if (index >= 0) {
      tutores[index] = tutor;
    } else {
      tutores.add(tutor);
    }
    _encolarOutbox(
      tipoOperacion: 'REGISTRAR_TUTOR',
      entidadId: tutor.id,
      payload: tutor.toJson(),
      fechaIso: tutor.consentimiento.registradoEnIso,
    );
    return tutor;
  }

  TutorFamilia obtenerTutorPorId(String tutorId) {
    return tutores.firstWhere(
      (t) => t.id == tutorId,
      orElse: () => throw ArgumentError('Tutor no encontrado: $tutorId'),
    );
  }

  Alumno obtenerAlumnoPorId(String alumnoId) {
    return alumnos.firstWhere(
      (a) => a.id == alumnoId,
      orElse: () => throw ArgumentError('Alumno no encontrado: $alumnoId'),
    );
  }

  List<Alumno> hijosDeTutor(String tutorId, {bool incluirBloqueados = false}) {
    return alumnos
        .where(
          (a) =>
              a.tutorId == tutorId &&
              (incluirBloqueados || !a.bloqueadoArco),
        )
        .toList();
  }

  List<Alumno> get alumnosActivos =>
      alumnos.where((a) => a.activo && !a.bloqueadoArco).toList();

  /// Registra o actualiza un [Alumno] validando las reglas LFPDPPP 2025:
  /// - Aviso de privacidad aceptado.
  /// - Declaración de patria potestad obligatoria para menores de 18 años.
  /// - Rechazo de datos sensibles de salud (`tipoSangreOpcional` o
  ///   `alergiasCuidadosOpcional`) si `consentimientoSaludExpreso` es `false`.
  Alumno registrarAlumno(
    Alumno alumno, {
    DateTime? fechaReferencia,
    String actorUsuarioId = 'recepcion-1',
    RolUsuario rolActor = RolUsuario.recepcion,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError(
        'Solo los roles Dueño o Recepción pueden registrar o editar alumnos.',
      );
    }
    final tutor = obtenerTutorPorId(alumno.tutorId);
    validarPrivacidadAlumno(
      alumno: alumno,
      tutor: tutor,
      fechaReferencia: fechaReferencia,
    );
    obtenerGradoPorId(alumno.gradoActualId);

    final index = alumnos.indexWhere((a) => a.id == alumno.id);
    if (index >= 0) {
      alumnos[index] = alumno;
    } else {
      alumno = alumno.copyWith(
        fechaAltaIsoOpcional: alumno.fechaAltaIsoOpcional ?? hoyIso(),
      );
      alumnos.add(alumno);
    }

    if (alumno.tieneDatosSaludSensibles) {
      _registrarBitacora(
        actorUsuarioId: actorUsuarioId,
        rolActor: rolActor,
        accion: 'REGISTRO_DATOS_SALUD_SENSIBLES',
        entidad: 'alumnos',
        registroId: alumno.id,
        detalle:
            'Datos médicos registrados con consentimiento expreso del tutor ${tutor.id}.',
      );
    }

    _encolarOutbox(
      tipoOperacion: 'REGISTRAR_ALUMNO',
      entidadId: alumno.id,
      payload: alumno.toJson(),
    );
    return alumno;
  }

  /// Completa los datos faltantes de un alumno marcado con `revisionNecesaria`
  /// (fecha de nacimiento, nombre del tutor y/o WhatsApp del tutor). Cuando ya
  /// no falta ningún dato, quita automáticamente la marca `revisionNecesaria`.
  Alumno completarDatosRevisionAlumno({
    required String alumnoId,
    String? fechaNacimientoIso,
    String? nombreTutor,
    String? whatsappTutor,
    String actorUsuarioId = 'recepcion-1',
    RolUsuario rolActor = RolUsuario.recepcion,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError(
        'Solo los roles Dueño o Recepción pueden completar datos de revisión.',
      );
    }
    final alIdx = alumnos.indexWhere((a) => a.id == alumnoId);
    if (alIdx < 0) {
      throw ArgumentError('No se encontró el alumno "$alumnoId".');
    }
    final actual = alumnos[alIdx];
    var tutor = obtenerTutorPorId(actual.tutorId);

    final nombreT = nombreTutor?.trim();
    final telT = whatsappTutor?.replaceAll(RegExp(r'\D'), '');
    if ((nombreT != null && nombreT.isNotEmpty) ||
        (telT != null && telT.isNotEmpty)) {
      tutor = tutor.copyWith(
        nombreCompleto: (nombreT != null && nombreT.isNotEmpty)
            ? nombreT
            : tutor.nombreCompleto,
        telefonoWhatsapp:
            (telT != null && telT.isNotEmpty) ? telT : tutor.telefonoWhatsapp,
      );
      registrarTutor(
        tutor,
        actorUsuarioId: actorUsuarioId,
        rolActor: rolActor,
      );
    }

    final nuevaFecha = fechaNacimientoIso != null &&
            fechaNacimientoIso.trim().isNotEmpty
        ? fechaNacimientoIso.trim()
        : actual.fechaNacimientoIso;
    final actualizadoSinFlag = actual.copyWith(
      fechaNacimientoIso: nuevaFecha,
    );
    final faltantes = actualizadoSinFlag.faltantesRevision(tutor);
    final finalAlumno = actualizadoSinFlag.copyWith(
      revisionNecesaria: faltantes.isNotEmpty,
    );
    return registrarAlumno(
      finalAlumno,
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
    );
  }

  /// Revoca el consentimiento de datos sensibles de salud de un tutor y purga
  /// inmediatamente los campos médicos de todos sus hijos vinculados.
  void revocarConsentimientoSaludTutor(
    String tutorId, {
    String actorUsuarioId = 'tutor-1',
    RolUsuario rolActor = RolUsuario.tutor,
    String? fechaIso,
  }) {
    final permitido = rolActor == RolUsuario.dueno ||
        (rolActor == RolUsuario.tutor &&
            (actorUsuarioId == tutorId || actorUsuarioId == 'tutor-1'));
    if (!permitido) {
      throw StateError(
        'Solo el Tutor titular o el Dueño pueden revocar el consentimiento de datos de salud.',
      );
    }
    final indexTutor = tutores.indexWhere((t) => t.id == tutorId);
    if (indexTutor < 0) {
      throw ArgumentError('Tutor no encontrado: $tutorId');
    }
    final tutorActual = tutores[indexTutor];
    final nuevoConsentimiento = tutorActual.consentimiento.copyWith(
      consentimientoSaludExpreso: false,
    );
    tutores[indexTutor] = tutorActual.copyWith(
      consentimiento: nuevoConsentimiento,
    );

    final idsHijosTutor = <String>{};
    for (var i = 0; i < alumnos.length; i++) {
      if (alumnos[i].tutorId == tutorId) {
        idsHijosTutor.add(alumnos[i].id);
        alumnos[i] = limpiarDatosSaludSinConsentimiento(
          alumno: alumnos[i],
          consentimiento: nuevoConsentimiento,
        );
      }
    }

    for (var i = 0; i < solicitudesInscripcion.length; i++) {
      if (solicitudesInscripcion[i].tutorIdOpcional != tutorId) continue;
      solicitudesInscripcion[i] = SolicitudInscripcion.fromJson(<String, dynamic>{
        ...solicitudesInscripcion[i].toJson(),
        'consentimientoSalud': false,
      });
    }

    for (var i = 0; i < colaOutbox.length; i++) {
      final ev = colaOutbox[i];
      if (idsHijosTutor.contains(ev.entidadId) ||
          idsHijosTutor.contains(ev.payload['id']) ||
          ev.payload['tutorId'] == tutorId ||
          ev.payload['tutorIdOpcional'] == tutorId) {
        final nuevoPayload = Map<String, dynamic>.from(ev.payload);
        for (final k in <String>[..._camposSaludFamilia, ..._camposSaludSolicitud]) {
          if (nuevoPayload.containsKey(k)) nuevoPayload[k] = null;
        }
        colaOutbox[i] = EventoOutbox(
          id: ev.id,
          academiaId: ev.academiaId,
          tipoOperacion: ev.tipoOperacion,
          entidadId: ev.entidadId,
          creadoEnIso: ev.creadoEnIso,
          payload: nuevoPayload,
          sincronizado: ev.sincronizado,
        );
      }
    }

    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'REVOCACION_CONSENTIMIENTO_SALUD',
      entidad: 'tutores',
      registroId: tutorId,
      detalle: 'Purga inmediata de tipo de sangre y alergias de hijos vinculados.',
      fechaIso: fechaIso,
    );
    _encolarOutbox(
      tipoOperacion: 'REVOCAR_CONSENTIMIENTO_SALUD',
      entidadId: tutorId,
      payload: <String, dynamic>{'tutorId': tutorId},
      fechaIso: fechaIso,
    );
  }

  /// Registra la asistencia de un alumno en `fechaDiaIso` (`YYYY-MM-DD`, por
  /// defecto el día local actual).
  ///
  /// Rechaza duplicados para el mismo alumno en el mismo `fechaDiaIso`.
  Asistencia registrarAsistencia({
    required String alumnoId,
    String? fechaDiaIso,
    MetodoAsistencia metodo = MetodoAsistencia.qr,
    String registradaPorUsuarioId = 'inst-1',
    String? registradaEnIso,
  }) {
    final indexAlumno = alumnos.indexWhere((a) => a.id == alumnoId);
    if (indexAlumno < 0) {
      throw ArgumentError('Alumno no encontrado: $alumnoId');
    }
    final alumno = alumnos[indexAlumno];
    if (!alumno.activo || alumno.bloqueadoArco) {
      throw StateError(
        'No se puede registrar asistencia a un alumno inactivo o bloqueado por ARCO.',
      );
    }

    final dia = _diaLocal(fechaDiaIso ?? hoyIso());
    final yaExiste = asistencias.any(
      (a) => a.alumnoId == alumnoId && a.fechaDiaIso == dia,
    );
    if (yaExiste) {
      throw StateError(
        'Asistencia ya registrada hoy ($dia) para el alumno ${alumno.nombreCompleto}.',
      );
    }

    final asistencia = Asistencia(
      id: _siguienteId('asist'),
      academiaId: academia.id,
      alumnoId: alumnoId,
      fechaDiaIso: dia,
      registradaEnIso: registradaEnIso ?? ahoraIso(),
      metodo: metodo,
      registradaPorUsuarioId: registradaPorUsuarioId,
    );

    asistencias.add(asistencia);
    alumnos[indexAlumno] = alumno.copyWith(
      asistenciasEnGradoActual: alumno.asistenciasEnGradoActual + 1,
    );

    _encolarOutbox(
      tipoOperacion: 'REGISTRAR_ASISTENCIA',
      entidadId: asistencia.id,
      payload: asistencia.toJson(),
      fechaIso: asistencia.registradaEnIso,
    );
    return asistencia;
  }

  /// Calcula el porcentaje de asistencia de un alumno desde su último examen
  /// (o desde su inscripción): `P / (P + F)`. Las faltas justificadas (`J`)
  /// no cuentan ni a favor ni en contra.
  ResumenAsistenciaAlumno calcularAsistenciaAlumno(String alumnoId) {
    final alumno = obtenerAlumnoPorId(alumnoId);
    final fechaBase = alumno.fechaUltimoGradoIso;
    final tuvoExamenEnFechaBase = historialGrados.any(
      (h) =>
          h.alumnoId == alumnoId &&
          _diaLocal(h.obtenidoEnIso) == _diaLocal(fechaBase),
    );
    final baseDia = _diaLocal(fechaBase);

    var presentes = 0;
    var faltas = 0;
    var justificadas = 0;

    for (final a in asistencias) {
      if (a.alumnoId != alumnoId) continue;
      final cmp = a.fechaDiaIso.compareTo(baseDia);
      if (tuvoExamenEnFechaBase ? cmp <= 0 : cmp < 0) continue;
      switch (a.estado) {
        case EstadoAsistencia.presente:
          presentes++;
          break;
        case EstadoAsistencia.falta:
          faltas++;
          break;
        case EstadoAsistencia.justificada:
          justificadas++;
          break;
      }
    }

    return ResumenAsistenciaAlumno(
      alumnoId: alumnoId,
      presentes: presentes,
      faltas: faltas,
      justificadas: justificadas,
      fechaInicioConteoIso: baseDia,
    );
  }

  /// Devuelve las clases programadas para [fechaDiaIso] (`YYYY-MM-DD`).
  /// Si dos o más grupos coinciden en día y hora, se agrupan en una sola
  /// `ClaseProgramadaDia` con `esClaseJunta == true`.
  List<ClaseProgramadaDia> clasesDelDia(
    String fechaDiaIso, {
    String? instructorId,
  }) {
    final fecha = DateTime.tryParse(fechaDiaIso);
    if (fecha == null) return const <ClaseProgramadaDia>[];
    final diaSemana = fecha.weekday;

    final candidatos = gruposAcademia.where((g) {
      if (!g.activo || !g.entrenaElDia(diaSemana)) return false;
      if (instructorId != null && !g.tieneInstructor(instructorId)) {
        return false;
      }
      return true;
    }).toList();

    final cubetas = <String, List<GrupoAcademia>>{};
    final horariosPorClave = <String, HorarioDiaGrupo>{};
    for (final g in candidatos) {
      final h = g.horarioDelDia(diaSemana)!;
      final mIni = parsearMinutosHora(h.horaInicio) ?? -1;
      final mFin = parsearMinutosHora(h.horaFin) ?? -1;
      final clave = (mIni >= 0 && mFin >= 0)
          ? '$mIni-$mFin'
          : '${h.horaInicio.trim()}-${h.horaFin.trim()}';
      cubetas.putIfAbsent(clave, () => <GrupoAcademia>[]).add(g);
      horariosPorClave.putIfAbsent(clave, () => h);
    }

    final clases = <ClaseProgramadaDia>[
      for (final entry in cubetas.entries)
        ClaseProgramadaDia(
          fechaDiaIso: fechaDiaIso,
          horaInicio: horariosPorClave[entry.key]!.horaInicio,
          horaFin: horariosPorClave[entry.key]!.horaFin,
          grupos: List<GrupoAcademia>.unmodifiable(entry.value),
        ),
    ];

    clases.sort((a, b) {
      final ma = parsearMinutosHora(a.horaInicio) ?? 0;
      final mb = parsearMinutosHora(b.horaInicio) ?? 0;
      return ma.compareTo(mb);
    });
    return clases;
  }

  /// Guarda o actualiza el pase de lista de un día para uno o varios alumnos.
  /// Permite corregir pases de lista de días anteriores y asigna a cada
  /// alumno su propio `grupoIdOpcional` aunque entrenen en clase junta.
  void guardarPaseDeLista({
    required String fechaDiaIso,
    required Map<String, EstadoAsistencia> estadosPorAlumnoId,
    required String registradaPorUsuarioId,
    Map<String, String>? grupoPorAlumnoId,
    Set<String> leidosConQr = const <String>{},
  }) {
    final dia = _diaLocal(fechaDiaIso);
    final ahora = ahoraIso();

    for (final entry in estadosPorAlumnoId.entries) {
      final alumnoId = entry.key;
      final estado = entry.value;
      final indexAlumno = alumnos.indexWhere((a) => a.id == alumnoId);
      if (indexAlumno < 0) continue;
      final alumno = alumnos[indexAlumno];
      if (!alumno.activo || alumno.bloqueadoArco) continue;

      final grupoId = grupoPorAlumnoId?[alumnoId] ??
          gruposAcademia
              .where((g) => g.activo && g.alumnosIds.contains(alumnoId))
              .map((g) => g.id)
              .firstOrNull;

      final indexAsist = asistencias.indexWhere(
        (a) => a.alumnoId == alumnoId && a.fechaDiaIso == dia,
      );

      late final Asistencia registro;
      if (indexAsist >= 0) {
        final previa = asistencias[indexAsist];
        registro = previa.copyWith(
          estado: estado,
          registradaEnIso: ahora,
          registradaPorUsuarioId: registradaPorUsuarioId,
          grupoIdOpcional: grupoId,
        );
        asistencias[indexAsist] = registro;
      } else {
        registro = Asistencia(
          id: _siguienteId('asist'),
          academiaId: academia.id,
          alumnoId: alumnoId,
          fechaDiaIso: dia,
          registradaEnIso: ahora,
          metodo: leidosConQr.contains(alumnoId) && estado == EstadoAsistencia.presente
              ? MetodoAsistencia.qr
              : MetodoAsistencia.manual,
          registradaPorUsuarioId: registradaPorUsuarioId,
          estado: estado,
          grupoIdOpcional: grupoId,
        );
        asistencias.add(registro);
      }

      // Recalcular asistenciasEnGradoActual desde resumen para mantener coherencia.
      final resumen = calcularAsistenciaAlumno(alumnoId);
      alumnos[indexAlumno] = alumno.copyWith(
        asistenciasEnGradoActual: resumen.presentes,
      );

      _encolarOutbox(
        tipoOperacion: 'REGISTRAR_ASISTENCIA',
        entidadId: registro.id,
        payload: registro.toJson(),
        fechaIso: ahora,
      );
    }
  }

  /// De quién es el QR de la credencial, o `null` si no es de un alumno activo.
  Alumno? alumnoPorCodigoQr(String texto) {
    final limpio = texto.trim().toUpperCase();
    return limpio.isEmpty
        ? null
        : alumnosActivos.where((a) => a.codigoQr.toUpperCase() == limpio).firstOrNull;
  }

  /// Porcentaje de asistencia del mes para un grupo (solo P / (P + F)).
  int asistenciaMesGrupo(String grupoId, {DateTime? referencia}) {
    final ref = (referencia ?? relojDoyang()).toLocal();
    final prefijoMes =
        '${ref.year.toString().padLeft(4, '0')}-${ref.month.toString().padLeft(2, '0')}-';
    final grupo = gruposAcademia.where((g) => g.id == grupoId).firstOrNull;
    if (grupo == null) return 0;

    var p = 0;
    var f = 0;
    for (final a in asistencias) {
      if (!a.fechaDiaIso.startsWith(prefijoMes)) continue;
      final pertenece = a.grupoIdOpcional == grupoId ||
          (a.grupoIdOpcional == null && grupo.alumnosIds.contains(a.alumnoId));
      if (!pertenece) continue;
      if (a.estado == EstadoAsistencia.presente) {
        p++;
      } else if (a.estado == EstadoAsistencia.falta) {
        f++;
      }
    }
    if (p + f == 0) return 0;
    return ((p * 100) / (p + f)).round();
  }

  /// Crea o actualiza un grado en el escalafón de cintas.
  GradoCinta guardarGrado(GradoCinta grado) {
    final idx = grados.indexWhere((g) => g.id == grado.id);
    if (idx >= 0) {
      grados[idx] = grado;
    } else {
      grados.add(grado);
    }
    grados.sort((a, b) => a.orden.compareTo(b.orden));
    _encolarOutbox(
      tipoOperacion: 'GUARDAR_GRADO',
      entidadId: grado.id,
      payload: grado.toJson(),
      fechaIso: ahoraIso(),
    );
    return grado;
  }

  /// Elimina un grado del escalafón si no hay alumnos activos en ese grado.
  void eliminarGrado(String gradoId) {
    final enUso = alumnos.any((a) => a.activo && a.gradoActualId == gradoId);
    if (enUso) {
      throw StateError(
        'No se puede quitar un grado que todavía tiene alumnos activos.',
      );
    }
    grados.removeWhere((g) => g.id == gradoId);
    _encolarOutbox(
      tipoOperacion: 'ELIMINAR_GRADO',
      entidadId: gradoId,
      payload: <String, dynamic>{'id': gradoId},
      fechaIso: ahoraIso(),
    );
  }

  // ===========================================================================
  // M3 · CAJA OFFLINE-FIRST, MENSUALIDADES FAMILIARES, ABONOS Y TICKETS
  // ===========================================================================

  /// Genera los cargos mensuales para todos los hijos activos de un [tutorId]
  /// en el [periodo] (ej. `2026-12`), aplicando automáticamente el descuento
  /// escalonado por hermanos (nada al 1.º; al 2.º y a los demás, el porcentaje o
  /// la cantidad fija de la academia) y recargo por mora si
  /// [aplicarMoraInmediata] es `true`.
  List<CargoCuenta> generarMensualidadesFamilia({
    required String tutorId,
    required String periodo,
    String? fechaVencimientoIso,
    bool aplicarMoraInmediata = false,
  }) {
    final generados = _calcularMensualidades(
      tutorId: tutorId,
      periodo: periodo,
      fechaVencimientoIso: fechaVencimientoIso,
      aplicarMoraInmediata: aplicarMoraInmediata,
    );
    _guardarMensualidades(generados);
    return generados;
  }

  /// Las mensualidades de [periodo] que faltan en toda la academia, sin
  /// guardarlas: es lo que se confirma en pantalla. Una anulada no se repite.
  List<CargoCuenta> mensualidadesPorGenerar(String periodo) => <CargoCuenta>[
        for (final t in tutores)
          if (!t.bloqueadoArco)
            ..._calcularMensualidades(
              tutorId: t.id,
              periodo: periodo,
              repetirAnuladas: false,
            ),
      ];

  List<CargoCuenta> generarMensualidadesAcademia(String periodo) {
    final generados = mensualidadesPorGenerar(periodo);
    _guardarMensualidades(generados);
    return generados;
  }

  void _guardarMensualidades(List<CargoCuenta> generados) {
    for (final cargo in generados) {
      cargos.add(cargo);
      _encolarOutbox(
        tipoOperacion: 'GENERAR_CARGO_MENSUALIDAD',
        entidadId: cargo.id,
        payload: cargo.toJson(),
      );
    }
  }

  List<CargoCuenta> _calcularMensualidades({
    required String tutorId,
    required String periodo,
    String? fechaVencimientoIso,
    bool aplicarMoraInmediata = false,
    bool repetirAnuladas = true,
  }) {
    obtenerTutorPorId(tutorId);
    final hijosActivos = hijosDeTutor(tutorId)
        .where((a) => a.activo && !a.bloqueadoArco)
        .toList();

    final diaLim = academia.diaLimitePago.toString().padLeft(2, '0');
    final vencimiento = fechaVencimientoIso ?? '$periodo-$diaLim';
    final generados = <CargoCuenta>[];

    for (var i = 0; i < hijosActivos.length; i++) {
      final hijo = hijosActivos[i];
      final existente = cargos.any(
        (c) =>
            c.alumnoId == hijo.id &&
            c.tipo == TipoCargo.mensualidad &&
            c.periodoOpcional == periodo &&
            (!repetirAnuladas || c.estado != EstadoCargo.cancelado),
      );
      final cuotaPropia = hijo.cuotaMensualCentavosOpcional;
      // Con beca completa no hay nada que cobrar.
      if (existente || cuotaPropia == 0) {
        continue;
      }

      final subtotal = cuotaPropia ?? academia.mensualidadBaseCentavos;
      // La cuota acordada ya es el precio final.
      final descuento = cuotaPropia != null
          ? 0
          : academia.descuentoHermanoCentavos(i, subtotal);
      final recargo =
          aplicarMoraInmediata ? academia.recargoMoraCentavos : 0;
      final total = math.max(0, subtotal - descuento + recargo);

      final etiquetaDescuento =
          descuento > 0 ? ' (Desc. hermano ${academia.textoDescuentoHermano(i)})' : '';
      // El mismo id en todos los aparatos: si dos generan el mes sin internet,
      // queda un solo cargo.
      final idDelMes = 'cargo-mens-$periodo-${hijo.id}';
      final cargo = CargoCuenta(
        id: cargos.any((c) => c.id == idDelMes) ? _siguienteId('cargo') : idDelMes,
        academiaId: academia.id,
        tutorId: tutorId,
        alumnoId: hijo.id,
        tipo: TipoCargo.mensualidad,
        concepto: 'Mensualidad $periodo · ${hijo.nombre}$etiquetaDescuento',
        periodoOpcional: periodo,
        subtotalCentavos: subtotal,
        descuentoCentavos: descuento,
        recargoCentavos: recargo,
        totalCentavos: total,
        pagadoCentavos: 0,
        saldoCentavos: total,
        fechaVencimientoIso: vencimiento,
        estado: EstadoCargo.pendiente,
      );

      generados.add(cargo);
    }

    return generados;
  }

  /// Aplica el recargo por mora configurado en la academia a todas las
  /// mensualidades no liquidadas cuya `fechaVencimientoIso` sea anterior a
  /// [fechaCorteIso] (`YYYY-MM-DD`, por defecto el día local actual) y aún no
  /// tengan recargo aplicado.
  int aplicarRecargosMora({String? fechaCorteIso}) {
    if (academia.recargoMoraCentavos == 0) return 0;
    final corte = _diaLocal(fechaCorteIso ?? hoyIso());
    var afectados = 0;
    for (var i = 0; i < cargos.length; i++) {
      final cargo = cargos[i];
      final tieneSaldo = cargo.estado == EstadoCargo.pendiente ||
          cargo.estado == EstadoCargo.abonadoParcial;
      if (cargo.tipo == TipoCargo.mensualidad &&
          tieneSaldo &&
          cargo.recargoCentavos == 0 &&
          _diaLocal(cargo.fechaVencimientoIso).compareTo(corte) < 0) {
        final recargo = academia.recargoMoraCentavos;
        final nuevoTotal = cargo.totalCentavos + recargo;
        final nuevoSaldo = cargo.saldoCentavos + recargo;
        cargos[i] = cargo.copyWith(
          recargoCentavos: recargo,
          totalCentavos: nuevoTotal,
          saldoCentavos: nuevoSaldo,
        );
        afectados++;
        _encolarOutbox(
          tipoOperacion: 'APLICAR_RECARGO_MORA',
          entidadId: cargo.id,
          payload: cargos[i].toJson(),
        );
      }
    }
    return afectados;
  }

  CargoCuenta registrarCargo(CargoCuenta cargo) {
    final index = cargos.indexWhere((c) => c.id == cargo.id);
    if (index >= 0) {
      cargos[index] = cargo;
    } else {
      cargos.add(cargo);
    }
    _encolarOutbox(
      tipoOperacion: 'REGISTRAR_CARGO',
      entidadId: cargo.id,
      payload: cargo.toJson(),
    );
    return cargo;
  }

  /// Mensualidades vencidas a las que todavía no se les aplica el recargo.
  int mensualidadesPorRecargar({String? fechaCorteIso}) {
    if (academia.recargoMoraCentavos == 0) return 0;
    final corte = _diaLocal(fechaCorteIso ?? hoyIso());
    return cargos
        .where((c) =>
            c.tipo == TipoCargo.mensualidad &&
            c.saldoCentavos > 0 &&
            c.estado != EstadoCargo.cancelado &&
            c.recargoCentavos == 0 &&
            _diaLocal(c.fechaVencimientoIso).compareTo(corte) < 0)
        .length;
  }

  /// Agrega un cobro que no sale de otro módulo: inscripción u otro concepto.
  CargoCuenta agregarCargo({
    required String tutorId,
    String? alumnoId,
    TipoCargo tipo = TipoCargo.otro,
    required String concepto,
    required int montoCentavos,
    String? vencimientoIso,
  }) {
    obtenerTutorPorId(tutorId);
    if (alumnoId != null && obtenerAlumnoPorId(alumnoId).tutorId != tutorId) {
      throw ArgumentError('El alumno no es de esa familia.');
    }
    if (concepto.trim().isEmpty) {
      throw ArgumentError('Escribe qué se cobra.');
    }
    if (montoCentavos <= 0) {
      throw ArgumentError('El importe debe ser mayor a cero.');
    }
    return registrarCargo(
      CargoCuenta(
        id: _siguienteId('cargo'),
        academiaId: academia.id,
        tutorId: tutorId,
        alumnoId: alumnoId,
        tipo: tipo,
        concepto: concepto.trim(),
        subtotalCentavos: montoCentavos,
        totalCentavos: montoCentavos,
        saldoCentavos: montoCentavos,
        fechaVencimientoIso: vencimientoIso ?? hoyIso(),
        estado: EstadoCargo.pendiente,
      ),
    );
  }

  /// Los de examen, equipo y torneo se quitan desde su módulo.
  static bool sePuedeAnular(CargoCuenta c) =>
      c.pagadoCentavos == 0 &&
      c.estado == EstadoCargo.pendiente &&
      const <TipoCargo>{
        TipoCargo.mensualidad,
        TipoCargo.inscripcion,
        TipoCargo.otro,
      }.contains(c.tipo);

  /// Anula un cargo que se generó por error. No borra nada: queda con su motivo.
  CargoCuenta anularCargo({
    required String cargoId,
    required String motivo,
    RolUsuario rolActor = RolUsuario.dueno,
    String actorUsuarioId = 'dueno-1',
  }) {
    if (rolActor != RolUsuario.dueno) {
      throw StateError('Solo el dueño puede anular un cargo.');
    }
    if (motivo.trim().isEmpty) {
      throw ArgumentError('Escribe por qué se anula.');
    }
    final idx = cargos.indexWhere((c) => c.id == cargoId);
    if (idx < 0) throw ArgumentError('Ese cargo ya no está.');
    final cargo = cargos[idx];
    if (cargo.pagadoCentavos > 0) {
      throw StateError('Este cargo ya tiene pagos. Cancela primero su recibo.');
    }
    if (!sePuedeAnular(cargo)) {
      throw StateError('Este cargo se quita desde su examen, equipo o torneo.');
    }
    final anulado = cargo.copyWith(saldoCentavos: 0, estado: EstadoCargo.cancelado);
    cargos[idx] = anulado;
    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'ANULAR_CARGO',
      entidad: 'cargos_cuenta',
      registroId: cargo.id,
      detalle: '${cargo.concepto} (${formatearMxn(cargo.totalCentavos)}): ${motivo.trim()}',
    );
    _encolarOutbox(
      tipoOperacion: 'ANULAR_CARGO',
      entidadId: cargo.id,
      payload: <String, dynamic>{...anulado.toJson(), 'motivo': motivo.trim()},
    );
    return anulado;
  }

  /// Familias que deben, primero la que tiene el vencimiento más antiguo.
  List<AdeudoFamilia> adeudosPorFamilia({String? hoy}) {
    final dia = hoy ?? hoyIso();
    final lista = <AdeudoFamilia>[];
    for (final t in tutores) {
      if (t.bloqueadoArco) continue;
      final deuda = cargosPendientesTutor(t.id)
        ..sort((a, b) => a.fechaVencimientoIso.compareTo(b.fechaVencimientoIso));
      if (deuda.isEmpty) continue;
      int suma(Iterable<CargoCuenta> x) =>
          x.fold<int>(0, (acc, c) => acc + c.saldoCentavos);
      lista.add(
        AdeudoFamilia(
          tutor: t,
          cargos: deuda,
          saldoCentavos: suma(deuda),
          vencidoCentavos:
              suma(deuda.where((c) => c.fechaVencimientoIso.compareTo(dia) < 0)),
          desdeIso: deuda.first.fechaVencimientoIso,
        ),
      );
    }
    return lista..sort((a, b) => a.desdeIso.compareTo(b.desdeIso));
  }

  int gastadoEfectivoDelDia(String fechaDiaIso) => gastos
      .where((g) =>
          !g.cancelado &&
          g.metodoPago == MetodoPago.efectivo &&
          _diaLocal(g.fechaIso) == fechaDiaIso)
      .fold<int>(0, (acc, g) => acc + g.montoCentavos);

  CierreCaja cerrarCaja({
    required int fondoInicialCentavos,
    required int contadoCentavos,
    required String cerradoPor,
    String nota = '',
    String? fechaDiaIso,
  }) {
    final dia = fechaDiaIso ?? hoyIso();
    final corte = calcularCorteCaja(fechaDiaIso: dia);
    final cierre = CierreCaja(
      id: _siguienteId('cierre'),
      academiaId: academia.id,
      fechaDiaIso: dia,
      fondoInicialCentavos: fondoInicialCentavos,
      cobradoEfectivoCentavos: corte.totalEfectivoCentavos,
      gastadoEfectivoCentavos: gastadoEfectivoDelDia(dia),
      contadoCentavos: contadoCentavos,
      totalCobradoCentavos: corte.totalCobradoCentavos,
      nota: nota.trim(),
      cerradoPor: cerradoPor,
      cerradoEnIso: ahoraIso(),
    );
    if (cierre.diferenciaCentavos != 0 && cierre.nota.isEmpty) {
      throw ArgumentError('El efectivo no cuadra: escribe una nota que lo explique.');
    }
    cierresCaja.add(cierre);
    _encolarOutbox(
      tipoOperacion: 'CERRAR_CAJA',
      entidadId: cierre.id,
      payload: cierre.toJson(),
    );
    return cierre;
  }

  List<CargoCuenta> cargosPendientesTutor(String tutorId) {
    return cargos
        .where(
          (c) =>
              c.tutorId == tutorId &&
              (c.estado == EstadoCargo.pendiente ||
                  c.estado == EstadoCargo.abonadoParcial) &&
              c.saldoCentavos > 0,
        )
        .toList();
  }

  /// Registra un cobro total o abono parcial sobre uno o varios cargos,
  /// emitiendo un [TicketPago] inmutable con folio consecutivo de caja y
  /// código QR de verificación.
  ///
  /// Si un cargo liquidado corresponde a un [PedidoEquipo], actualiza
  /// automáticamente su estado a [EstadoEntregaEquipo.pagadoPendienteEntrega].
  TicketPago registrarCobro({
    required String tutorId,
    required Map<String, int> abonosPorCargoId,
    required MetodoPago metodoPago,
    String? referenciaPagoOpcional,
    int? recibidoCentavosOpcional,
    String cajeroUsuarioId = 'recepcion-1',
    String? cobradoPorNombreOpcional,
    String? emitidoEnIso,
    bool sincronizadoNube = false,
  }) {
    validarReferenciaPagoSegura(referenciaPagoOpcional);
    if (abonosPorCargoId.isEmpty) {
      throw ArgumentError('Debe especificar al menos un cargo para cobrar.');
    }
    final tutor = obtenerTutorPorId(tutorId);
    if (tutor.academiaId != academia.id || tutor.bloqueadoArco) {
      throw StateError('Tutor inválido o bloqueado por ARCO.');
    }

    final fechaEmision = emitidoEnIso ?? ahoraIso();
    final lineas = <LineaTicket>[];
    var sumaPagada = 0;

    // Primera pasada: validación de cargos y montos.
    for (final entry in abonosPorCargoId.entries) {
      final cargoId = entry.key;
      final montoAbono = entry.value;
      if (montoAbono <= 0) {
        throw ArgumentError.value(
          montoAbono,
          'abonosPorCargoId[$cargoId]',
          'El monto a abonar debe ser mayor a 0 centavos.',
        );
      }
      final cargo = cargos.firstWhere(
        (c) => c.id == cargoId,
        orElse: () => throw ArgumentError('Cargo no encontrado: $cargoId'),
      );
      if (cargo.tutorId != tutorId || cargo.academiaId != academia.id) {
        throw StateError('El cargo $cargoId no pertenece al tutor $tutorId.');
      }
      if (cargo.estado == EstadoCargo.pagado ||
          cargo.estado == EstadoCargo.cancelado) {
        throw StateError(
          'El cargo $cargoId ya está ${cargo.estado.name} y no admite abonos.',
        );
      }
      if (montoAbono > cargo.saldoCentavos) {
        throw ArgumentError(
          'El abono ($montoAbono) supera el saldo pendiente (${cargo.saldoCentavos}) del cargo $cargoId.',
        );
      }
    }

    // Segunda pasada: aplicación de abonos y actualización de pedidos de equipo.
    for (final entry in abonosPorCargoId.entries) {
      final cargoId = entry.key;
      final montoAbono = entry.value;
      final idxCargo = cargos.indexWhere((c) => c.id == cargoId);
      final cargo = cargos[idxCargo];

      final nuevoPagado = cargo.pagadoCentavos + montoAbono;
      final nuevoSaldo = cargo.saldoCentavos - montoAbono;
      final nuevoEstado = nuevoSaldo == 0
          ? EstadoCargo.pagado
          : EstadoCargo.abonadoParcial;

      final cargoActualizado = cargo.copyWith(
        pagadoCentavos: nuevoPagado,
        saldoCentavos: nuevoSaldo,
        estado: nuevoEstado,
      );
      cargos[idxCargo] = cargoActualizado;

      String nombreAlumno = 'Familia';
      if (cargo.alumnoId != null) {
        final al = alumnos.where((a) => a.id == cargo.alumnoId);
        if (al.isNotEmpty) {
          nombreAlumno = al.first.nombreCompleto;
        }
      }

      lineas.add(
        LineaTicket(
          cargoId: cargo.id,
          alumnoNombre: nombreAlumno,
          concepto: cargo.concepto,
          montoAbonadoCentavos: montoAbono,
          saldoRestanteCargoCentavos: nuevoSaldo,
        ),
      );
      sumaPagada += montoAbono;

      // Si el cargo quedó liquidado y corresponde a un PedidoEquipo,
      // transiciona automáticamente a pagadoPendienteEntrega.
      if (nuevoEstado == EstadoCargo.pagado) {
        for (var p = 0; p < pedidosEquipo.length; p++) {
          final pedido = pedidosEquipo[p];
          if ((pedido.cargoId == cargo.id ||
                  cargo.referenciaOrigenId == pedido.id) &&
              pedido.estadoEntrega == EstadoEntregaEquipo.pendientePago) {
            pedidosEquipo[p] = pedido.copyWith(
              estadoEntrega: EstadoEntregaEquipo.pagadoPendienteEntrega,
            );
          }
        }
      }
    }

    final diaEmision = _diaLocal(fechaEmision);
    final anio = diaEmision.length >= 4
        ? diaEmision.substring(0, 4)
        : hoyIso().substring(0, 4);
    final consecutivo =
        _siguienteConsecutivoFolio(anio).toString().padLeft(5, '0');
    final folio = '$prefijoAparato-$anio-$consecutivo';
    final hashVerificacion = _calcularHashCorto(
      '${academia.id}|$folio|$sumaPagada|$fechaEmision',
    );
    final qrVerificacion =
        'dojang://verify/${academia.id}/$folio/$hashVerificacion';

    if (metodoPago == MetodoPago.efectivo &&
        recibidoCentavosOpcional != null &&
        recibidoCentavosOpcional < sumaPagada) {
      throw ArgumentError(
        'El monto recibido (${formatearMxn(recibidoCentavosOpcional)}) es menor al total a cobrar (${formatearMxn(sumaPagada)}).',
      );
    }
    final cambioCentavos =
        (metodoPago == MetodoPago.efectivo && recibidoCentavosOpcional != null)
            ? (recibidoCentavosOpcional - sumaPagada)
            : null;

    final ticket = TicketPago(
      id: _siguienteId('tkt'),
      folio: folio,
      academiaId: academia.id,
      tutorId: tutorId,
      emitidoEnIso: fechaEmision,
      metodoPago: metodoPago,
      referenciaPagoOpcional: referenciaPagoOpcional,
      lineas: lineas,
      totalPagadoCentavos: sumaPagada,
      recibidoCentavosOpcional: recibidoCentavosOpcional,
      cambioCentavosOpcional: cambioCentavos,
      cajeroUsuarioId: cajeroUsuarioId,
      cobradoPorNombreOpcional: cobradoPorNombreOpcional,
      cancelado: false,
      sincronizadoNube: sincronizadoNube,
      codigoVerificacionQr: qrVerificacion,
    );

    tickets.add(ticket);
    _encolarOutbox(
      tipoOperacion: 'EMITIR_TICKET_PAGO',
      entidadId: ticket.id,
      payload: ticket.toJson(),
      fechaIso: fechaEmision,
    );
    promoverPendientesPagados(fechaIso: fechaEmision);
    return ticket;
  }

  /// Verifica que un [codigoQr] de comprobante corresponda a un [TicketPago]
  /// existente en la academia, vigente (no cancelado) y cuyo hash criptográfico
  /// corto coincida con sus datos inmutables.
  bool verificarQrTicket(String codigoQr) {
    final limpio = codigoQr.trim();
    if (!limpio.startsWith('dojang://verify/')) {
      return false;
    }
    for (final ticket in tickets) {
      if (ticket.codigoVerificacionQr == limpio) {
        if (ticket.cancelado || ticket.academiaId != academia.id) {
          return false;
        }
        final hashEsperado = _calcularHashCorto(
          '${ticket.academiaId}|${ticket.folio}|${ticket.totalPagadoCentavos}|${ticket.emitidoEnIso}',
        );
        final qrEsperado =
            'dojang://verify/${ticket.academiaId}/${ticket.folio}/$hashEsperado';
        return limpio == qrEsperado;
      }
    }
    return false;
  }

  /// Cancela un ticket emitido generando evento de reverso auditable
  /// (D-10: un ticket nunca se borra de la lista, solo se marca cancelado con
  /// motivo obligatorio y folio de reverso, restaurando el saldo de los cargos).
  TicketPago cancelarTicket({
    required String ticketId,
    required String motivo,
    required String actorUsuarioId,
    RolUsuario rolActor = RolUsuario.dueno,
    String? canceladoEnIso,
  }) {
    if (rolActor != RolUsuario.dueno) {
      throw StateError(
        'Solo el rol Dueño puede autorizar la cancelación de un ticket emitido.',
      );
    }
    if (motivo.trim().isEmpty) {
      throw ArgumentError(
        'Es obligatorio especificar el motivo de cancelación del ticket.',
      );
    }
    final idxTicket = tickets.indexWhere((t) => t.id == ticketId);
    if (idxTicket < 0) {
      throw ArgumentError('Ticket no encontrado: $ticketId');
    }
    final ticketOriginal = tickets[idxTicket];
    if (ticketOriginal.cancelado) {
      throw StateError('El ticket ${ticketOriginal.folio} ya está cancelado.');
    }

    // Revertir los abonos aplicados en cada cargo del ticket.
    for (final linea in ticketOriginal.lineas) {
      final idxCargo = cargos.indexWhere((c) => c.id == linea.cargoId);
      if (idxCargo >= 0) {
        final cargo = cargos[idxCargo];
        final nuevoPagado =
            math.max(0, cargo.pagadoCentavos - linea.montoAbonadoCentavos);
        final nuevoSaldo = cargo.totalCentavos - nuevoPagado;
        final nuevoEstado = nuevoPagado == 0
            ? EstadoCargo.pendiente
            : EstadoCargo.abonadoParcial;
        cargos[idxCargo] = cargo.copyWith(
          pagadoCentavos: nuevoPagado,
          saldoCentavos: nuevoSaldo,
          estado: nuevoEstado,
        );

        // Si un pedido de equipo estaba pendiente de entrega pero su cargo
        // dejó de estar pagado, regresa a pendientePago.
        for (var p = 0; p < pedidosEquipo.length; p++) {
          final pedido = pedidosEquipo[p];
          if (pedido.cargoId == cargo.id &&
              pedido.estadoEntrega ==
                  EstadoEntregaEquipo.pagadoPendienteEntrega) {
            pedidosEquipo[p] = pedido.copyWith(
              estadoEntrega: EstadoEntregaEquipo.pendientePago,
            );
          }
        }
      }
    }

    final ticketCancelado = ticketOriginal.copyWith(
      cancelado: true,
      motivoCancelacionOpcional: motivo.trim(),
      folioReversoOpcional: 'REV-${ticketOriginal.folio}',
    );
    tickets[idxTicket] = ticketCancelado;

    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'CANCELACION_TICKET_PAGO',
      entidad: 'tickets_pago',
      registroId: ticketCancelado.id,
      detalle:
          'Cancelación de folio ${ticketCancelado.folio} (${ticketCancelado.folioReversoOpcional}): ${motivo.trim()}',
      fechaIso: canceladoEnIso,
    );
    _encolarOutbox(
      tipoOperacion: 'CANCELAR_TICKET_PAGO',
      entidadId: ticketCancelado.id,
      payload: ticketCancelado.toJson(),
      fechaIso: canceladoEnIso,
    );
    return ticketCancelado;
  }

  /// Calcula el corte de caja sumando únicamente los tickets vigentes
  /// (no cancelados), incluso si el expediente fue posteriormente disociado
  /// por cancelación ARCO.
  ResumenCorteCaja calcularCorteCaja({String? fechaDiaIso}) {
    var total = 0;
    var efectivo = 0;
    var transferencia = 0;
    var terminal = 0;
    var vigentes = 0;
    var cancelados = 0;
    final porTipo = <TipoCargo, int>{
      for (final tipo in TipoCargo.values) tipo: 0,
    };

    final diaFiltro = fechaDiaIso == null ? null : _diaLocal(fechaDiaIso);
    for (final ticket in tickets) {
      if (diaFiltro != null &&
          !_diaLocal(ticket.emitidoEnIso).startsWith(diaFiltro)) {
        continue;
      }
      if (ticket.cancelado) {
        cancelados++;
        continue;
      }
      vigentes++;
      total += ticket.totalPagadoCentavos;
      switch (ticket.metodoPago) {
        case MetodoPago.efectivo:
          efectivo += ticket.totalPagadoCentavos;
        case MetodoPago.transferencia:
          transferencia += ticket.totalPagadoCentavos;
        case MetodoPago.terminal:
          terminal += ticket.totalPagadoCentavos;
      }
      for (final linea in ticket.lineas) {
        final cargoMatch = cargos.where((c) => c.id == linea.cargoId);
        final tipo =
            cargoMatch.isNotEmpty ? cargoMatch.first.tipo : TipoCargo.otro;
        porTipo[tipo] = (porTipo[tipo] ?? 0) + linea.montoAbonadoCentavos;
      }
    }

    return ResumenCorteCaja(
      totalCobradoCentavos: total,
      totalEfectivoCentavos: efectivo,
      totalTransferenciaCentavos: transferencia,
      totalTerminalCentavos: terminal,
      ticketsVigentesCount: vigentes,
      ticketsCanceladosCount: cancelados,
      ingresosPorTipoCentavos: porTipo,
    );
  }

  /// Números de un mes (`2027-01`). Solo el dueño: trae gastos y sueldos.
  ReporteMes reporteMes(String periodo, {RolUsuario rolActor = RolUsuario.dueno}) {
    exigirPermisoNominaDueno(rolActor);
    bool delMes(String? iso) => iso != null && _diaLocal(iso).startsWith('$periodo-');

    // Un recibo del mes cuenta igual que en el corte de caja.
    final porMetodo = <MetodoPago, int>{for (final m in MetodoPago.values) m: 0};
    for (final t in tickets) {
      if (t.cancelado || !delMes(t.emitidoEnIso)) continue;
      porMetodo[t.metodoPago] = porMetodo[t.metodoPago]! + t.totalPagadoCentavos;
    }
    final corte = calcularCorteCaja(fechaDiaIso: periodo);

    final porCategoria = <CategoriaGasto, int>{};
    for (final g in gastos) {
      if (g.cancelado || !delMes(g.fechaIso)) continue;
      porCategoria[g.categoria] = (porCategoria[g.categoria] ?? 0) + g.montoCentavos;
    }

    final mensualidades = cargos.where(
      (c) =>
          c.tipo == TipoCargo.mensualidad &&
          c.periodoOpcional == periodo &&
          c.estado != EstadoCargo.cancelado,
    );
    final mes = DateTime.parse('$periodo-15T12:00:00');
    return ReporteMes(
      periodo: periodo,
      cobradoCentavos: corte.totalCobradoCentavos,
      cobradoPorTipo: corte.ingresosPorTipoCentavos,
      cobradoPorMetodo: porMetodo,
      recibos: corte.ticketsVigentesCount,
      recibosCancelados: corte.ticketsCanceladosCount,
      gastosPorCategoria: porCategoria,
      sueldosCentavos: pagosSueldo
          .where((p) => delMes(p.fechaIso))
          .fold(0, (s, p) => s + p.montoCentavos),
      mensualidadesCentavos: mensualidades.fold(0, (s, c) => s + c.totalCentavos),
      mensualidadesPagadasCentavos:
          mensualidades.fold(0, (s, c) => s + c.pagadoCentavos),
      porCobrarHoyCentavos: saldoPorCobrarTotalCentavos,
      alumnosActivosHoy: alumnosActivos.length,
      altas: alumnos.where((a) => delMes(a.fechaAltaIsoOpcional)).length,
      bajas: alumnos
          .where((a) => !a.activo && delMes(a.fechaBajaIsoOpcional))
          .length,
      grupos: <({String nombre, int alumnos, int? asistenciaPct})>[
        for (final g in gruposAcademia.where((g) => g.activo))
          (
            nombre: g.nombre,
            alumnos: g.alumnosIds
                .where((id) => alumnosActivos.any((a) => a.id == id))
                .length,
            asistenciaPct: asistencias.any(
              (a) =>
                  a.fechaDiaIso.startsWith('$periodo-') &&
                  (a.estado == EstadoAsistencia.presente ||
                      a.estado == EstadoAsistencia.falta) &&
                  (a.grupoIdOpcional == g.id ||
                      (a.grupoIdOpcional == null &&
                          g.alumnosIds.contains(a.alumnoId))),
            )
                ? asistenciaMesGrupo(g.id, referencia: mes)
                : null,
          ),
      ],
      prospectosNuevos: prospectos.where((p) => delMes(p.creadoEnIso)).length,
      prospectosInscritos: prospectos
          .where(
            (p) =>
                p.estado == EstadoProspecto.inscrito &&
                delMes(p.cerradoEnIsoOpcional),
          )
          .length,
    );
  }

  /// Total de egresos operativos vigentes registrados en la academia.
  int get totalGastosVigentesCentavos => gastos
      .where((g) => !g.cancelado)
      .fold<int>(0, (acc, g) => acc + g.montoCentavos);

  /// Total de cuentas por cobrar (cargos pendientes o con abono parcial).
  int get saldoPorCobrarTotalCentavos => cargos
      .where(
        (c) =>
            (c.estado == EstadoCargo.pendiente ||
                c.estado == EstadoCargo.abonadoParcial) &&
            c.saldoCentavos > 0,
      )
      .fold<int>(0, (acc, c) => acc + c.saldoCentavos);

  /// Balance neto disponible en caja (`Ingresos vigentes − Gastos vigentes`).
  int get balanceNetoCentavos =>
      calcularCorteCaja().totalCobradoCentavos - totalGastosVigentesCentavos;

  /// Total de integrantes activos de la academia (alumnos activos + instructores en plantilla).
  int get totalIntegrantesActivos =>
      alumnosActivos.length + academia.instructoresActivosCount;

  /// Ingreso bruto mensual estimado por colegiaturas de los alumnos activos,
  /// con los descuentos por hermanos y las becas o cuotas de cada quien.
  int get colegiaturasMensualesEstimadasCentavos {
    final base = academia.mensualidadBaseCentavos;
    var total = 0;
    final contabilizados = <String>{};

    for (final tutor in tutores.where((t) => !t.bloqueadoArco)) {
      final hijos = hijosDeTutor(tutor.id, incluirBloqueados: false)
          .where((a) => a.activo)
          .toList();
      for (var i = 0; i < hijos.length; i++) {
        contabilizados.add(hijos[i].id);
        total += hijos[i].cuotaMensualCentavosOpcional ??
            base - academia.descuentoHermanoCentavos(i, base);
      }
    }

    for (final al in alumnosActivos) {
      if (!contabilizados.contains(al.id)) {
        total += al.cuotaMensualCentavosOpcional ?? base;
      }
    }
    return total;
  }

  /// Cuenta cuántas semanas de pago (viernes) tiene el mes indicado o el mes
  /// actual según [relojDoyang] (4 o 5 semanas).
  int semanasDelMes({int? anio, int? mes}) {
    final ahora = relojDoyang();
    final y = anio ?? ahora.year;
    final m = mes ?? ahora.month;
    final diasEnMes = DateTime(y, m + 1, 0).day;
    var viernes = 0;
    for (var d = 1; d <= diasEnMes; d++) {
      if (DateTime(y, m, d).weekday == DateTime.friday) {
        viernes++;
      }
    }
    return viernes;
  }

  /// Sueldos mensuales comprometidos de la plantilla de instructores
  /// (`sueldo semanal × semanas del mes` más recibos vigentes de honorarios adicionales).
  int get sueldosMensualesEstimadosCentavos {
    final honorariosExtra = gastos
        .where(
          (g) =>
              !g.cancelado &&
              g.categoria == CategoriaGasto.nominaInstructores &&
              _diaLocal(g.fechaIso).startsWith('${periodoActual()}-'),
        )
        .fold<int>(0, (acc, g) => acc + g.montoCentavos);
    return (academia.sueldoSemanalPlantillaCentavos * semanasDelMes()) +
        honorariosExtra;
  }

  /// Ingresos estimados netos del mes (`Colegiaturas esperadas − Sueldos`).
  int get ingresosEstimadosNetosCentavos =>
      colegiaturasMensualesEstimadasCentavos -
      sueldosMensualesEstimadosCentavos;

  /// Lo cobrado en el mes en curso con recibos vigentes.
  int get ingresosObtenidosCentavos =>
      calcularCorteCaja(fechaDiaIso: periodoActual()).totalCobradoCentavos;

  // ===========================================================================
  // NÓMINA POR INSTRUCTOR, PUESTOS CONFIGURABLES Y GRUPOS (1 y 4)
  // ===========================================================================

  /// Crea o renombra un puesto del personal (solo jefe general / dueño).
  PuestoPersonal guardarPuestoPersonal({
    String? id,
    required String nombre,
    bool activo = true,
    RolUsuario rolActor = RolUsuario.dueno,
    String actorUsuarioId = 'dueno-1',
  }) {
    exigirPermisoNominaDueno(rolActor);
    final puestoId = id ?? _siguienteId('puesto');
    final nuevo = PuestoPersonal(
      id: puestoId,
      academiaId: academia.id,
      nombre: nombre.trim(),
      activo: activo,
    );
    final idx = puestosPersonal.indexWhere((p) => p.id == puestoId);
    if (idx >= 0) {
      puestosPersonal[idx] = nuevo;
    } else {
      puestosPersonal.add(nuevo);
    }
    _encolarOutbox(
      tipoOperacion: 'GUARDAR_PUESTO_PERSONAL',
      entidadId: puestoId,
      payload: nuevo.toJson(),
    );
    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'GUARDAR_PUESTO_PERSONAL',
      entidad: 'puestos_personal',
      registroId: puestoId,
      detalle: 'Puesto "${nuevo.nombre}" (${nuevo.activo ? "activo" : "inactivo"}).',
    );
    return nuevo;
  }

  /// Lista del personal visible únicamente para el jefe general (dueño).
  List<PersonalAcademia> personalVisiblePara(RolUsuario rolActor) {
    exigirPermisoNominaDueno(rolActor);
    return List<PersonalAcademia>.unmodifiable(personalAcademia);
  }

  /// Registra o actualiza a un integrante del personal con su puesto y sueldo.
  PersonalAcademia guardarPersonalAcademia({
    String? id,
    required String nombre,
    required String puestoId,
    required int montoSueldoCentavos,
    required PeriodoSueldo periodoSueldo,
    bool activo = true,
    RolUsuario rolActor = RolUsuario.dueno,
    String actorUsuarioId = 'dueno-1',
  }) {
    exigirPermisoNominaDueno(rolActor);
    if (!puestosPersonal.any((p) => p.id == puestoId)) {
      throw ArgumentError('El puesto seleccionado no existe.');
    }
    final personaId = id ?? _siguienteId('personal');
    final nuevo = PersonalAcademia(
      id: personaId,
      academiaId: academia.id,
      nombre: nombre.trim(),
      puestoId: puestoId,
      montoSueldoCentavos: montoSueldoCentavos,
      periodoSueldo: periodoSueldo,
      activo: activo,
    );
    final idx = personalAcademia.indexWhere((p) => p.id == personaId);
    if (idx >= 0) {
      personalAcademia[idx] = nuevo;
    } else {
      personalAcademia.add(nuevo);
    }
    _encolarOutbox(
      tipoOperacion: 'GUARDAR_PERSONAL_ACADEMIA',
      entidadId: personaId,
      payload: nuevo.toJson(),
    );
    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'GUARDAR_PERSONAL_ACADEMIA',
      entidad: 'personal_academia',
      registroId: personaId,
      detalle: 'Personal "${nuevo.nombre}" (${nuevo.periodoSueldo.etiqueta}).',
    );
    return nuevo;
  }

  /// Registra un pago de sueldo en el historial de un integrante del personal.
  PagoSueldo registrarPagoSueldo({
    required String personalId,
    int? montoCentavosOpcional,
    String? fechaIsoOpcional,
    String notas = '',
    RolUsuario rolActor = RolUsuario.dueno,
    String actorUsuarioId = 'dueno-1',
  }) {
    exigirPermisoNominaDueno(rolActor);
    final persona = personalAcademia.firstWhere(
      (p) => p.id == personalId,
      orElse: () => throw ArgumentError('Personal no encontrado: $personalId'),
    );
    final puesto = puestosPersonal.firstWhere(
      (p) => p.id == persona.puestoId,
      orElse: () => PuestoPersonal(
        id: persona.puestoId,
        academiaId: academia.id,
        nombre: 'Personal',
      ),
    );
    final monto = montoCentavosOpcional ?? persona.montoSueldoCentavos;
    if (monto <= 0) {
      throw StateError(
        '${persona.nombre} no tiene sueldo capturado. Escríbelo antes de registrar el pago.',
      );
    }
    final pago = PagoSueldo(
      id: _siguienteId('sueldo'),
      academiaId: academia.id,
      personalId: persona.id,
      nombrePersonalSnapshot: persona.nombre,
      puestoSnapshot: puesto.nombre,
      montoCentavos: monto,
      periodoSueldo: persona.periodoSueldo,
      fechaIso: fechaIsoOpcional ?? hoyIso(),
      notas: notas.trim(),
      registradoPorUsuarioId: actorUsuarioId,
    );
    pagosSueldo.add(pago);
    _encolarOutbox(
      tipoOperacion: 'REGISTRAR_PAGO_SUELDO',
      entidadId: pago.id,
      payload: pago.toJson(),
    );
    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'REGISTRAR_PAGO_SUELDO',
      entidad: 'pagos_sueldo',
      registroId: pago.id,
      detalle: 'Pago de sueldo ${formatearMxn(monto)} a ${persona.nombre}.',
    );
    return pago;
  }

  /// Devuelve el resumen mensual de casillas de pago para un integrante.
  ResumenPagosMesPersonal resumenPagosMesPersonal(
    String personalId, {
    int? anio,
    int? mes,
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    exigirPermisoNominaDueno(rolActor);
    final persona = personalAcademia.firstWhere(
      (p) => p.id == personalId,
      orElse: () => throw ArgumentError('Personal no encontrado: $personalId'),
    );
    final hoy = relojDoyang().toLocal();
    final a = anio ?? hoy.year;
    final m = mes ?? hoy.month;
    final mesIso =
        '${a.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}';
    final fechas = fechasDePagoDelMes(a, m, persona.periodoSueldo);
    final pagosDelMes = pagosSueldo
        .where((p) =>
            p.personalId == personalId &&
            (p.mesIsoOpcional == mesIso ||
                (p.mesIsoOpcional == null && p.fechaIso.startsWith(mesIso))))
        .toList();

    final casillas = <CasillaPagoMes>[];
    for (var i = 0; i < fechas.length; i++) {
      final encontrado = pagosDelMes
          .where((p) =>
              p.indiceCasillaOpcional == i ||
              (p.indiceCasillaOpcional == null && p.fechaIso == fechas[i]))
          .firstOrNull;
      casillas.add(
        CasillaPagoMes(
          indice: i,
          fechaIso: fechas[i],
          pagoExistente: encontrado,
        ),
      );
    }
    return ResumenPagosMesPersonal(mesIso: mesIso, casillas: casillas);
  }

  /// Marca una casilla de pago del mes como entregada (con fecha y quién marcó).
  PagoSueldo marcarPagoMesPersonal({
    required String personalId,
    required int anio,
    required int mes,
    required int indiceCasilla,
    required String fechaCasillaIso,
    String? marcadoPorNombre,
    RolUsuario rolActor = RolUsuario.dueno,
    String actorUsuarioId = 'dueno-1',
  }) {
    exigirPermisoNominaDueno(rolActor);
    final persona = personalAcademia.firstWhere(
      (p) => p.id == personalId,
      orElse: () => throw ArgumentError('Personal no encontrado: $personalId'),
    );
    final mesIso =
        '${anio.toString().padLeft(4, '0')}-${mes.toString().padLeft(2, '0')}';
    final yaMarcado = pagosSueldo
        .where((p) =>
            p.personalId == personalId &&
            p.mesIsoOpcional == mesIso &&
            p.indiceCasillaOpcional == indiceCasilla)
        .firstOrNull;
    if (yaMarcado != null) return yaMarcado;

    final puesto = puestosPersonal.firstWhere(
      (p) => p.id == persona.puestoId,
      orElse: () => PuestoPersonal(
        id: persona.puestoId,
        academiaId: academia.id,
        nombre: 'Personal',
      ),
    );
    final monto = persona.montoSueldoCentavos;
    if (monto <= 0) {
      throw StateError(
        '${persona.nombre} no tiene sueldo capturado. Escríbelo antes de marcar el pago.',
      );
    }
    final pago = PagoSueldo(
      id: _siguienteId('sueldo'),
      academiaId: academia.id,
      personalId: persona.id,
      nombrePersonalSnapshot: persona.nombre,
      puestoSnapshot: puesto.nombre,
      montoCentavos: monto,
      periodoSueldo: persona.periodoSueldo,
      fechaIso: hoyIso(),
      notas: 'Pago $mesIso · casilla ${indiceCasilla + 1} ($fechaCasillaIso)',
      registradoPorUsuarioId: actorUsuarioId,
      mesIsoOpcional: mesIso,
      indiceCasillaOpcional: indiceCasilla,
      marcadoPorNombreOpcional: marcadoPorNombre?.trim().isNotEmpty == true
          ? marcadoPorNombre!.trim()
          : academia.nombre,
    );
    pagosSueldo.add(pago);
    _encolarOutbox(
      tipoOperacion: 'REGISTRAR_PAGO_SUELDO',
      entidadId: pago.id,
      payload: pago.toJson(),
    );
    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'MARCAR_PAGO_SUELDO_MES',
      entidad: 'pagos_sueldo',
      registroId: pago.id,
      detalle: 'Marcó pago $mesIso (${indiceCasilla + 1}) a ${persona.nombre}.',
    );
    return pago;
  }

  /// Revierte ("Desmarcar") un pago de sueldo previamente marcado y lo quita del historial.
  void desmarcarPagoMesPersonal({
    required String pagoSueldoId,
    RolUsuario rolActor = RolUsuario.dueno,
    String actorUsuarioId = 'dueno-1',
  }) {
    exigirPermisoNominaDueno(rolActor);
    final idx = pagosSueldo.indexWhere((p) => p.id == pagoSueldoId);
    if (idx < 0) return;
    final eliminado = pagosSueldo.removeAt(idx);
    _encolarOutbox(
      tipoOperacion: 'DESMARCAR_PAGO_SUELDO',
      entidadId: eliminado.id,
      payload: <String, dynamic>{'id': eliminado.id},
    );
    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'DESMARCAR_PAGO_SUELDO',
      entidad: 'pagos_sueldo',
      registroId: eliminado.id,
      detalle:
          'Desmarcó pago ${eliminado.mesIsoOpcional ?? eliminado.fechaIso} de ${eliminado.nombrePersonalSnapshot}.',
    );
  }

  /// Historial de pagos de sueldo de un integrante (solo jefe general).
  List<PagoSueldo> pagosDePersonal(
    String personalId, {
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    exigirPermisoNominaDueno(rolActor);
    return pagosSueldo
        .where((p) => p.personalId == personalId)
        .toList()
        .reversed
        .toList();
  }

  /// Crea o actualiza un grupo u horario de clase.
  GrupoAcademia guardarGrupoAcademia({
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
    List<String>? alumnosIds,
    bool activo = true,
    RolUsuario rolActor = RolUsuario.dueno,
    String actorUsuarioId = 'dueno-1',
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError(
        'Solo el dueño o recepción pueden crear o editar grupos.',
      );
    }
    final grupoId = id ?? _siguienteId('grupo');
    final existente = gruposAcademia.where((g) => g.id == grupoId).firstOrNull;
    final listaInstructores =
        (instructoresIds != null && instructoresIds.isNotEmpty)
            ? instructoresIds
            : <String>[instructorId.trim()];
    final grupo = GrupoAcademia(
      id: grupoId,
      academiaId: academia.id,
      nombre: nombre.trim(),
      nivel: nivel,
      ramaOpcional: ramaOpcional,
      diasTexto: diasTexto.trim(),
      horaInicio: horaInicio.trim(),
      horaFin: horaFin.trim(),
      horarioPorDia: horarioPorDia,
      instructorId: listaInstructores.first,
      instructoresIds: listaInstructores,
      alumnosIds: alumnosIds ?? existente?.alumnosIds ?? const <String>[],
      activo: activo,
    );
    final idx = gruposAcademia.indexWhere((g) => g.id == grupoId);
    if (idx >= 0) {
      gruposAcademia[idx] = grupo;
    } else {
      gruposAcademia.add(grupo);
    }
    _encolarOutbox(
      tipoOperacion: 'GUARDAR_GRUPO_ACADEMIA',
      entidadId: grupoId,
      payload: grupo.toJson(),
    );
    return grupo;
  }

  /// Elimina (desactiva) un grupo y deja a sus alumnos sin grupo (sin borrarlos).
  /// Devuelve cuántos alumnos quedaron sin grupo.
  int eliminarGrupoAcademia({
    required String grupoId,
    RolUsuario rolActor = RolUsuario.dueno,
    String actorUsuarioId = 'dueno-1',
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError('Solo el dueño o recepción pueden eliminar grupos.');
    }
    final idx = gruposAcademia.indexWhere((g) => g.id == grupoId);
    if (idx < 0) throw ArgumentError('Grupo no encontrado: $grupoId');
    final g = gruposAcademia[idx];
    final cantidadAlumnos = g.alumnosIds.length;
    final desactivado = g.copyWith(
      activo: false,
      alumnosIds: const <String>[],
    );
    gruposAcademia[idx] = desactivado;
    _encolarOutbox(
      tipoOperacion: 'GUARDAR_GRUPO_ACADEMIA',
      entidadId: grupoId,
      payload: desactivado.toJson(),
    );
    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'ELIMINAR_GRUPO_ACADEMIA',
      entidad: 'grupos_academia',
      registroId: grupoId,
      detalle: 'Eliminó el grupo "${g.nombre}" ($cantidadAlumnos alumnos sin grupo).',
    );
    return cantidadAlumnos;
  }

  /// Indica si el alumno pertenece al menos a un grupo activo.
  bool alumnoTieneGrupoActivo(String alumnoId) {
    return gruposAcademia.any((g) => g.activo && g.alumnosIds.contains(alumnoId));
  }

  /// Alumnos activos que no tienen ningún grupo activo asignado.
  List<Alumno> alumnosSinGrupo() {
    return alumnos
        .where((a) => a.activo && !alumnoTieneGrupoActivo(a.id))
        .toList();
  }

  /// Asigna o quita un alumno de un grupo.
  GrupoAcademia actualizarAlumnoEnGrupo({
    required String grupoId,
    required String alumnoId,
    required bool asignar,
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError(
        'Solo el dueño o recepción pueden asignar alumnos a grupos.',
      );
    }
    final idx = gruposAcademia.indexWhere((g) => g.id == grupoId);
    if (idx < 0) throw ArgumentError('Grupo no encontrado: $grupoId');
    final g = gruposAcademia[idx];
    final nuevaLista = List<String>.from(g.alumnosIds);
    if (asignar) {
      if (!nuevaLista.contains(alumnoId)) nuevaLista.add(alumnoId);
    } else {
      nuevaLista.remove(alumnoId);
    }
    final actualizado = g.copyWith(alumnosIds: nuevaLista);
    gruposAcademia[idx] = actualizado;
    _encolarOutbox(
      tipoOperacion: 'GUARDAR_GRUPO_ACADEMIA',
      entidadId: grupoId,
      payload: actualizado.toJson(),
    );
    return actualizado;
  }

  /// Devuelve los grupos visibles según el rol:
  /// el jefe general ve todos; un instructor ve solo sus grupos asignados.
  List<GrupoAcademia> gruposVisiblesPara({
    required RolUsuario rolActor,
    String? instructorId,
  }) {
    final activos = gruposAcademia.where((g) => g.activo).toList();
    if (rolActor == RolUsuario.dueno || rolActor == RolUsuario.recepcion) {
      return activos;
    }
    if (rolActor == RolUsuario.instructor &&
        instructorId != null &&
        instructorId.trim().isNotEmpty) {
      return activos
          .where((g) => g.tieneInstructor(instructorId.trim()))
          .toList();
    }
    return const <GrupoAcademia>[];
  }

  /// Crea o actualiza un evento en el calendario de la academia.
  /// - Dueño: puede crear para cualquier destino (`general`, `grupos`, `alumnos`).
  /// - Instructor: solo para sus grupos o alumnos de sus grupos (nunca `general`),
  ///   y solo puede editar eventos que él mismo creó.
  /// - Recepción: solo avisos a las familias.
  /// - Tutor / Sinodal: no pueden crear ni editar eventos.
  EventoCalendario guardarEventoCalendario({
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
    RolUsuario rolActor = RolUsuario.dueno,
    String actorUsuarioId = 'dueno-1',
    String? actorNombre,
  }) {
    if (rolActor != RolUsuario.dueno &&
        rolActor != RolUsuario.instructor &&
        !(rolActor == RolUsuario.recepcion && tipo == TipoEventoCalendario.aviso)) {
      throw StateError(
        'Solo el jefe general o un instructor pueden crear eventos en el calendario.',
      );
    }
    if (rolActor == RolUsuario.instructor) {
      if (destino == DestinoEventoCalendario.general) {
        throw StateError(
          'Un instructor no puede crear eventos generales; solo para sus grupos o alumnos.',
        );
      }
      final misGruposIds = gruposAcademia
          .where((g) => g.activo && g.tieneInstructor(actorUsuarioId))
          .map((g) => g.id)
          .toSet();
      final misAlumnosIds = gruposAcademia
          .where((g) => g.activo && g.tieneInstructor(actorUsuarioId))
          .expand((g) => g.alumnosIds)
          .toSet();
      if (destino == DestinoEventoCalendario.grupos &&
          (gruposIds.isEmpty || gruposIds.any((id) => !misGruposIds.contains(id)))) {
        throw StateError(
          'Solo puedes agendar eventos para tus propios grupos.',
        );
      }
      if (destino == DestinoEventoCalendario.alumnos &&
          (alumnosIds.isEmpty || alumnosIds.any((id) => !misAlumnosIds.contains(id)))) {
        throw StateError(
          'Solo puedes agendar eventos para alumnos de tus propios grupos.',
        );
      }
    }

    final eventoId = id ?? _siguienteId('evt');
    final idx = eventosCalendario.indexWhere((e) => e.id == eventoId);
    if (idx >= 0) {
      final existente = eventosCalendario[idx];
      if (!puedeModificarEventoCalendario(
        evento: existente,
        rolActor: rolActor,
        actorUsuarioId: actorUsuarioId,
      )) {
        throw StateError('Solo quien creó el evento o el jefe general pueden editarlo.');
      }
    }

    final evento = EventoCalendario(
      id: eventoId,
      academiaId: academia.id,
      titulo: titulo.trim(),
      tipo: tipo,
      fechaInicioIso: fechaInicioIso,
      fechaFinIso: fechaFinIso ?? fechaInicioIso,
      todoElDia: todoElDia,
      horaInicioOpcional: todoElDia ? null : horaInicioOpcional,
      horaFinOpcional: todoElDia ? null : horaFinOpcional,
      lugarOpcional: lugarOpcional?.trim().isEmpty == true ? null : lugarOpcional?.trim(),
      descripcionOpcional:
          descripcionOpcional?.trim().isEmpty == true ? null : descripcionOpcional?.trim(),
      destino: destino,
      gruposIds: destino == DestinoEventoCalendario.grupos ? gruposIds : const <String>[],
      alumnosIds: destino == DestinoEventoCalendario.alumnos ? alumnosIds : const <String>[],
      avisarFamilias: avisarFamilias,
      creadoPorUsuarioId: idx >= 0 ? eventosCalendario[idx].creadoPorUsuarioId : actorUsuarioId,
      creadoPorNombre: idx >= 0
          ? eventosCalendario[idx].creadoPorNombre
          : (actorNombre?.trim().isNotEmpty == true ? actorNombre!.trim() : academia.nombre),
      creadoEnIso: idx >= 0 ? eventosCalendario[idx].creadoEnIso : hoyIso(),
    );

    if (idx >= 0) {
      eventosCalendario[idx] = evento;
    } else {
      eventosCalendario.add(evento);
    }
    _encolarOutbox(
      tipoOperacion: 'GUARDAR_EVENTO_CALENDARIO',
      entidadId: eventoId,
      payload: evento.toJson(),
    );
    return evento;
  }

  /// Elimina un evento del calendario (solo quien lo creó o el jefe general).
  void eliminarEventoCalendario({
    required String eventoId,
    RolUsuario rolActor = RolUsuario.dueno,
    String actorUsuarioId = 'dueno-1',
  }) {
    final idx = eventosCalendario.indexWhere((e) => e.id == eventoId);
    if (idx < 0) return;
    final evento = eventosCalendario[idx];
    if (!puedeModificarEventoCalendario(
      evento: evento,
      rolActor: rolActor,
      actorUsuarioId: actorUsuarioId,
    )) {
      throw StateError('Solo quien creó el evento o el jefe general pueden eliminarlo.');
    }
    eventosCalendario.removeAt(idx);
    _encolarOutbox(
      tipoOperacion: 'ELIMINAR_EVENTO_CALENDARIO',
      entidadId: eventoId,
      payload: <String, dynamic>{'id': eventoId},
    );
  }

  /// Lo que viene para Inicio: eventos, exámenes abiertos y torneos, por fecha.
  /// Si el examen o torneo ya tiene su evento ese día, no se repite.
  List<({String titulo, String fechaIso, TipoEventoCalendario tipo})>
      proximasFechas({
    required RolUsuario rolActor,
    String? usuarioId,
    required String desdeIso,
  }) {
    final eventos = eventosVisiblesPara(rolActor: rolActor, usuarioId: usuarioId)
        .where((e) => !e.esAviso && e.fechaFinIso.compareTo(desdeIso) >= 0)
        .toList();
    bool falta(TipoEventoCalendario tipo, String dia) =>
        dia.compareTo(desdeIso) >= 0 &&
        !eventos.any((e) => e.tipo == tipo && e.ocurreEnDia(dia));
    String dia(String iso) => iso.length > 10 ? iso.substring(0, 10) : iso;
    return <({String titulo, String fechaIso, TipoEventoCalendario tipo})>[
      for (final e in eventos)
        (titulo: e.titulo, fechaIso: e.fechaInicioIso, tipo: e.tipo),
      for (final c in convocatoriasExamen)
        if (!c.cerrada && falta(TipoEventoCalendario.examen, dia(c.fechaIso)))
          (
            titulo: c.titulo,
            fechaIso: dia(c.fechaIso),
            tipo: TipoEventoCalendario.examen,
          ),
      for (final t in torneos)
        if (falta(TipoEventoCalendario.torneo, dia(t.fechaEventoIso)))
          (
            titulo: t.nombre,
            fechaIso: dia(t.fechaEventoIso),
            tipo: TipoEventoCalendario.torneo,
          ),
    ]..sort((a, b) => a.fechaIso.compareTo(b.fechaIso));
  }

  /// Avisos que siguen a la vista en [diaIso], del más nuevo al más viejo.
  List<EventoCalendario> avisosVigentes(
    Iterable<EventoCalendario> eventos,
    String diaIso,
  ) =>
      eventos
          .where((e) => e.esAviso && e.fechaFinIso.compareTo(diaIso) >= 0)
          .toList()
          .reversed
          .toList();

  /// Familias a las que les toca [evento], con sus hijos activos.
  List<TutorFamilia> familiasDeEvento(EventoCalendario evento) {
    final deGrupos = <String>{
      for (final g in gruposAcademia)
        if (g.activo && evento.gruposIds.contains(g.id)) ...g.alumnosIds,
    };
    final tutoresIds = <String>{
      for (final a in alumnosActivos)
        if (switch (evento.destino) {
          DestinoEventoCalendario.general => true,
          DestinoEventoCalendario.grupos => deGrupos.contains(a.id),
          DestinoEventoCalendario.alumnos => evento.alumnosIds.contains(a.id),
        })
          a.tutorId,
    };
    return tutores
        .where((t) => tutoresIds.contains(t.id) && !t.bloqueadoArco)
        .toList()
      ..sort((a, b) => a.nombreCompleto.compareTo(b.nombreCompleto));
  }

  /// Devuelve los eventos del calendario visibles para el rol indicado.
  List<EventoCalendario> eventosVisiblesPara({
    required RolUsuario rolActor,
    String? usuarioId,
    String? tutorId,
    String? alumnoIdOpcional,
  }) {
    if (rolActor == RolUsuario.dueno || rolActor == RolUsuario.recepcion) {
      return List<EventoCalendario>.unmodifiable(eventosCalendario);
    }
    if (rolActor == RolUsuario.instructor) {
      final misGruposIds = (usuarioId != null && usuarioId.trim().isNotEmpty)
          ? gruposAcademia
              .where((g) => g.activo && g.tieneInstructor(usuarioId.trim()))
              .map((g) => g.id)
              .toSet()
          : const <String>{};
      return eventosCalendario.where((e) {
        if (e.destino == DestinoEventoCalendario.general) return true;
        if (usuarioId != null && e.creadoPorUsuarioId == usuarioId) return true;
        if (e.destino == DestinoEventoCalendario.grupos) {
          return e.gruposIds.any(misGruposIds.contains);
        }
        return false;
      }).toList();
    }
    if (rolActor == RolUsuario.tutor && tutorId != null) {
      final hijosIds = alumnos
          .where((a) =>
              a.activo &&
              a.tutorId == tutorId &&
              (alumnoIdOpcional == null || a.id == alumnoIdOpcional))
          .map((a) => a.id)
          .toSet();
      final gruposHijosIds = gruposAcademia
          .where((g) => g.activo && g.alumnosIds.any(hijosIds.contains))
          .map((g) => g.id)
          .toSet();
      return eventosCalendario.where((e) {
        switch (e.destino) {
          case DestinoEventoCalendario.general:
            return true;
          case DestinoEventoCalendario.grupos:
            // En el celular de la familia puede no venir la lista de grupos;
            // el servidor ya solo manda lo de sus hijos.
            return gruposAcademia.isEmpty
                ? e.gruposIds.isNotEmpty
                : e.gruposIds.any(gruposHijosIds.contains);
          case DestinoEventoCalendario.alumnos:
            return e.alumnosIds.any(hijosIds.contains);
        }
      }).toList();
    }
    return const <EventoCalendario>[];
  }

  /// Registra un gasto operativo del dojang validando rol (`dueno` o `recepcion`),
  /// montos positivos en centavos enteros y ausencia de PAN/CVV en la referencia.
  GastoAcademia registrarGasto({
    required String concepto,
    required CategoriaGasto categoria,
    required int montoCentavos,
    MetodoPago metodoPago = MetodoPago.efectivo,
    String? fechaIso,
    String? referenciaOpcional,
    String actorUsuarioId = 'dueno-1',
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError(
        'Solo los roles Dueño o Recepción pueden registrar gastos de la academia.',
      );
    }
    final diaGasto = (fechaIso ?? hoyIso()).trim();
    final gasto = GastoAcademia(
      id: _siguienteId('gasto'),
      academiaId: academia.id,
      concepto: concepto.trim(),
      categoria: categoria,
      montoCentavos: montoCentavos,
      metodoPago: metodoPago,
      fechaIso: diaGasto,
      referenciaOpcional:
          (referenciaOpcional != null && referenciaOpcional.trim().isNotEmpty)
              ? referenciaOpcional.trim()
              : null,
      registradoPorUsuarioId: actorUsuarioId,
    );
    gastos.add(gasto);
    final instanteRegistro = ahoraIso();
    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'REGISTRO_GASTO_OPERATIVO',
      entidad: 'gastos_academia',
      registroId: gasto.id,
      detalle:
          '${gasto.categoria.etiqueta}: ${gasto.concepto} (${formatearMxn(gasto.montoCentavos)})',
      fechaIso: instanteRegistro,
    );
    _encolarOutbox(
      tipoOperacion: 'REGISTRAR_GASTO',
      entidadId: gasto.id,
      payload: gasto.toJson(),
      fechaIso: instanteRegistro,
    );
    return gasto;
  }

  /// Cancela de forma inmutable y auditable un gasto operativo vigente,
  /// descontándolo de [totalGastosVigentesCentavos] y recalculando
  /// [balanceNetoCentavos].
  GastoAcademia cancelarGasto({
    required String gastoId,
    required String motivo,
    String actorUsuarioId = 'dueno-1',
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError(
        'Solo los roles Dueño o Recepción pueden cancelar gastos de la academia.',
      );
    }
    validarSinDatosTarjeta(motivo, campo: 'motivoCancelacionGasto');
    final motivoLimpio = motivo.trim();
    if (motivoLimpio.length < 3) {
      throw ArgumentError(
        'El motivo de cancelación del gasto debe tener al menos 3 caracteres.',
      );
    }
    final idxGasto = gastos.indexWhere((g) => g.id == gastoId);
    if (idxGasto < 0) {
      throw StateError('Gasto no encontrado: $gastoId');
    }
    final gastoActual = gastos[idxGasto];
    if (gastoActual.cancelado) {
      throw StateError('El gasto ya se encuentra cancelado.');
    }

    final actualizado = gastoActual.copyWith(cancelado: true);
    gastos[idxGasto] = actualizado;

    _registrarBitacora(
      actorUsuarioId: actorUsuarioId,
      rolActor: rolActor,
      accion: 'CANCELACION_GASTO_OPERATIVO',
      entidad: 'gastos_academia',
      registroId: actualizado.id,
      detalle:
          'Cancelación de gasto ${actualizado.concepto} (${formatearMxn(actualizado.montoCentavos)}): $motivoLimpio',
    );
    _encolarOutbox(
      tipoOperacion: 'CANCELAR_GASTO',
      entidadId: actualizado.id,
      payload: <String, dynamic>{
        'gastoId': actualizado.id,
        'motivo': motivoLimpio,
        'montoCentavos': actualizado.montoCentavos,
      },
    );
    return actualizado;
  }

  /// Este estado ya se compartió alguna vez con un servidor.
  bool get sincronizadoAlgunaVez =>
      identidadServidorOpcional != null ||
      ultimaSecuenciaCambiosRemotos > 0 ||
      colaOutbox.any((e) => e.sincronizado);

  /// Queda ligado a la base de datos [identidad]. Si es otra (por ejemplo, el
  /// servidor se volvió a instalar), su numeración empieza de nuevo.
  ///
  /// [desde]: hasta qué cambio de tablets ya está reflejado en estos datos.
  void ligarAServidor(String identidad, {int? desde}) {
    if (desde != null) {
      volverASecuencia(desde);
    } else if (identidadServidorOpcional != identidad) {
      volverASecuencia(0);
    }
    // El id era del otro servidor, aunque los dos vayan en el mismo número.
    if (identidadServidorOpcional != identidad) ultimoCambioRemotoIdOpcional = null;
    identidadServidorOpcional = identidad;
  }

  /// La siguiente vez se piden los cambios que siguen a [secuencia].
  void volverASecuencia(int secuencia) {
    if (secuencia == ultimaSecuenciaCambiosRemotos) return;
    ultimaSecuenciaCambiosRemotos = secuencia;
    ultimoCambioRemotoIdOpcional = null;
  }

  /// Quita de la cola los envíos viejos que el servidor ya confirmó.
  void limpiarOutboxConfirmado({int conservar = 200}) {
    var sobran = colaOutbox.where((e) => e.sincronizado).length - conservar;
    if (sobran <= 0) return;
    colaOutbox.removeWhere((e) => e.sincronizado && sobran-- > 0);
  }

  /// El servidor ya tenía otro movimiento con ese id (la computadora se
  /// reinstaló y volvió a contar desde cero): se manda con un id nuevo.
  void renombrarEventoOutbox(String id) {
    final idx = colaOutbox.indexWhere((e) => e.id == id && !e.sincronizado);
    if (idx < 0) return;
    final ev = colaOutbox[idx];
    colaOutbox[idx] = EventoOutbox(
      id: '$id-${_azarIds.nextInt(0xFFFFFF).toRadixString(16)}',
      academiaId: ev.academiaId,
      tipoOperacion: ev.tipoOperacion,
      entidadId: ev.entidadId,
      creadoEnIso: ev.creadoEnIso,
      payload: ev.payload,
    );
  }

  /// El servidor no acepta este movimiento: deja de mandarse y queda en la
  /// bitácora con su motivo. En esta computadora no se borra nada.
  void apartarEventoRechazado(String id, String motivo) {
    final idx = colaOutbox.indexWhere((e) => e.id == id && !e.sincronizado);
    if (idx < 0) return;
    final ev = colaOutbox[idx];
    colaOutbox[idx] = ev.copyWith(sincronizado: true);
    _registrarBitacora(
      actorUsuarioId: 'servidor',
      rolActor: RolUsuario.recepcion,
      accion: 'ENVIO_RECHAZADO',
      entidad: ev.tipoOperacion,
      registroId: ev.entidadId,
      detalle: motivo,
    );
  }

  static final math.Random _azarIds = math.Random.secure();

  /// Marca como sincronizados los eventos pendientes en [colaOutbox] y los
  /// tickets emitidos en modo offline.
  ///
  /// Cuando [idsEventos] es distinto de `null`, solo marca `sincronizado: true`
  /// en los eventos incluidos en ese corte y actualiza `sincronizadoNube` en
  /// los tickets correspondientes (o en todos si toda la cola quedó al día).
  int marcarOutboxSincronizado({Set<String>? idsEventos}) {
    var sincronizados = 0;
    if (idsEventos == null) {
      for (var i = 0; i < colaOutbox.length; i++) {
        if (!colaOutbox[i].sincronizado) {
          colaOutbox[i] = colaOutbox[i].copyWith(sincronizado: true);
          sincronizados++;
        }
      }
      for (var i = 0; i < tickets.length; i++) {
        if (!tickets[i].sincronizadoNube) {
          tickets[i] = tickets[i].copyWith(sincronizadoNube: true);
        }
      }
      return sincronizados;
    }

    final idsTicketsSincronizados = <String>{};
    for (var i = 0; i < colaOutbox.length; i++) {
      final ev = colaOutbox[i];
      if (idsEventos.contains(ev.id)) {
        if (!ev.sincronizado) {
          colaOutbox[i] = ev.copyWith(sincronizado: true);
          sincronizados++;
        }
        if (ev.tipoOperacion == 'EMITIR_TICKET_PAGO') {
          idsTicketsSincronizados.add(ev.entidadId);
        }
      }
    }

    final todosSincronizados =
        idsEventos.isNotEmpty && colaOutbox.every((e) => e.sincronizado);
    for (var i = 0; i < tickets.length; i++) {
      if (!tickets[i].sincronizadoNube &&
          (todosSincronizados ||
              idsTicketsSincronizados.contains(tickets[i].id))) {
        tickets[i] = tickets[i].copyWith(sincronizadoNube: true);
      }
    }
    return sincronizados;
  }

  // ===========================================================================
  // M4 · GRADOS, ELEGIBILIDAD Y EXÁMENES INTERNOS
  // ===========================================================================

  /// Elegibilidad para un examen: los meses se cuentan al día del examen, no al
  /// día en que se inscribe.
  DictamenElegibilidad elegibilidadPara(
    ConvocatoriaExamen convocatoria,
    String alumnoId,
  ) {
    final hoy = relojDoyang().toLocal();
    final dia = DateTime.tryParse(convocatoria.fechaIso);
    return evaluarElegibilidadExamen(
      alumnoId,
      fechaReferencia: dia != null && dia.isAfter(hoy) ? dia : hoy,
    );
  }

  /// Evalúa si un alumno cumple los 3 requisitos para ascender al siguiente
  /// grado en el escalafón: asistencias mínimas, meses mínimos en el grado
  /// actual y pagos de mensualidad al corriente.
  DictamenElegibilidad evaluarElegibilidadExamen(
    String alumnoId, {
    DateTime? fechaReferencia,
  }) {
    final alumno = obtenerAlumnoPorId(alumnoId);
    final gradoActual = obtenerGradoPorId(alumno.gradoActualId);
    final siguiente = obtenerSiguienteGrado(alumno.gradoActualId);
    final ref = fechaReferencia ?? relojDoyang().toLocal();

    if (siguiente == null) {
      return DictamenElegibilidad(
        alumnoId: alumnoId,
        gradoActual: gradoActual,
        siguienteGrado: null,
        elegible: false,
        cumpleAsistencias: true,
        cumpleTiempoMeses: true,
        cumplePagosAlCorriente: true,
        asistenciasActuales: alumno.asistenciasEnGradoActual,
        asistenciasRequeridas: 0,
        mesesTranscurridos: 0,
        mesesRequeridos: 0,
        adeudoCentavos: 0,
        motivos: const <String>[
          'El alumno ya alcanzó el grado máximo configurado en la academia.',
        ],
      );
    }

    final fechaUltimo = DateTime.parse(alumno.fechaUltimoGradoIso);
    var mesesTranscurridos = (ref.year - fechaUltimo.year) * 12 +
        (ref.month - fechaUltimo.month);
    if (ref.day < fechaUltimo.day) {
      mesesTranscurridos--;
    }
    mesesTranscurridos = math.max(0, mesesTranscurridos);

    final resumenAsistencia = calcularAsistenciaAlumno(alumnoId);
    final usaPorcentaje =
        resumenAsistencia.totalComputables > 0 ||
        resumenAsistencia.justificadas > 0 ||
        alumno.asistenciasEnGradoActual == 0;
    final cumpleAsistencias = usaPorcentaje
        ? resumenAsistencia.porcentaje >= siguiente.porcentajeAsistenciaMinimo
        : alumno.asistenciasEnGradoActual >= siguiente.asistenciasMinimas;
    final cumpleTiempoMeses = mesesTranscurridos >= siguiente.mesesMinimos;

    final adeudoAlumnoCentavos = cargos
        .where(
          (c) =>
              c.alumnoId == alumno.id &&
              c.tipo == TipoCargo.mensualidad &&
              (c.estado == EstadoCargo.pendiente ||
                  c.estado == EstadoCargo.abonadoParcial),
        )
        .fold<int>(0, (suma, c) => suma + c.saldoCentavos);

    final cumplePagosAlCorriente = adeudoAlumnoCentavos == 0;
    final motivos = <String>[];

    if (!cumpleAsistencias) {
      if (usaPorcentaje) {
        motivos.add(
          'Asistencia insuficiente (${resumenAsistencia.porcentaje}%/${siguiente.porcentajeAsistenciaMinimo}% requerido para ${siguiente.codigo}).',
        );
      } else {
        final faltantes =
            siguiente.asistenciasMinimas - alumno.asistenciasEnGradoActual;
        motivos.add(
          'Faltan $faltantes asistencias (${alumno.asistenciasEnGradoActual}/${siguiente.asistenciasMinimas} requeridas para ${siguiente.codigo}).',
        );
      }
    }
    if (!cumpleTiempoMeses) {
      motivos.add(
        'Tiempo insuficiente en cinta actual ($mesesTranscurridos/${siguiente.mesesMinimos} meses requeridos).',
      );
    }
    if (!cumplePagosAlCorriente) {
      motivos.add(
        'Presenta adeudo de mensualidad por ${formatearMxn(adeudoAlumnoCentavos)}.',
      );
    }

    return DictamenElegibilidad(
      alumnoId: alumnoId,
      gradoActual: gradoActual,
      siguienteGrado: siguiente,
      elegible:
          cumpleAsistencias && cumpleTiempoMeses && cumplePagosAlCorriente,
      cumpleAsistencias: cumpleAsistencias,
      cumpleTiempoMeses: cumpleTiempoMeses,
      cumplePagosAlCorriente: cumplePagosAlCorriente,
      asistenciasActuales: usaPorcentaje
          ? resumenAsistencia.presentes
          : alumno.asistenciasEnGradoActual,
      asistenciasRequeridas: siguiente.asistenciasMinimas,
      porcentajeAsistenciaActual: resumenAsistencia.porcentaje,
      porcentajeAsistenciaRequerido: siguiente.porcentajeAsistenciaMinimo,
      presentes: resumenAsistencia.presentes,
      faltas: resumenAsistencia.faltas,
      justificadas: resumenAsistencia.justificadas,
      mesesTranscurridos: mesesTranscurridos,
      mesesRequeridos: siguiente.mesesMinimos,
      adeudoCentavos: adeudoAlumnoCentavos,
      motivos: motivos,
    );
  }

  ConvocatoriaExamen crearConvocatoriaExamen(ConvocatoriaExamen convocatoria) {
    final index =
        convocatoriasExamen.indexWhere((c) => c.id == convocatoria.id);
    if (index >= 0) {
      convocatoriasExamen[index] = convocatoria;
    } else {
      convocatoriasExamen.add(convocatoria);
    }
    _encolarOutbox(
      tipoOperacion: 'CREAR_CONVOCATORIA_EXAMEN',
      entidadId: convocatoria.id,
      payload: convocatoria.toJson(),
    );
    return convocatoria;
  }

  /// Edita los datos de un alumno ya registrado; si cambia su cinta sin examen,
  /// registra un ajuste manual en su historial (no cuenta como examen).
  Alumno editarAlumno({
    required String alumnoId,
    String? nombre,
    String? apellidos,
    String? fechaNacimientoIso,
    String? gradoActualId,
    String? horarioGrupo,
    String? tutorId,
    bool? activo,
    String? motivoBaja,
    String actorNombre = 'Administrador',
    String? fechaIsoOpcional,
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError('Solo el jefe general o recepción pueden editar atletas.');
    }
    final idx = alumnos.indexWhere((a) => a.id == alumnoId);
    if (idx < 0) throw ArgumentError('Alumno no encontrado.');
    final actual = alumnos[idx];
    if (actual.bloqueadoArco) {
      throw StateError('Este expediente está bloqueado por baja ARCO.');
    }
    final seDaDeBaja = activo == false && actual.activo;
    final seReactiva = activo == true && !actual.activo;
    if (seDaDeBaja && motivoBaja != null && motivoBaja.trim().isEmpty) {
      throw ArgumentError('Escribe el motivo de la baja.');
    }
    final nuevoGradoId = gradoActualId ?? actual.gradoActualId;
    if (nuevoGradoId != actual.gradoActualId) {
      obtenerGradoPorId(nuevoGradoId);
    }
    final hoy = fechaIsoOpcional ?? relojDoyang().toLocal().toIso8601String();
    final actualizado = actual.copyWith(
      nombre: nombre?.trim(),
      apellidos: apellidos?.trim(),
      fechaNacimientoIso: fechaNacimientoIso?.trim(),
      gradoActualId: nuevoGradoId,
      fechaUltimoGradoIso: nuevoGradoId != actual.gradoActualId
          ? hoy.substring(0, 10)
          : actual.fechaUltimoGradoIso,
      horarioGrupo: horarioGrupo?.trim(),
      tutorId: tutorId?.trim(),
      activo: activo,
      motivoBajaOpcional: activo == false ? motivoBaja?.trim() : null,
      fechaBajaIsoOpcional: seDaDeBaja ? hoy.substring(0, 10) : null,
      limpiarBaja: seReactiva,
    );
    alumnos[idx] = actualizado;
    if (seDaDeBaja || seReactiva) {
      _registrarBitacora(
        actorUsuarioId: actorNombre,
        rolActor: rolActor,
        accion: seDaDeBaja ? 'BAJA_ALUMNO' : 'REACTIVAR_ALUMNO',
        entidad: 'alumnos',
        registroId: actual.id,
        detalle: seDaDeBaja
            ? (motivoBaja?.trim() ?? 'Sin motivo')
            : 'Regresa después de su baja del ${actual.fechaBajaIsoOpcional ?? 'día sin registrar'}',
      );
    }
    if (horarioGrupo != null) {
      final textoGrupo = horarioGrupo.trim();
      final textoLower = textoGrupo.toLowerCase();
      final grupoDestino = gruposAcademia.where((g) {
        if (!g.activo || textoGrupo.isEmpty) return false;
        final n = g.nombre.trim().toLowerCase();
        return textoLower == n || textoLower.startsWith('$n ·');
      }).firstOrNull;
      for (final g in gruposAcademia.toList()) {
        final esta = g.alumnosIds.contains(actualizado.id);
        final debeEstar = grupoDestino != null && g.id == grupoDestino.id;
        if (esta != debeEstar) {
          actualizarAlumnoEnGrupo(
            grupoId: g.id,
            alumnoId: actualizado.id,
            asignar: debeEstar,
            rolActor: rolActor,
          );
        }
      }
    }
    if (nuevoGradoId != actual.gradoActualId) {
      historialGrados.add(
        RegistroHistorialGrado(
          id: _siguienteId('hist'),
          alumnoId: actualizado.id,
          gradoId: nuevoGradoId,
          obtenidoEnIso: hoy,
          sinodal: 'Ajuste manual',
          esAjusteManual: true,
          ajustadoPorOpcional: actorNombre,
        ),
      );
    }
    _encolarOutbox(
      tipoOperacion: 'ACTUALIZAR_ALUMNO',
      entidadId: actualizado.id,
      payload: _conCampos(actual.toJson(), actualizado.toJson()),
    );
    return actualizado;
  }

  /// Fija lo que paga este alumno en cada concepto: `null` es el precio de
  /// todos y 0 es beca completa. Con [ajustarSinPagar], los cobros que ya tenía
  /// y no ha pagado quedan con su nuevo monto.
  Alumno guardarCuotasAlumno({
    required String alumnoId,
    required int? mensualidadCentavos,
    required int? examenCentavos,
    required int? torneoCentavos,
    bool ajustarSinPagar = false,
    String actorNombre = 'Administrador',
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno) {
      throw StateError('Solo el dueño puede cambiar becas y cuotas.');
    }
    final idx = alumnos.indexWhere((a) => a.id == alumnoId);
    if (idx < 0) throw ArgumentError('Alumno no encontrado.');
    final actual = alumnos[idx];
    if (actual.bloqueadoArco) {
      throw StateError('Este expediente está bloqueado por baja ARCO.');
    }
    final nuevo = actual.copyWith(
      cuotaMensualCentavosOpcional: mensualidadCentavos,
      limpiarCuotaMensual: mensualidadCentavos == null,
      cuotaExamenCentavosOpcional: examenCentavos,
      limpiarCuotaExamen: examenCentavos == null,
      cuotaTorneoCentavosOpcional: torneoCentavos,
      limpiarCuotaTorneo: torneoCentavos == null,
    );
    final ajustables =
        ajustarSinPagar ? cobrosPorAjustar(nuevo) : const <CargoCuenta>[];
    final cambia = actual.cuotaMensualCentavosOpcional != mensualidadCentavos ||
        actual.cuotaExamenCentavosOpcional != examenCentavos ||
        actual.cuotaTorneoCentavosOpcional != torneoCentavos;
    if (!cambia && ajustables.isEmpty) return actual;

    alumnos[idx] = nuevo;
    String ver(int? c) =>
        c == null ? 'normal' : (c == 0 ? 'becado' : formatearMxn(c));
    _registrarBitacora(
      actorUsuarioId: actorNombre,
      rolActor: rolActor,
      accion: 'CAMBIAR_CUOTA_ALUMNO',
      entidad: 'alumnos',
      registroId: nuevo.id,
      detalle: 'Mensualidad: ${ver(mensualidadCentavos)}. '
          'Examen: ${ver(examenCentavos)}. Torneo: ${ver(torneoCentavos)}.'
          '${ajustables.isEmpty ? '' : ' Cobros sin pagar ajustados: ${ajustables.length}.'}',
    );
    if (cambia) {
      _encolarOutbox(
        tipoOperacion: 'ACTUALIZAR_ALUMNO',
        entidadId: nuevo.id,
        payload: _conCampos(actual.toJson(), nuevo.toJson()),
      );
    }
    for (final c in ajustables) {
      final cuota = _cuotaEspecialDe(nuevo, c.tipo)!;
      if (c.tipo == TipoCargo.mensualidad && cuota == 0) {
        anularCargo(
          cargoId: c.id,
          motivo: 'Alumno becado',
          rolActor: rolActor,
          actorUsuarioId: actorNombre,
        );
        continue;
      }
      final total = cuota + c.recargoCentavos;
      registrarCargo(
        c.copyWith(
          concepto: _conceptoConCuota(c.concepto, cuota),
          subtotalCentavos: cuota,
          descuentoCentavos: 0,
          totalCentavos: total,
          saldoCentavos: total,
          estado: total == 0 ? EstadoCargo.pagado : EstadoCargo.pendiente,
        ),
      );
    }
    // Quien ya aprobó y solo debía el examen sube de cinta.
    if (ajustables.any((c) => c.tipo == TipoCargo.examenGrado)) {
      promoverPendientesPagados(fechaIso: ahoraIso());
    }
    return nuevo;
  }

  /// Cobros sin ningún pago cuyo monto no es el que [alumno] tiene acordado.
  List<CargoCuenta> cobrosPorAjustar(Alumno alumno) => cargos.where((c) {
        final cuota = _cuotaEspecialDe(alumno, c.tipo);
        return cuota != null &&
            c.alumnoId == alumno.id &&
            c.estado == EstadoCargo.pendiente &&
            c.pagadoCentavos == 0 &&
            c.saldoCentavos > 0 &&
            c.totalCentavos - c.recargoCentavos != cuota;
      }).toList();

  static int? _cuotaEspecialDe(Alumno a, TipoCargo tipo) => switch (tipo) {
        TipoCargo.mensualidad => a.cuotaMensualCentavosOpcional,
        TipoCargo.examenGrado => a.cuotaExamenCentavosOpcional,
        TipoCargo.torneo => a.cuotaTorneoCentavosOpcional,
        _ => null,
      };

  static String _conceptoConCuota(String concepto, int? cuota) {
    final base = concepto.replaceFirst(
      RegExp(r' \((Desc\. hermano [^)]*|Becado)\)$'),
      '',
    );
    return cuota == 0 ? '$base (Becado)' : base;
  }

  /// Crea un examen nuevo, tomando los grupos activos como grupos de examen iniciales.
  ConvocatoriaExamen crearExamen({
    required String titulo,
    required String fechaIso,
    required String sinodal,
    List<SeccionExamen>? rubrosActivos,
    double calificacionMinima = 7.0,
  }) {
    final datos = _validarDatosExamen(titulo, fechaIso, sinodal);
    // Dos grupos de clase con el mismo nombre daban un "Grupo 1" repetido y vacío.
    final nombresVistos = <String>{};
    final gruposIniciales = gruposAcademia
        .where((g) => g.activo && nombresVistos.add(g.nombre.trim().toLowerCase()))
        .map(
          (g) => GrupoExamen(
            id: _siguienteId('gex'),
            nombre: g.nombre,
            instructoresIds: g.instructoresIds,
          ),
        )
        .toList();
    return crearConvocatoriaExamen(
      ConvocatoriaExamen(
        id: _siguienteId('conv'),
        academiaId: academia.id,
        titulo: datos.titulo,
        fechaIso: datos.fechaIso,
        sinodal: datos.sinodal,
        gruposExamen: gruposIniciales,
        rubrosActivos: rubrosActivos,
        calificacionMinima: calificacionMinima,
      ),
    );
  }

  /// Actualiza los rubros que se califican y la mínima aprobatoria de un examen.
  ConvocatoriaExamen actualizarRubrosExamen({
    required String convocatoriaId,
    required List<SeccionExamen> rubrosActivos,
    double? calificacionMinima,
  }) {
    if (rubrosActivos.isEmpty) {
      throw ArgumentError('Debes dejar al menos un rubro encendido.');
    }
    _exigirExamenAbierto(convocatoriaId);
    final idx = _indiceConvocatoria(convocatoriaId);
    final conv = convocatoriasExamen[idx];
    final min = calificacionMinima ?? conv.calificacionMinima;
    if (min < 0 || min > 10) {
      throw ArgumentError('La calificación mínima debe estar entre 0 y 10.');
    }
    final actualizada = conv.copyWith(
      rubrosActivos: rubrosActivos,
      calificacionMinima: min,
    );
    convocatoriasExamen[idx] = actualizada;
    if (calificacionMinima != null && min != conv.calificacionMinima) {
      for (var i = 0; i < inscripcionesExamen.length; i++) {
        final insc = inscripcionesExamen[i];
        if (insc.convocatoriaId != convocatoriaId) continue;
        if (_bloqueDeInscripcion(insc)?.firmado ?? false) continue;
        final ev = insc.evaluacionOpcional;
        if (ev == null) continue;
        inscripcionesExamen[i] = insc.copyWith(
          evaluacionOpcional: ev.copyWith(calificacionMinima: min),
        );
      }
    }
    _encolarOutbox(
      tipoOperacion: 'CREAR_CONVOCATORIA_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(conv.toJson(), actualizada.toJson()),
    );
    return actualizada;
  }

  /// Enciende o apaga "Usar grupos como bloques". Solo guarda la preferencia:
  /// quien acomoda los bloques es la pantalla de recepción.
  ConvocatoriaExamen cambiarGruposComoBloques({
    required String convocatoriaId,
    required bool activo,
  }) {
    _exigirExamenAbierto(convocatoriaId);
    final idx = _indiceConvocatoria(convocatoriaId);
    final conv = convocatoriasExamen[idx];
    final actualizada = conv.copyWith(gruposComoBloques: activo);
    convocatoriasExamen[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'CREAR_CONVOCATORIA_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(conv.toJson(), actualizada.toJson()),
    );
    return actualizada;
  }

  /// Crea o renombra un grupo de examen dentro de una convocatoria (independiente del grupo de clase).
  GrupoExamen guardarGrupoExamen({
    required String convocatoriaId,
    String? grupoExamenId,
    required String nombre,
    List<String> instructoresIds = const <String>[],
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError('Solo el jefe general puede administrar grupos de examen.');
    }
    final idx = convocatoriasExamen.indexWhere((c) => c.id == convocatoriaId);
    if (idx < 0) throw ArgumentError('Convocatoria no encontrada.');
    final conv = convocatoriasExamen[idx];
    final idReal = grupoExamenId ?? _siguienteId('gex');
    final nuevo = GrupoExamen(
      id: idReal,
      nombre: nombre.trim(),
      instructoresIds: instructoresIds,
    );
    final lista = List<GrupoExamen>.from(conv.gruposExamen);
    final gIdx = lista.indexWhere((g) => g.id == idReal);
    if (gIdx >= 0) {
      lista[gIdx] = nuevo;
    } else {
      lista.add(nuevo);
    }
    final actualizada = conv.copyWith(gruposExamen: lista);
    convocatoriasExamen[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'CREAR_CONVOCATORIA_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(conv.toJson(), actualizada.toJson()),
    );
    return nuevo;
  }

  /// Elimina un grupo de examen sin tocar las calificaciones ni el grupo de clase de los alumnos.
  void eliminarGrupoExamen({
    required String convocatoriaId,
    required String grupoExamenId,
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError('Solo el jefe general puede eliminar grupos de examen.');
    }
    final idx = convocatoriasExamen.indexWhere((c) => c.id == convocatoriaId);
    if (idx < 0) throw ArgumentError('Convocatoria no encontrada.');
    final conv = convocatoriasExamen[idx];
    final lista =
        conv.gruposExamen.where((g) => g.id != grupoExamenId).toList();
    final actualizada = conv.copyWith(gruposExamen: lista);
    convocatoriasExamen[idx] = actualizada;
    for (var i = 0; i < inscripcionesExamen.length; i++) {
      final ins = inscripcionesExamen[i];
      if (ins.convocatoriaId == convocatoriaId &&
          ins.grupoExamenIdOpcional == grupoExamenId) {
        inscripcionesExamen[i] = ins.copyWith(limpiarGrupoExamen: true);
      }
    }
    _encolarOutbox(
      tipoOperacion: 'CREAR_CONVOCATORIA_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(conv.toJson(), actualizada.toJson()),
    );
  }

  /// Mueve uno o varios alumnos a otro grupo de examen conservando sus calificaciones
  /// y sin modificar su grupo de clase.
  void moverInscripcionesAGrupoExamen({
    required String convocatoriaId,
    required List<String> inscripcionIds,
    required String? grupoExamenId,
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError('Solo el jefe general puede mover alumnos entre grupos de examen.');
    }
    final ids = inscripcionIds.toSet();
    for (var i = 0; i < inscripcionesExamen.length; i++) {
      final ins = inscripcionesExamen[i];
      if (ins.convocatoriaId == convocatoriaId && ids.contains(ins.id)) {
        final movida = grupoExamenId == null
            ? ins.copyWith(limpiarGrupoExamen: true)
            : ins.copyWith(grupoExamenIdOpcional: grupoExamenId);
        inscripcionesExamen[i] = movida;
        _encolarOutbox(
          tipoOperacion: 'ACTUALIZAR_INSCRIPCION_EXAMEN',
          entidadId: movida.id,
          payload: _conCampos(ins.toJson(), movida.toJson()),
        );
      }
    }
  }

  /// El examen que toca: el más próximo desde [hoyIso]; si ya no hay, el último
  /// que se hizo.
  ConvocatoriaExamen? examenVigente(String hoyIso) {
    if (convocatoriasExamen.isEmpty) return null;
    final enOrden = List<ConvocatoriaExamen>.of(convocatoriasExamen)
      ..sort((a, b) => a.fechaIso.compareTo(b.fechaIso));
    for (final c in enOrden) {
      if (c.cerrada || c.fechaIso.compareTo(hoyIso) < 0) continue;
      // Con dos el mismo día, al terminar de firmar uno sigue el otro.
      bool terminado(ConvocatoriaExamen e) =>
          e.bloques.isNotEmpty && e.bloques.every((b) => b.firmado);
      if (!terminado(c)) return c;
      return enOrden
              .where((o) => o.fechaIso == c.fechaIso && !o.cerrada && !terminado(o))
              .firstOrNull ??
          c;
    }
    return enOrden.last;
  }

  static ({String titulo, String fechaIso, String sinodal}) _validarDatosExamen(
    String titulo,
    String fechaIso,
    String sinodal,
  ) {
    if (titulo.trim().isEmpty || sinodal.trim().isEmpty) {
      throw ArgumentError('Escribe el nombre del examen y del sinodal.');
    }
    final dia = diaDeTexto(fechaIso);
    if (dia == null) {
      throw ArgumentError('Escribe la fecha así: 20/03/2027 (día/mes/año).');
    }
    return (titulo: titulo.trim(), fechaIso: dia, sinodal: sinodal.trim());
  }

  /// Inscribe a un alumno a una [ConvocatoriaExamen] generando el cargo por
  /// derecho a examen del grado aspirado.
  InscripcionExamen inscribirAlumnoExamen({
    required String convocatoriaId,
    required String alumnoId,
    required bool consentimientoTutorAceptado,
    bool excepcionAutorizada = false,
    String? motivoExcepcionOpcional,
    DateTime? fechaReferencia,
    String actorUsuarioId = 'dueno-1',
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (!consentimientoTutorAceptado) {
      throw ViolacionPrivacidadException(
        'Se requiere autorización del padre o tutor para inscribir al alumno al examen de grado.',
      );
    }
    final convocatoria = convocatoriasExamen.firstWhere(
      (c) => c.id == convocatoriaId,
      orElse: () => throw ArgumentError(
        'Convocatoria de examen no encontrada: $convocatoriaId',
      ),
    );
    if (convocatoria.cerrada) {
      throw StateError('La convocatoria ${convocatoria.titulo} ya está cerrada.');
    }

    final alumno = obtenerAlumnoPorId(alumnoId);
    if (!alumno.activo || alumno.bloqueadoArco) {
      throw StateError('El alumno está inactivo o bloqueado por ARCO.');
    }
    if (inscripcionesExamen.any(
      (i) => i.convocatoriaId == convocatoriaId && i.alumnoId == alumnoId,
    )) {
      throw StateError(
        'El alumno $alumnoId ya está inscrito en la convocatoria $convocatoriaId.',
      );
    }

    final dictamen = fechaReferencia == null
        ? elegibilidadPara(convocatoria, alumnoId)
        : evaluarElegibilidadExamen(alumnoId, fechaReferencia: fechaReferencia);
    final siguienteGrado = dictamen.siguienteGrado;
    if (siguienteGrado == null) {
      throw StateError('El alumno no tiene un siguiente grado disponible.');
    }
    if (!dictamen.elegible && !excepcionAutorizada) {
      throw StateError(
        'El alumno no es elegible para examen: ${dictamen.motivos.join(" ")}',
      );
    }
    if (excepcionAutorizada) {
      if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.instructor) {
        throw StateError(
          'Solo el rol Dueño o Instructor puede autorizar una excepción de elegibilidad para examen.',
        );
      }
    }
    final motivoEfectivo = !excepcionAutorizada
        ? null
        : ((motivoExcepcionOpcional == null ||
                motivoExcepcionOpcional.trim().isEmpty)
            ? 'Aceptado con excepción'
            : motivoExcepcionOpcional.trim());

    final inscripcionId = _siguienteId('insc-ex');
    final cargo = _cargoDeExamen(
      cargoId: _siguienteId('cargo'),
      inscripcionId: inscripcionId,
      alumno: alumno,
      convocatoria: convocatoria,
      grado: siguienteGrado,
    );
    cargos.add(cargo);

    final inscripcion = InscripcionExamen(
      id: inscripcionId,
      convocatoriaId: convocatoriaId,
      alumnoId: alumnoId,
      gradoActualId: alumno.gradoActualId,
      gradoAspiradoId: siguienteGrado.id,
      cargoId: cargo.id,
      excepcionAutorizada: excepcionAutorizada,
      motivoExcepcionOpcional: motivoEfectivo,
      consentimientoTutorAceptado: consentimientoTutorAceptado,
    );
    inscripcionesExamen.add(inscripcion);

    if (excepcionAutorizada) {
      _registrarBitacora(
        actorUsuarioId: actorUsuarioId,
        rolActor: rolActor,
        accion: 'EXCEPCION_ELEGIBILIDAD_EXAMEN',
        entidad: 'inscripciones_examen',
        registroId: inscripcion.id,
        detalle:
            'Excepción autorizada para alumno $alumnoId en convocatoria $convocatoriaId: $motivoEfectivo',
      );
    }

    _encolarOutbox(
      tipoOperacion: 'INSCRIBIR_ALUMNO_EXAMEN',
      entidadId: inscripcion.id,
      payload: <String, dynamic>{...inscripcion.toJson(), 'cargo': cargo.toJson()},
    );
    return inscripcion;
  }

  /// Devuelve el precio configurado de examen para el [gradoId] que recibe el
  /// alumno (si hay precio único activo en la academia, usa ese; si no, el del grado).
  int precioExamenParaGrado(String gradoId) {
    final unico = academia.precioUnicoExamenCentavosOpcional;
    if (unico != null && unico >= 0) return unico;
    return obtenerGradoPorId(gradoId).costoExamenCentavos;
  }

  /// Lo que paga [alumno] por el examen a [gradoId], con su beca o cuota.
  int precioExamenDe(Alumno alumno, String gradoId) =>
      alumno.cuotaExamenCentavosOpcional ?? precioExamenParaGrado(gradoId);

  int precioTorneoDe(Alumno alumno, Torneo torneo) =>
      alumno.cuotaTorneoCentavosOpcional ?? torneo.cuotaCentavos;

  /// Quita la inscripción a examen (ej. al deshacer una aceptación con excepción)
  /// siempre que el alumno no tenga evaluación registrada ni cobro pagado.
  void deshacerInscripcionExamen({
    required String inscripcionId,
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno &&
        rolActor != RolUsuario.instructor &&
        rolActor != RolUsuario.recepcion) {
      throw StateError('No tienes permiso para deshacer esta inscripción.');
    }
    final idx = inscripcionesExamen.indexWhere((i) => i.id == inscripcionId);
    if (idx < 0) return;
    final insc = inscripcionesExamen[idx];
    if (insc.evaluacionOpcional != null) {
      throw StateError('El alumno ya tiene calificación registrada.');
    }
    cargos.removeWhere((c) => c.id == insc.cargoId && c.saldoCentavos == c.totalCentavos);
    inscripcionesExamen.removeAt(idx);
    _encolarOutbox(
      tipoOperacion: 'DESHACER_INSCRIPCION_EXAMEN',
      entidadId: inscripcionId,
      payload: <String, dynamic>{'inscripcionId': inscripcionId},
    );
  }

  /// Registra la evaluación técnica de un alumno en examen. Si [evaluacion.aprobado]
  /// es `true`, promueve automáticamente al alumno a su nuevo grado, reinicia
  /// su contador de asistencias a 0 y agrega el registro a [historialGrados].
  InscripcionExamen registrarEvaluacionExamen({
    required String inscripcionExamenId,
    required EvaluacionExamen evaluacion,
    bool exigirPagoDerechoExamen = true,
  }) {
    final idxInsc =
        inscripcionesExamen.indexWhere((i) => i.id == inscripcionExamenId);
    if (idxInsc < 0) {
      throw ArgumentError(
        'Inscripción a examen no encontrada: $inscripcionExamenId',
      );
    }
    final inscripcion = inscripcionesExamen[idxInsc];
    _exigirExamenAbierto(inscripcion.convocatoriaId);
    final bloque = _bloqueDeInscripcion(inscripcion);
    if (bloque != null && bloque.firmado) {
      throw StateError(
        'El bloque ${bloque.numero} ya está firmado: sus calificaciones no cambian.',
      );
    }
    if (yaSubioConExamen(inscripcion)) {
      throw StateError('Este alumno ya subió de grado con este examen.');
    }
    evaluacion = evaluacion.copyWith(
      calificacionMinima: _minimaDe(inscripcion.convocatoriaId),
    );
    final alumno = obtenerAlumnoPorId(inscripcion.alumnoId);
    if (!alumno.activo || alumno.bloqueadoArco) {
      throw StateError('El alumno está inactivo o bloqueado por ARCO.');
    }
    final cargo = cargos.firstWhere(
      (c) => c.id == inscripcion.cargoId,
      orElse: () =>
          throw StateError('Cargo de examen no encontrado: ${inscripcion.cargoId}'),
    );

    if (exigirPagoDerechoExamen && cargo.estado != EstadoCargo.pagado) {
      throw StateError(
        'No se puede evaluar ni promover al alumno mientras el derecho a examen tenga saldo pendiente.',
      );
    }

    final actualizada = inscripcion.copyWith(evaluacionOpcional: evaluacion);
    inscripcionesExamen[idxInsc] = actualizada;

    final conv = convocatoriasExamen.where((c) => c.id == inscripcion.convocatoriaId).firstOrNull;
    final rubros = conv?.rubrosActivos ?? SeccionExamen.values;
    if (evaluacion.aprobadoPara(rubros)) {
      _promoverPorExamen(actualizada, evaluacion.evaluadoEnIso);
    }

    _encolarOutbox(
      tipoOperacion: 'EVALUAR_EXAMEN_GRADO',
      entidadId: actualizada.id,
      payload: actualizada.toJson(),
      fechaIso: evaluacion.evaluadoEnIso,
    );
    return actualizada;
  }

  /// Ya tiene la cinta de este examen en su historial.
  bool yaSubioConExamen(InscripcionExamen insc) => historialGrados.any((h) =>
      h.alumnoId == insc.alumnoId &&
      h.gradoId == insc.gradoAspiradoId &&
      h.convocatoriaIdOpcional == insc.convocatoriaId);

  /// Puede subir: sigue en la academia, no ha subido con este examen y conserva
  /// el grado con el que se inscribió (nunca se le baja a uno anterior).
  bool _puedeSubir(InscripcionExamen insc) {
    final alumno = alumnos.where((a) => a.id == insc.alumnoId);
    return alumno.isNotEmpty &&
        alumno.first.activo &&
        !alumno.first.bloqueadoArco &&
        alumno.first.gradoActualId == insc.gradoActualId &&
        !yaSubioConExamen(insc);
  }

  double _minimaDe(String convocatoriaId) =>
      convocatoriasExamen[_indiceConvocatoria(convocatoriaId)].calificacionMinima;

  void _exigirExamenAbierto(String convocatoriaId) {
    final convocatoria = convocatoriasExamen[_indiceConvocatoria(convocatoriaId)];
    if (convocatoria.cerrada) {
      throw StateError('El examen ${convocatoria.titulo} ya está cerrado.');
    }
  }

  /// Día local de un momento. Las horas viajan en UTC: a las 6:30 de la tarde en
  /// México ya es el día siguiente en UTC, pero el examen fue hoy.
  static String _diaLocal(String iso) {
    final limpio = iso.trim();
    if (limpio.length <= 10) return limpio;
    final fecha = DateTime.tryParse(limpio);
    if (fecha == null) return limpio.substring(0, 10);
    final local = fecha.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }

  /// Sube al alumno al grado al que aspiraba y deja el registro en su historial.
  /// Devuelve `false` si no le toca subir (ver [_puedeSubir]).
  bool _promoverPorExamen(InscripcionExamen inscripcion, String evaluadoEnIso) {
    if (!_puedeSubir(inscripcion)) return false;
    final idxAlumno = alumnos.indexWhere((a) => a.id == inscripcion.alumnoId);
    final alumnoActual = alumnos[idxAlumno];
    final fechaAscensoIso = _diaLocal(evaluadoEnIso);

    alumnos[idxAlumno] = alumnoActual.copyWith(
      gradoActualId: inscripcion.gradoAspiradoId,
      fechaUltimoGradoIso: fechaAscensoIso,
      asistenciasEnGradoActual: 0,
    );

    final convocatoria = convocatoriasExamen.firstWhere(
      (c) => c.id == inscripcion.convocatoriaId,
      orElse: () => ConvocatoriaExamen(
        id: inscripcion.convocatoriaId,
        academiaId: academia.id,
        titulo: 'Examen de Grado',
        fechaIso: fechaAscensoIso,
        sinodal: 'Sinodal Oficial',
      ),
    );

    historialGrados.add(
      RegistroHistorialGrado(
        id: _siguienteId('hist-grado'),
        alumnoId: alumnoActual.id,
        gradoId: inscripcion.gradoAspiradoId,
        obtenidoEnIso: fechaAscensoIso,
        sinodal: convocatoria.sinodal,
        convocatoriaIdOpcional: convocatoria.id,
      ),
    );
    return true;
  }

  // ===========================================================================
  // M4b · DÍA DEL EXAMEN (bloques, números, calificar por fila y firmar)
  // ===========================================================================

  int _indiceConvocatoria(String convocatoriaId) {
    final idx = convocatoriasExamen.indexWhere((c) => c.id == convocatoriaId);
    if (idx < 0) {
      throw ArgumentError('Convocatoria de examen no encontrada: $convocatoriaId');
    }
    return idx;
  }

  int _indiceInscripcionExamen(String inscripcionExamenId) {
    final idx =
        inscripcionesExamen.indexWhere((i) => i.id == inscripcionExamenId);
    if (idx < 0) {
      throw ArgumentError(
        'Inscripción a examen no encontrada: $inscripcionExamenId',
      );
    }
    return idx;
  }

  /// Inscritos de una convocatoria en el orden del día: cinta y luego edad.
  List<InscripcionExamen> inscritosOrdenadosParaExamen(String convocatoriaId) {
    return ordenarParaDiaExamen(
      inscripcionesExamen.where((i) => i.convocatoriaId == convocatoriaId).toList(),
      alumnos: alumnos,
      grados: grados,
    );
  }

  /// Guarda los bloques del día (horarios y modo de calificación) y la
  /// calificación mínima. No se puede quitar un bloque que ya tiene alumnos.
  ConvocatoriaExamen organizarBloquesExamen({
    required String convocatoriaId,
    required List<BloqueExamen> bloques,
    double? calificacionMinima,
  }) {
    final idx = _indiceConvocatoria(convocatoriaId);
    final convocatoria = convocatoriasExamen[idx];
    if (convocatoria.cerrada) {
      throw StateError('La convocatoria ${convocatoria.titulo} ya está cerrada.');
    }
    if (calificacionMinima != null &&
        !(calificacionMinima >= 0 && calificacionMinima <= 10)) {
      throw ArgumentError('La calificación mínima debe estar entre 0 y 10.');
    }
    if (calificacionMinima != null &&
        calificacionMinima != convocatoria.calificacionMinima &&
        convocatoria.bloques.any((b) => b.firmado)) {
      throw StateError(
        'Ya hay un bloque firmado: la mínima para aprobar es la misma para todos.',
      );
    }
    final numeros = bloques.map((b) => b.numero).toList();
    if (numeros.toSet().length != numeros.length) {
      throw ArgumentError('Hay dos bloques con el mismo número.');
    }
    for (final anterior in convocatoria.bloques) {
      final sigue = bloques.any((b) => b.numero == anterior.numero);
      final tieneAlumnos = inscripcionesExamen.any(
        (i) => i.convocatoriaId == convocatoriaId && i.bloqueOpcional == anterior.numero,
      );
      if (!sigue && tieneAlumnos) {
        throw StateError(
          'El bloque ${anterior.numero} tiene alumnos; muévelos antes de quitarlo.',
        );
      }
      if (anterior.firmado) {
        final nuevo = bloques.firstWhere(
          (b) => b.numero == anterior.numero,
          orElse: () => anterior,
        );
        if (!nuevo.firmado) {
          throw StateError('El bloque ${anterior.numero} ya está firmado y no se puede reabrir.');
        }
      }
    }
    // Un bloque firmado queda tal como se firmó.
    final ordenados = bloques.map((b) {
      final anterior = convocatoria.bloque(b.numero);
      return anterior != null && anterior.firmado ? anterior : b;
    }).toList()
      ..sort((a, b) => a.numero.compareTo(b.numero));
    final actualizada = convocatoria.copyWith(
      bloques: ordenados,
      calificacionMinima: calificacionMinima,
    );
    convocatoriasExamen[idx] = actualizada;
    // La mínima nueva aplica a todo lo que aún no se firma.
    for (var i = 0; i < inscripcionesExamen.length; i++) {
      final insc = inscripcionesExamen[i];
      final ev = insc.evaluacionOpcional;
      if (insc.convocatoriaId != convocatoriaId || ev == null) continue;
      if (_bloqueDeInscripcion(insc)?.firmado ?? false) continue;
      inscripcionesExamen[i] = insc.copyWith(
        evaluacionOpcional:
            ev.copyWith(calificacionMinima: actualizada.calificacionMinima),
      );
    }
    _encolarOutbox(
      tipoOperacion: 'ORGANIZAR_BLOQUES_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(convocatoria.toJson(), actualizada.toJson()),
    );
    return actualizada;
  }

  /// Cambia el título, el día o el sinodal de un examen. Con un bloque firmado
  /// ya no se puede: son los datos con los que se firmó.
  ConvocatoriaExamen cambiarDatosExamen({
    required String convocatoriaId,
    required String titulo,
    required String fechaIso,
    required String sinodal,
  }) {
    final idx = _indiceConvocatoria(convocatoriaId);
    final convocatoria = convocatoriasExamen[idx];
    if (convocatoria.cerrada || convocatoria.bloques.any((b) => b.firmado)) {
      throw StateError('Ese examen ya tiene bloques firmados; sus datos no cambian.');
    }
    final datos = _validarDatosExamen(titulo, fechaIso, sinodal);
    final actualizada = convocatoria.copyWith(
      titulo: datos.titulo,
      fechaIso: datos.fechaIso,
      sinodal: datos.sinodal,
    );
    convocatoriasExamen[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'CAMBIAR_DATOS_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(convocatoria.toJson(), actualizada.toJson()),
    );
    return actualizada;
  }

  /// Pone a los alumnos en un bloque, en el orden dado, y les da su número
  /// (bloque 2 → 201, 202…). Para reordenar, vuelve a llamarla con el nuevo
  /// orden; quien ya no venga en la lista queda sin bloque ni número.
  ///
  /// Una vez impresas las pegatinas los números ya no cambian: solo se pueden
  /// sumar alumnos nuevos, que reciben los números que siguen.
  List<InscripcionExamen> asignarBloqueExamen({
    required String convocatoriaId,
    required int bloque,
    required List<String> inscripcionIdsEnOrden,
  }) {
    final convocatoria = convocatoriasExamen[_indiceConvocatoria(convocatoriaId)];
    _exigirExamenAbierto(convocatoriaId);
    final bloqueDatos = convocatoria.bloque(bloque);
    if (bloqueDatos == null) {
      throw ArgumentError('El bloque $bloque no existe en este examen.');
    }
    if (bloqueDatos.firmado) {
      throw StateError('El bloque $bloque ya está firmado.');
    }
    final antes = inscripcionesExamen
        .where((i) => i.convocatoriaId == convocatoriaId && i.bloqueOpcional == bloque)
        .toList();
    for (final id in inscripcionIdsEnOrden) {
      final insc = inscripcionesExamen[_indiceInscripcionExamen(id)];
      if (insc.convocatoriaId != convocatoriaId) {
        throw ArgumentError('${insc.id} no pertenece a este examen.');
      }
      final origen = insc.bloqueOpcional;
      if (origen != null && origen != bloque) {
        if (convocatoria.bloque(origen)?.firmado ?? false) {
          throw StateError(
            'El bloque $origen ya está firmado: sus alumnos no se pueden mover.',
          );
        }
      }
    }
    final Map<String, int> numeros;
    if (convocatoria.numerosFijos) {
      final faltaAlguno =
          antes.any((i) => !inscripcionIdsEnOrden.contains(i.id));
      final nuevos = inscripcionIdsEnOrden
          .where((id) => antes.every((i) => i.id != id))
          .toList();
      final yaNumerado = nuevos.any(
        (id) => inscripcionesExamen[_indiceInscripcionExamen(id)].numeroOpcional != null,
      );
      if (faltaAlguno || yaNumerado || nuevos.isEmpty) {
        throw StateError(
          'Las pegatinas ya se imprimieron: los números de este examen ya no cambian.',
        );
      }
      if (nuevos.toSet().length != nuevos.length) {
        throw ArgumentError('Un alumno aparece dos veces en el mismo bloque.');
      }
      var siguiente = antes.fold<int>(
        bloque * 100,
        (m, i) => (i.numeroOpcional ?? 0) > m ? i.numeroOpcional! : m,
      );
      if (siguiente + nuevos.length > bloque * 100 + 99) {
        throw ArgumentError(
          'Un bloque admite hasta 99 alumnos; divide el grupo en más bloques.',
        );
      }
      numeros = <String, int>{for (final id in nuevos) id: ++siguiente};
    } else {
      numeros = numerarBloqueExamen(bloque, inscripcionIdsEnOrden);
      for (final i in antes) {
        if (numeros.containsKey(i.id)) continue;
        inscripcionesExamen[_indiceInscripcionExamen(i.id)] = i.sinBloque();
      }
    }
    final resultado = <InscripcionExamen>[];
    for (final entry in numeros.entries) {
      final idx = _indiceInscripcionExamen(entry.key);
      final actualizada = inscripcionesExamen[idx].copyWith(bloqueOpcional: bloque, numeroOpcional: entry.value);
      inscripcionesExamen[idx] = actualizada;
      resultado.add(actualizada);
    }
    _encolarOutbox(
      tipoOperacion: 'NUMERAR_BLOQUE_EXAMEN',
      entidadId: '$convocatoriaId:$bloque',
      payload: <String, dynamic>{
        'convocatoriaId': convocatoriaId,
        'bloque': bloque,
        'numeros': numeros,
      },
    );
    return resultado;
  }

  /// Fija los números al imprimir las pegatinas. Si alguien falta el día del
  /// examen, su número se salta; nadie más cambia de número.
  ConvocatoriaExamen fijarNumerosExamen(String convocatoriaId) {
    final idx = _indiceConvocatoria(convocatoriaId);
    final inscritos =
        inscripcionesExamen.where((i) => i.convocatoriaId == convocatoriaId);
    if (inscritos.isEmpty) {
      throw StateError('Todavía no hay alumnos inscritos a este examen.');
    }
    final sinNumero = inscritos.where((i) => i.numeroOpcional == null);
    if (sinNumero.isNotEmpty) {
      throw StateError(
        'Faltan ${sinNumero.length} alumnos por acomodar en un bloque antes de imprimir.',
      );
    }
    final actualizada = convocatoriasExamen[idx].copyWith(numerosFijos: true);
    convocatoriasExamen[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'FIJAR_NUMEROS_EXAMEN',
      entidadId: convocatoriaId,
      payload: <String, dynamic>{'convocatoriaId': convocatoriaId},
    );
    return actualizada;
  }

  /// Marca en la invitación de cada alumno la fecha en que se envió.
  List<InscripcionExamen> marcarInvitacionesExamenEnviadas({
    required List<String> inscripcionIds,
    required String enviadasEnIso,
  }) {
    final resultado = <InscripcionExamen>[];
    for (final id in inscripcionIds) {
      final idx = _indiceInscripcionExamen(id);
      final antes = inscripcionesExamen[idx];
      final actualizada =
          antes.copyWith(invitacionEnviadaEnIsoOpcional: enviadasEnIso);
      inscripcionesExamen[idx] = actualizada;
      resultado.add(actualizada);
      _encolarOutbox(
        tipoOperacion: 'INVITAR_EXAMEN',
        entidadId: id,
        payload: _conCampos(antes.toJson(), actualizada.toJson()),
        fechaIso: enviadasEnIso,
      );
    }
    return resultado;
  }

  /// Pase de lista del día del examen.
  InscripcionExamen marcarPresenciaExamen({
    required String inscripcionExamenId,
    required bool presente,
  }) {
    final idx = _indiceInscripcionExamen(inscripcionExamenId);
    if (_bloqueDeInscripcion(inscripcionesExamen[idx])?.firmado ?? false) {
      throw StateError('Ese bloque ya está firmado: la asistencia no cambia.');
    }
    final antes = inscripcionesExamen[idx];
    final actualizada = antes.copyWith(presenteOpcional: presente);
    inscripcionesExamen[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'PRESENCIA_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(antes.toJson(), actualizada.toJson()),
    );
    return actualizada;
  }

  BloqueExamen? _bloqueDeInscripcion(InscripcionExamen insc) {
    final convocatoria = convocatoriasExamen.firstWhere(
      (c) => c.id == insc.convocatoriaId,
      orElse: () => throw StateError('Convocatoria no encontrada: ${insc.convocatoriaId}'),
    );
    final numero = insc.bloqueOpcional;
    return numero == null ? null : convocatoria.bloque(numero);
  }

  /// Un bloque firmado no cambia, con una excepción: a quien quedó sin
  /// resultado se le puede completar lo que falta (llegó tarde de otra tablet o
  /// se firmó antes de tiempo). Lo ya calificado nunca se toca.
  InscripcionExamen _guardarEvaluacionParcial(
    int idx,
    EvaluacionExamen evaluacion,
  ) {
    final insc = inscripcionesExamen[idx];
    _exigirExamenAbierto(insc.convocatoriaId);
    final alumno = obtenerAlumnoPorId(insc.alumnoId);
    if (!alumno.activo || alumno.bloqueadoArco) {
      throw StateError('Ese alumno ya no está activo en la academia.');
    }
    evaluacion = evaluacion.copyWith(
      calificacionMinima: _minimaDe(insc.convocatoriaId),
    );
    final firmado = _bloqueDeInscripcion(insc)?.firmado ?? false;
    if (firmado) {
      final previa = insc.evaluacionOpcional;
      final cambiaAlgo = previa != null &&
          previa.calificaciones.entries
              .any((e) => evaluacion.calificaciones[e.key] != e.value);
      final soloDictamen = evaluacion.dictamenManualOpcional != null;
      if ((previa?.tieneResultado ?? false) || cambiaAlgo || soloDictamen) {
        throw StateError(
          'El bloque ${insc.bloqueOpcional} ya está firmado: sus calificaciones no cambian.',
        );
      }
    }
    final actualizada = insc.copyWith(evaluacionOpcional: evaluacion);
    inscripcionesExamen[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'EVALUAR_EXAMEN_GRADO',
      entidadId: actualizada.id,
      payload: actualizada.toJson(),
      fechaIso: evaluacion.evaluadoEnIso,
    );
    if (firmado) promoverPendientesPagados(fechaIso: evaluacion.evaluadoEnIso);
    return actualizada;
  }

  /// El sinodal califica una sección (0 a 10) de un alumno. Se guarda al
  /// momento, pero el alumno no sube de grado hasta que se firma el bloque.
  InscripcionExamen calificarSeccionExamen({
    required String inscripcionExamenId,
    required SeccionExamen seccion,
    required double calificacion,
    String? nota,
    required String evaluadoEnIso,
  }) {
    final idx = _indiceInscripcionExamen(inscripcionExamenId);
    final insc = inscripcionesExamen[idx];
    if (insc.falto) {
      throw StateError('Ese alumno está marcado como ausente.');
    }
    validarSinDatosTarjeta(nota, campo: 'el comentario');
    final base = insc.evaluacionOpcional ?? EvaluacionExamen(evaluadoEnIso: evaluadoEnIso);
    return _guardarEvaluacionParcial(
      idx,
      base.conCalificacion(seccion, calificacion, nota: nota, evaluadoEnIso: evaluadoEnIso),
    );
  }

  /// Comentario o trazos del S Pen para un alumno. Con [seccion] se guarda en
  /// esa sección, aunque todavía no tenga calificación.
  InscripcionExamen comentarExamen({
    required String inscripcionExamenId,
    SeccionExamen? seccion,
    String? observaciones,
    String? trazosSPenJson,
    required String evaluadoEnIso,
  }) {
    final idx = _indiceInscripcionExamen(inscripcionExamenId);
    final insc = inscripcionesExamen[idx];
    validarSinDatosTarjeta(observaciones, campo: 'el comentario');
    final base = insc.evaluacionOpcional ?? EvaluacionExamen(evaluadoEnIso: evaluadoEnIso);
    if (seccion != null && observaciones != null) {
      return _guardarEvaluacionParcial(
        idx,
        base.conNota(seccion, observaciones, evaluadoEnIso: evaluadoEnIso),
      );
    }
    return _guardarEvaluacionParcial(
      idx,
      base.copyWith(
        observaciones: observaciones,
        trazosSPenJsonOpcional: trazosSPenJson,
        evaluadoEnIso: evaluadoEnIso,
      ),
    );
  }

  /// El sinodal decide Aprobado (`true`) o No aprobado (`false`) aunque no
  /// coincida con el promedio. Con `null`, vuelve a decidir el promedio.
  InscripcionExamen dictaminarExamen({
    required String inscripcionExamenId,
    required bool? aprobado,
    required String evaluadoEnIso,
  }) {
    final idx = _indiceInscripcionExamen(inscripcionExamenId);
    final insc = inscripcionesExamen[idx];
    final base = insc.evaluacionOpcional ?? EvaluacionExamen(evaluadoEnIso: evaluadoEnIso);
    return _guardarEvaluacionParcial(
      idx,
      base.conDictamen(aprobado, evaluadoEnIso: evaluadoEnIso),
    );
  }

  /// El sinodal firma el bloque: sus calificaciones quedan fijas y los que
  /// aprobaron (y tienen pagado su derecho a examen) suben de grado.
  ResultadoFirmaBloque firmarBloqueExamen({
    required String convocatoriaId,
    required int bloque,
    required String firmadoPor,
    required String firmadoEnIso,
    String? firmaPngBase64Opcional,
    bool exigirPagoDerechoExamen = true,
  }) {
    final idxConv = _indiceConvocatoria(convocatoriaId);
    final convocatoria = convocatoriasExamen[idxConv];
    final bloqueDatos = convocatoria.bloque(bloque);
    if (bloqueDatos == null) {
      throw ArgumentError('El bloque $bloque no existe en este examen.');
    }
    if (bloqueDatos.firmado) {
      throw StateError('El bloque $bloque ya está firmado.');
    }
    if (firmadoPor.trim().isEmpty) {
      throw ArgumentError('Falta el nombre de quien firma.');
    }
    _exigirExamenAbierto(convocatoriaId);

    final promovidos = <String>[];
    final noAprobados = <String>[];
    final pendientesDePago = <String>[];
    final sinCalificar = <String>[];
    final ausentes = <String>[];
    final sinCambioDeGrado = <String>[];

    for (final insc in inscripcionesExamen
        .where((i) => i.convocatoriaId == convocatoriaId && i.bloqueOpcional == bloque)
        .toList()) {
      if (insc.falto) {
        ausentes.add(insc.id);
        continue;
      }
      final ev = insc.evaluacionOpcional;
      if (ev == null || !ev.tieneResultadoPara(convocatoria.rubrosActivos)) {
        sinCalificar.add(insc.id);
        continue;
      }
      if (!ev.aprobadoPara(convocatoria.rubrosActivos)) {
        noAprobados.add(insc.id);
        continue;
      }
      if (!_puedeSubir(insc)) {
        sinCambioDeGrado.add(insc.id);
        continue;
      }
      final cargo = cargos.where((c) => c.id == insc.cargoId);
      final pagado = cargo.isNotEmpty && cargo.first.estado == EstadoCargo.pagado;
      if (exigirPagoDerechoExamen && !pagado) {
        pendientesDePago.add(insc.id);
        continue;
      }
      _promoverPorExamen(insc, firmadoEnIso);
      promovidos.add(insc.id);
    }

    final bloquesActualizados = convocatoria.bloques
        .map((b) => b.numero == bloque
            ? b.copyWith(
                firmadoPorOpcional: firmadoPor.trim(),
                firmadoEnIsoOpcional: firmadoEnIso,
                firmaPngBase64Opcional: firmaPngBase64Opcional,
                reabierto: false,
                limpiarRespaldo: true,
              )
            : b)
        .toList();
    convocatoriasExamen[idxConv] = convocatoria.copyWith(bloques: bloquesActualizados);

    final resultado = ResultadoFirmaBloque(
      bloque: bloque,
      promovidos: promovidos,
      noAprobados: noAprobados,
      pendientesDePago: pendientesDePago,
      sinCalificar: sinCalificar,
      ausentes: ausentes,
      sinCambioDeGrado: sinCambioDeGrado,
    );
    _encolarOutbox(
      tipoOperacion: 'FIRMAR_BLOQUE_EXAMEN',
      entidadId: '$convocatoriaId:$bloque',
      payload: <String, dynamic>{
        'convocatoriaId': convocatoriaId,
        'bloque': bloque,
        'firmadoPor': firmadoPor.trim(),
        'firmadoEnIso': firmadoEnIso,
        'firmaPngBase64Opcional': ?firmaPngBase64Opcional,
        'resultado': resultado.toJson(),
      },
      fechaIso: firmadoEnIso,
    );
    return resultado;
  }

  /// Reabre un bloque que fue firmado por error antes de terminar de calificar.
  void reabrirBloqueExamen({
    required String convocatoriaId,
    required int bloque,
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError(
        'Solo el jefe general o recepción pueden reabrir un bloque firmado.',
      );
    }
    final idx = convocatoriasExamen.indexWhere((c) => c.id == convocatoriaId);
    if (idx < 0) throw ArgumentError('Convocatoria no encontrada.');
    final conv = convocatoriasExamen[idx];
    final bloqueDatos = conv.bloque(bloque);
    if (bloqueDatos == null) {
      throw ArgumentError('Ese bloque no existe en la convocatoria.');
    }
    if (!bloqueDatos.firmado) return;
    final evals = <String, dynamic>{};
    for (final ins in inscripcionesExamen) {
      if (ins.convocatoriaId == convocatoriaId && ins.bloqueOpcional == bloque) {
        if (ins.evaluacionOpcional != null) {
          evals[ins.id] = ins.evaluacionOpcional!.toJson();
        }
      }
    }
    final respaldo = <String, dynamic>{
      'firmadoPorOpcional': bloqueDatos.firmadoPorOpcional,
      'firmadoEnIsoOpcional': bloqueDatos.firmadoEnIsoOpcional,
      'firmaPngBase64Opcional': bloqueDatos.firmaPngBase64Opcional,
      'destacadoInscripcionIdOpcional': bloqueDatos.destacadoInscripcionIdOpcional,
      'comentarioGeneralOpcional': bloqueDatos.comentarioGeneralOpcional,
      'evaluaciones': evals,
    };
    final bloques = conv.bloques
        .map(
          (b) => b.numero == bloque
              ? b.copyWith(
                  limpiarFirma: true,
                  reabierto: true,
                  respaldoAntesReabrirOpcional: respaldo,
                )
              : b,
        )
        .toList();
    final actualizada = conv.copyWith(bloques: bloques);
    convocatoriasExamen[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'CREAR_CONVOCATORIA_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(conv.toJson(), actualizada.toJson()),
    );
  }

  /// Descarta los cambios hechos tras reabrir un bloque y lo deja como estaba firmado.
  void descartarCambiosBloque({
    required String convocatoriaId,
    required int bloque,
    RolUsuario rolActor = RolUsuario.dueno,
  }) {
    if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
      throw StateError(
        'Solo el jefe general o recepción pueden descartar cambios del bloque.',
      );
    }
    final idx = convocatoriasExamen.indexWhere((c) => c.id == convocatoriaId);
    if (idx < 0) throw ArgumentError('Convocatoria no encontrada.');
    final conv = convocatoriasExamen[idx];
    final bloqueDatos = conv.bloque(bloque);
    if (bloqueDatos == null || !bloqueDatos.reabierto) return;
    final respaldo = bloqueDatos.respaldoAntesReabrirOpcional;
    if (respaldo == null) return;
    final evals = respaldo['evaluaciones'] is Map
        ? Map<String, dynamic>.from(respaldo['evaluaciones'] as Map)
        : const <String, dynamic>{};
    for (var i = 0; i < inscripcionesExamen.length; i++) {
      final ins = inscripcionesExamen[i];
      if (ins.convocatoriaId == convocatoriaId && ins.bloqueOpcional == bloque) {
        final raw = evals[ins.id];
        final restaurada = raw is Map
            ? EvaluacionExamen.fromJson(Map<String, dynamic>.from(raw))
            : null;
        inscripcionesExamen[i] = restaurada != null
            ? ins.copyWith(evaluacionOpcional: restaurada)
            : ins.copyWith(limpiarEvaluacion: true);
        _encolarOutbox(
          tipoOperacion: 'ACTUALIZAR_INSCRIPCION_EXAMEN',
          entidadId: inscripcionesExamen[i].id,
          payload: _conCampos(ins.toJson(), inscripcionesExamen[i].toJson()),
        );
      }
    }
    final dest = respaldo['destacadoInscripcionIdOpcional'] as String?;
    final com = respaldo['comentarioGeneralOpcional'] as String?;
    final bloques = conv.bloques
        .map(
          (b) => b.numero == bloque
              ? b.copyWith(
                  firmadoPorOpcional: respaldo['firmadoPorOpcional'] as String?,
                  firmadoEnIsoOpcional: respaldo['firmadoEnIsoOpcional'] as String?,
                  firmaPngBase64Opcional: respaldo['firmaPngBase64Opcional'] as String?,
                  destacadoInscripcionIdOpcional: dest,
                  limpiarDestacado: dest == null,
                  comentarioGeneralOpcional: com ?? '',
                  reabierto: false,
                  limpiarRespaldo: true,
                )
              : b,
        )
        .toList();
    final actualizada = conv.copyWith(bloques: bloques);
    convocatoriasExamen[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'CREAR_CONVOCATORIA_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(conv.toJson(), actualizada.toJson()),
    );
  }

  /// Marca o desmarca al alumno destacado de un bloque (solo 1 por bloque).
  void marcarDestacadoBloque({
    required String convocatoriaId,
    required int bloque,
    required String? inscripcionId,
  }) {
    final idx = convocatoriasExamen.indexWhere((c) => c.id == convocatoriaId);
    if (idx < 0) throw ArgumentError('Convocatoria no encontrada.');
    final conv = convocatoriasExamen[idx];
    final bloqueDatos = conv.bloque(bloque);
    if (bloqueDatos == null) {
      throw ArgumentError('Ese bloque no existe en la convocatoria.');
    }
    if (bloqueDatos.firmado) {
      throw StateError('El bloque $bloque ya está firmado.');
    }
    final nuevoId = bloqueDatos.destacadoInscripcionIdOpcional == inscripcionId
        ? null
        : inscripcionId;
    final bloques = conv.bloques
        .map(
          (b) => b.numero == bloque
              ? b.copyWith(
                  destacadoInscripcionIdOpcional: nuevoId,
                  limpiarDestacado: nuevoId == null,
                )
              : b,
        )
        .toList();
    final actualizada = conv.copyWith(bloques: bloques);
    convocatoriasExamen[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'CREAR_CONVOCATORIA_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(conv.toJson(), actualizada.toJson()),
    );
  }

  /// Guarda el comentario general del bloque (queda en el acta, no se envía a papás).
  void guardarComentarioGeneralBloque({
    required String convocatoriaId,
    required int bloque,
    required String comentario,
  }) {
    final idx = convocatoriasExamen.indexWhere((c) => c.id == convocatoriaId);
    if (idx < 0) throw ArgumentError('Convocatoria no encontrada.');
    final conv = convocatoriasExamen[idx];
    final bloqueDatos = conv.bloque(bloque);
    if (bloqueDatos == null) {
      throw ArgumentError('Ese bloque no existe en la convocatoria.');
    }
    if (bloqueDatos.firmado) {
      throw StateError('El bloque $bloque ya está firmado.');
    }
    final bloques = conv.bloques
        .map(
          (b) => b.numero == bloque
              ? b.copyWith(comentarioGeneralOpcional: comentario.trim())
              : b,
        )
        .toList();
    final actualizada = conv.copyWith(bloques: bloques);
    convocatoriasExamen[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'CREAR_CONVOCATORIA_EXAMEN',
      entidadId: actualizada.id,
      payload: _conCampos(conv.toJson(), actualizada.toJson()),
    );
  }

  // ===========================================================================
  // CAMBIOS QUE LLEGAN DE TABLETS Y CELULARES
  // ===========================================================================

  /// Da por vistos cambios que eran de los datos de ejemplo, sin aplicarlos. No
  /// se decide por su hora: el reloj de una tablet puede ir mal.
  void saltarCambiosRemotos(List<CambioRemoto> cambios) {
    for (final c in cambios) {
      if (c.secuencia <= ultimaSecuenciaCambiosRemotos) continue;
      ultimaSecuenciaCambiosRemotos = c.secuencia;
      ultimoCambioRemotoIdOpcional = c.id;
    }
  }

  /// Aplica, en orden, lo que mandaron las tablets y celulares (calificaciones
  /// y firmas del sinodal, asistencias del instructor). Cada cambio pasa por
  /// las mismas reglas que si se hiciera en esta computadora; el que no las
  /// cumple se omite con su motivo. Un cambio ya aplicado no se repite.
  ResultadoCambiosRemotos aplicarCambiosRemotos(List<CambioRemoto> cambios) {
    final ordenados = List<CambioRemoto>.from(cambios)
      ..sort((a, b) => a.secuencia.compareTo(b.secuencia));
    var aplicados = 0;
    final omitidos = <CambioOmitido>[];
    final firmas = <ResultadoFirmaBloque>[];
    final avisos = <String>[];
    final yaRecibidos = idsCambiosRemotos.toSet();
    // Qué datos cambió este aparato después (en el orden del servidor) o todavía
    // no ha subido: esos no se pisan con un cambio más viejo de otro aparato.
    final ultimoPropio = <String, int>{
      for (final e in colaOutbox.where((e) => !e.sincronizado))
        _claveEntidad(e.tipoOperacion, e.entidadId): 1 << 52,
    };
    for (final c in ordenados) {
      if (!_esCambioPropio(c)) continue;
      final clave = _claveEntidad(c.tipoOperacion, c.entidadId);
      if ((ultimoPropio[clave] ?? 0) < c.secuencia) ultimoPropio[clave] = c.secuencia;
    }
    bool hayPropioMasNuevo(CambioRemoto c) =>
        (ultimoPropio[_claveEntidad(c.tipoOperacion, c.entidadId)] ?? 0) > c.secuencia;

    // Los datos de ese registro que este aparato cambió después.
    Set<String> camposPropios(CambioRemoto c) {
      final clave = _claveEntidad(c.tipoOperacion, c.entidadId);
      return <String>{
        for (final e in colaOutbox)
          if (!e.sincronizado && _claveEntidad(e.tipoOperacion, e.entidadId) == clave)
            ..._camposDe(e.payload),
        for (final o in ordenados)
          if (o.secuencia > c.secuencia &&
              _esCambioPropio(o) &&
              _claveEntidad(o.tipoOperacion, o.entidadId) == clave)
            ..._camposDe(o.payload),
      };
    }

    for (final cambio in ordenados) {
      if (cambio.secuencia <= ultimaSecuenciaCambiosRemotos) continue;
      if (yaRecibidos.contains(_claveDe(cambio)) ||
          _esCambioPropio(cambio)) {
        ultimaSecuenciaCambiosRemotos = cambio.secuencia;
        ultimoCambioRemotoIdOpcional = cambio.id;
        continue;
      }
      try {
        switch (cambio.tipoOperacion) {
          case 'EVALUAR_EXAMEN_GRADO':
            _aplicarEvaluacionRemota(cambio);
          case 'FIRMAR_BLOQUE_EXAMEN':
            firmas.add(_aplicarFirmaRemota(cambio));
          case 'REGISTRAR_ASISTENCIA':
            _aplicarAsistenciaRemota(cambio);
          case 'GUARDAR_GRADO':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _reemplazarOAgregar(
              grados,
              GradoCinta.fromJson(cambio.payload),
              (g) => g.id,
            );
            grados.sort((a, b) => a.orden.compareTo(b.orden));
          case 'ELIMINAR_GRADO':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            grados.removeWhere((g) => g.id == cambio.entidadId);
          case 'REGISTRAR_TUTOR':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _reemplazarOAgregar(
              tutores,
              TutorFamilia.fromJson(cambio.payload),
              (t) => t.id,
            );
          case 'REGISTRAR_ALUMNO':
            _soloDeRecepcion(cambio);
            // El alta no pisa lo que ya se editó después.
            if (hayPropioMasNuevo(cambio) ||
                alumnos.any((a) => a.id == cambio.entidadId && a.bloqueadoArco)) {
              break;
            }
            _reemplazarOAgregar(
              alumnos,
              Alumno.fromJson(cambio.payload),
              (a) => a.id,
            );
          case 'REGISTRAR_CARGO':
          case 'GENERAR_CARGO_MENSUALIDAD':
          case 'APLICAR_RECARGO_MORA':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) {
              _recalcularPagosDeCargo(cambio.entidadId);
              break;
            }
            _aplicarCargoRemoto(CargoCuenta.fromJson(cambio.payload));
          case 'ANULAR_CARGO':
            if (cambio.rolOrigen != 'dueno') {
              throw StateError('solo el dueño puede anular un cargo');
            }
            _aplicarAnulacionRemota(CargoCuenta.fromJson(cambio.payload));
          case 'CERRAR_CAJA':
            _soloDeRecepcion(cambio);
            _reemplazarOAgregar(
              cierresCaja,
              CierreCaja.fromJson(cambio.payload),
              (c) => c.id,
            );
          case 'EMITIR_TICKET_PAGO':
            _soloDeRecepcion(cambio);
            avisos.addAll(_aplicarTicketRemoto(TicketPago.fromJson(cambio.payload)));
          case 'CANCELAR_TICKET_PAGO':
            _soloDeRecepcion(cambio);
            avisos.addAll(
              _aplicarCancelacionTicketRemota(TicketPago.fromJson(cambio.payload)),
            );
          case 'REGISTRAR_GASTO':
            _soloDeRecepcion(cambio);
            final gasto = GastoAcademia.fromJson(cambio.payload);
            if (!gastos.any((g) => g.id == gasto.id)) gastos.add(gasto);
          case 'CANCELAR_GASTO':
            _soloDeRecepcion(cambio);
            final gastoId = cambio.payload['gastoId'];
            final idx = gastos.indexWhere((g) => g.id == gastoId);
            if (idx < 0) throw StateError('el gasto que se canceló no está aquí');
            gastos[idx] = gastos[idx].copyWith(cancelado: true);
          case 'CREAR_CONVOCATORIA_EXAMEN':
          case 'ORGANIZAR_BLOQUES_EXAMEN':
          case 'CAMBIAR_DATOS_EXAMEN':
            _soloDeRecepcion(cambio);
            _aplicarExamenRemoto(cambio, camposPropios(cambio));
          case 'FIJAR_NUMEROS_EXAMEN':
            _soloDeRecepcion(cambio);
            final i = _indiceConvocatoria(cambio.entidadId);
            convocatoriasExamen[i] = convocatoriasExamen[i].copyWith(numerosFijos: true);
          case 'NUMERAR_BLOQUE_EXAMEN':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _aplicarNumerosRemotos(cambio);
          case 'ACTUALIZAR_INSCRIPCION_EXAMEN':
          case 'INVITAR_EXAMEN':
          case 'PRESENCIA_EXAMEN':
            _soloDeRecepcion(cambio);
            _aplicarInscripcionRemota(cambio, camposPropios(cambio));
          case 'INSCRIBIR_ALUMNO_EXAMEN':
            final aviso = _aplicarAltaExamenRemota(cambio);
            if (aviso != null) avisos.add(aviso);
          case 'DESHACER_INSCRIPCION_EXAMEN':
            _soloDeRecepcion(cambio);
            _aplicarBajaExamenRemota(cambio.entidadId);
          case 'PROMOVER_PENDIENTE_EXAMEN':
            _soloDeRecepcion(cambio);
            final insc = inscripcionesExamen[_indiceInscripcionExamen(cambio.entidadId)];
            // Al llegar el pago casi siempre ya subió solo.
            if (yaSubioConExamen(insc)) break;
            _sinReenviar(
              () => promoverPendienteDePagoExamen(
                inscripcionExamenId: insc.id,
                fechaIso: cambio.creadoEnIso,
              ),
            );
          case 'ACTUALIZAR_ALUMNO':
            _soloDeRecepcion(cambio);
            _aplicarEdicionAlumnoRemota(cambio, camposPropios(cambio));
          case 'ACTUALIZAR_ACADEMIA':
            _soloDelDueno(cambio);
            academia = AcademiaConfig.fromJson(
              _fusionar(academia.toJson(), cambio.payload, camposPropios(cambio)),
            );
          case 'GUARDAR_GRADO_CINTA':
            _soloDelDueno(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _reemplazarOAgregar(
              grados,
              GradoCinta.fromJson(cambio.payload),
              (g) => g.id,
            );
            grados.sort((a, b) => a.orden.compareTo(b.orden));
          case 'GUARDAR_GRUPO_ACADEMIA':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _reemplazarOAgregar(
              gruposAcademia,
              GrupoAcademia.fromJson(cambio.payload),
              (g) => g.id,
            );
          case 'GUARDAR_EVENTO_CALENDARIO':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _reemplazarOAgregar(
              eventosCalendario,
              EventoCalendario.fromJson(cambio.payload),
              (e) => e.id,
            );
          case 'ELIMINAR_EVENTO_CALENDARIO':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            eventosCalendario.removeWhere((e) => e.id == cambio.entidadId);
          case 'GUARDAR_PUESTO_PERSONAL':
            _soloDelDueno(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _reemplazarOAgregar(
              puestosPersonal,
              PuestoPersonal.fromJson(cambio.payload),
              (p) => p.id,
            );
          case 'GUARDAR_PERSONAL_ACADEMIA':
            _soloDelDueno(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _reemplazarOAgregar(
              personalAcademia,
              PersonalAcademia.fromJson(cambio.payload),
              (p) => p.id,
            );
          case 'REGISTRAR_PAGO_SUELDO':
            _soloDelDueno(cambio);
            final pago = PagoSueldo.fromJson(cambio.payload);
            if (pagosSueldo.any((p) => p.id == pago.id)) break;
            if (pago.indiceCasillaOpcional != null &&
                pagosSueldo.any(
                  (p) =>
                      p.personalId == pago.personalId &&
                      p.mesIsoOpcional == pago.mesIsoOpcional &&
                      p.indiceCasillaOpcional == pago.indiceCasillaOpcional,
                )) {
              throw StateError(
                'ese pago de ${pago.nombrePersonalSnapshot} ya estaba marcado aquí',
              );
            }
            pagosSueldo.add(pago);
          case 'DESMARCAR_PAGO_SUELDO':
            _soloDelDueno(cambio);
            pagosSueldo.removeWhere((p) => p.id == cambio.entidadId);
          case 'CREAR_PEDIDO_EQUIPO':
            final aviso = _aplicarPedidoRemoto(cambio);
            if (aviso != null) avisos.add(aviso);
          case 'SOLICITAR_INSCRIPCION':
            final aviso = _aplicarSolicitudRemota(cambio);
            if (aviso != null) avisos.add(aviso);
          case 'GUARDAR_PROSPECTO':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _reemplazarOAgregar(
              prospectos,
              Prospecto.fromJson(cambio.payload),
              (p) => p.id,
            );
          case 'ATENDER_SOLICITUD_INSCRIPCION':
            _soloDeRecepcion(cambio);
            solicitudesInscripcion.removeWhere((s) => s.id == cambio.entidadId);
          case 'ACTUALIZAR_SALUD_ALUMNO':
            final alumno = obtenerAlumnoPorId(cambio.payload['alumnoId'] as String);
            _esDeFamilia(cambio, alumno);
            _ponerSaludDeFamilia(cambio.payload, cambio.creadoEnIso);
          case 'ENTREGAR_PEDIDO_EQUIPO':
            _soloDeRecepcion(cambio);
            final i = pedidosEquipo.indexWhere((p) => p.id == cambio.entidadId);
            if (i < 0) throw StateError('el pedido que se entregó no está aquí');
            pedidosEquipo[i] = pedidosEquipo[i].copyWith(
              estadoEntrega: EstadoEntregaEquipo.entregado,
              entregadoEnIsoOpcional:
                  PedidoEquipo.fromJson(cambio.payload).entregadoEnIsoOpcional,
            );
          case 'INSCRIBIR_ALUMNO_TORNEO':
            final aviso = _aplicarAltaTorneoRemota(cambio);
            if (aviso != null) avisos.add(aviso);
          case 'REGISTRAR_MEDALLA_TORNEO':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            final i = inscripcionesTorneo.indexWhere((x) => x.id == cambio.entidadId);
            if (i < 0) throw StateError('esa inscripción al torneo no está aquí');
            final nueva = InscripcionTorneo.fromJson(cambio.payload);
            inscripcionesTorneo[i] = inscripcionesTorneo[i].copyWith(
              medalla: nueva.medalla,
              notasResultado: nueva.notasResultado,
            );
          case 'REVOCAR_CONSENTIMIENTO_SALUD':
            if (cambio.rolOrigen != 'tutor') {
              _soloDeRecepcion(cambio);
            } else if (_tutorDe(cambio) != cambio.entidadId) {
              throw StateError('solo la propia familia retira su permiso');
            }
            _sinReenviar(
              () => revocarConsentimientoSaludTutor(
                cambio.entidadId,
                actorUsuarioId: cambio.usuarioOrigen,
                rolActor: RolUsuario.dueno,
                fechaIso: cambio.creadoEnIso,
              ),
            );
          case 'EJECUTAR_BAJA_ARCO':
            _soloDelDueno(cambio);
            _sinReenviar(
              () => ejecutarBajaArcoTutorOAlumno(
                alumnoId: cambio.payload['alumnoId'] as String?,
                tutorId: cambio.payload['tutorId'] as String?,
                ejecutadoPorId: cambio.usuarioOrigen,
                ejecutadoEnIso: cambio.creadoEnIso,
              ),
            );
          case 'EXPORTAR_EXPEDIENTE_ARCO':
            _soloDeRecepcion(cambio);
            _registrarBitacora(
              actorUsuarioId: cambio.usuarioOrigen,
              rolActor: cambio.rolOrigen == 'dueno'
                  ? RolUsuario.dueno
                  : RolUsuario.recepcion,
              accion: 'EXPORTACION_EXPEDIENTE_ARCO',
              entidad: 'tutores',
              registroId: cambio.entidadId,
              detalle: 'Se exportó desde otro aparato.',
              fechaIso: cambio.creadoEnIso,
            );
          case 'GUARDAR_PRODUCTO_EQUIPO':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _reemplazarOAgregar(
              productosEquipo,
              ProductoEquipo.fromJson(cambio.payload),
              (p) => p.id,
            );
          case 'CREAR_TORNEO':
            _soloDeRecepcion(cambio);
            if (hayPropioMasNuevo(cambio)) break;
            _reemplazarOAgregar(torneos, Torneo.fromJson(cambio.payload), (t) => t.id);
          default:
            throw UnsupportedError(
              'esta versión todavía no recibe ese tipo de cambio',
            );
        }
        aplicados++;
      } on Object catch (e) {
        omitidos.add(
          CambioOmitido(
            id: cambio.id,
            tipoOperacion: cambio.tipoOperacion,
            motivo: _motivoLegible(e),
            usuarioOrigen: cambio.usuarioOrigen,
            entidadId: cambio.entidadId,
          ),
        );
        cambiosOmitidos.add(omitidos.last);
      }
      ultimaSecuenciaCambiosRemotos = cambio.secuencia;
      ultimoCambioRemotoIdOpcional = cambio.id;
      idsCambiosRemotos.add(_claveDe(cambio));
    }

    if (idsCambiosRemotos.length > _maxIdsCambiosRemotos) {
      idsCambiosRemotos.removeRange(
        0,
        idsCambiosRemotos.length - _maxIdsCambiosRemotos,
      );
    }
    if (cambiosOmitidos.length > _maxCambiosOmitidos) {
      cambiosOmitidos.removeRange(0, cambiosOmitidos.length - _maxCambiosOmitidos);
    }

    return ResultadoCambiosRemotos(
      aplicados: aplicados,
      omitidos: omitidos,
      firmas: firmas,
      ultimaSecuencia: ultimaSecuenciaCambiosRemotos,
      avisos: avisos,
    );
  }

  static void _soloDelDueno(CambioRemoto c) {
    if (c.rolOrigen != 'dueno') {
      throw StateError('ese cambio solo lo puede mandar el dueño');
    }
  }

  static List<String> _camposDe(Map<String, dynamic> payload) {
    final campos = payload['camposCambiados'];
    return campos is List ? campos.whereType<String>().toList() : const <String>[];
  }

  /// Pone en [local] solo lo que cambió en el otro aparato, sin tocar [propios].
  /// Un aparato con una versión anterior manda el registro completo.
  static Map<String, dynamic> _fusionar(
    Map<String, dynamic> local,
    Map<String, dynamic> remoto,
    Set<String> propios,
  ) {
    final campos = remoto['camposCambiados'] is List
        ? _camposDe(remoto)
        : <String>{...local.keys, ...remoto.keys};
    return <String, dynamic>{
      ...local,
      for (final k in campos)
        if (k != 'id' && k != 'academiaId' && !propios.contains(k)) k: remoto[k],
    };
  }

  void _aplicarEdicionAlumnoRemota(CambioRemoto cambio, Set<String> propios) {
    final i = alumnos.indexWhere((a) => a.id == cambio.entidadId);
    if (i < 0) {
      alumnos.add(Alumno.fromJson(cambio.payload));
      return;
    }
    final previo = alumnos[i];
    // Una baja ARCO no se deshace con un cambio que venía en camino.
    if (previo.bloqueadoArco) return;
    var nuevo =
        Alumno.fromJson(_fusionar(previo.toJson(), cambio.payload, propios));
    final tutor = tutores.where((t) => t.id == nuevo.tutorId).firstOrNull;
    if (tutor != null) {
      nuevo = limpiarDatosSaludSinConsentimiento(
        alumno: nuevo,
        consentimiento: tutor.consentimiento,
      );
    }
    alumnos[i] = nuevo;
    if (nuevo.gradoActualId != previo.gradoActualId) {
      historialGrados.add(
        RegistroHistorialGrado(
          id: _siguienteId('hist'),
          alumnoId: nuevo.id,
          gradoId: nuevo.gradoActualId,
          obtenidoEnIso: cambio.creadoEnIso,
          sinodal: 'Ajuste manual',
          esAjusteManual: true,
          ajustadoPorOpcional: 'Otro aparato',
        ),
      );
    }
  }

  void _aplicarExamenRemoto(CambioRemoto cambio, Set<String> propios) {
    final remoto = ConvocatoriaExamen.fromJson(cambio.payload);
    final i = convocatoriasExamen.indexWhere((c) => c.id == remoto.id);
    if (i < 0) {
      convocatoriasExamen.add(remoto);
      return;
    }
    // Sin la lista de cambios (versión anterior) no se sabe qué tocó: lo de aquí
    // puede traer bloques o firmas más nuevos.
    if (cambio.payload['camposCambiados'] is! List) return;
    final local = convocatoriasExamen[i];
    final campos = _camposDe(cambio.payload);
    if (local.bloques.any((b) => b.firmado) &&
        campos.any(const <String>{'titulo', 'fechaIso', 'sinodal'}.contains)) {
      throw StateError('ese examen ya tiene bloques firmados aquí');
    }
    var nuevo = ConvocatoriaExamen.fromJson(
      _fusionar(local.toJson(), cambio.payload, <String>{...propios, 'bloques'}),
    );
    if (campos.contains('bloques') && !propios.contains('bloques')) {
      nuevo = nuevo.copyWith(bloques: _fusionarBloques(local, remoto));
    }
    convocatoriasExamen[i] = nuevo;
    final gruposVigentes = nuevo.gruposExamen.map((g) => g.id).toSet();
    for (var k = 0; k < inscripcionesExamen.length; k++) {
      final insc = inscripcionesExamen[k];
      if (insc.convocatoriaId != nuevo.id) continue;
      if (campos.contains('gruposExamen') &&
          insc.grupoExamenIdOpcional != null &&
          !gruposVigentes.contains(insc.grupoExamenIdOpcional)) {
        inscripcionesExamen[k] = insc.copyWith(limpiarGrupoExamen: true);
      }
      final ev = insc.evaluacionOpcional;
      if (nuevo.calificacionMinima != local.calificacionMinima &&
          ev != null &&
          !(_bloqueDeInscripcion(insc)?.firmado ?? false)) {
        inscripcionesExamen[k] = inscripcionesExamen[k].copyWith(
          evaluacionOpcional: ev.copyWith(calificacionMinima: nuevo.calificacionMinima),
        );
      }
    }
  }

  /// Las firmas viajan aparte: un cambio de horario no pone ni quita una firma.
  /// Solo reabrir un bloque, o descartar esa reapertura, la mueve.
  List<BloqueExamen> _fusionarBloques(
    ConvocatoriaExamen local,
    ConvocatoriaExamen remoto,
  ) {
    final conAlumnos = inscripcionesExamen
        .where((x) => x.convocatoriaId == local.id)
        .map((x) => x.bloqueOpcional)
        .toSet();
    final resultado = <BloqueExamen>[];
    for (final r in remoto.bloques) {
      final l = local.bloque(r.numero);
      final conservar = l != null &&
          ((l.firmado && !r.firmado && !r.reabierto) ||
              (r.firmado && !l.firmado && !l.reabierto));
      resultado.add(conservar ? l : r);
    }
    for (final l in local.bloques) {
      if (remoto.bloque(l.numero) == null &&
          (l.firmado || conAlumnos.contains(l.numero))) {
        resultado.add(l);
      }
    }
    return resultado..sort((a, b) => a.numero.compareTo(b.numero));
  }

  void _aplicarNumerosRemotos(CambioRemoto cambio) {
    final convocatoriaId = cambio.payload['convocatoriaId'];
    final bloque = (cambio.payload['bloque'] as num).toInt();
    final numeros = Map<String, dynamic>.from(cambio.payload['numeros'] as Map);
    final convocatoria =
        convocatoriasExamen[_indiceConvocatoria(convocatoriaId as String)];
    if (convocatoria.bloque(bloque)?.firmado ?? false) {
      throw StateError('el bloque $bloque ya está firmado aquí');
    }
    for (var i = 0; i < inscripcionesExamen.length; i++) {
      final insc = inscripcionesExamen[i];
      if (insc.convocatoriaId != convocatoriaId) continue;
      final numero = numeros[insc.id];
      if (numero is num) {
        if (_bloqueDeInscripcion(insc)?.firmado ?? false) continue;
        inscripcionesExamen[i] =
            insc.copyWith(bloqueOpcional: bloque, numeroOpcional: numero.toInt());
      } else if (insc.bloqueOpcional == bloque && !convocatoria.numerosFijos) {
        inscripcionesExamen[i] = insc.sinBloque();
      }
    }
  }

  void _aplicarInscripcionRemota(CambioRemoto cambio, Set<String> propios) {
    final i = _indiceInscripcionExamen(cambio.entidadId);
    final local = inscripcionesExamen[i];
    final campos = cambio.payload['camposCambiados'] is List
        ? _camposDe(cambio.payload)
        // Versión anterior: solo se toma lo propio de ese cambio.
        : switch (cambio.tipoOperacion) {
            'PRESENCIA_EXAMEN' => const <String>['presente'],
            'INVITAR_EXAMEN' => const <String>['invitacionEnviadaEnIsoOpcional'],
            _ => const <String>['grupoExamenIdOpcional'],
          };
    if ((_bloqueDeInscripcion(local)?.firmado ?? false) &&
        campos.any(const <String>{'presente', 'evaluacionOpcional'}.contains)) {
      throw StateError('ese bloque ya está firmado aquí');
    }
    inscripcionesExamen[i] = InscripcionExamen.fromJson(
      _fusionar(
        local.toJson(),
        <String, dynamic>{...cambio.payload, 'camposCambiados': campos},
        propios,
      ),
    );
  }

  static const _maxSolicitudes = 300;

  String? _aplicarSolicitudRemota(CambioRemoto c) {
    final propia = c.rolOrigen == 'tutor' ? _tutorDe(c) : null;
    if (propia == null && c.rolOrigen != 'publico') _soloDeRecepcion(c);
    final s = SolicitudInscripcion.fromJson(<String, dynamic>{
      ...c.payload,
      // De qué familia es lo dice la sesión, no lo que venga escrito.
      'tutorIdOpcional': propia,
      'id': c.entidadId,
      'creadaEnIso': c.creadoEnIso,
    });
    if (solicitudesInscripcion.any((x) => x.id == s.id)) return null;
    if (propia != null &&
        !tutores.any((t) => t.id == propia && !t.bloqueadoArco)) {
      throw StateError('la familia que pidió la inscripción no está aquí');
    }
    _revisarSolicitud(s);
    if (solicitudesInscripcion.length >= _maxSolicitudes) {
      throw StateError('hay demasiadas solicitudes de inscripción sin revisar');
    }
    solicitudesInscripcion.add(s);
    return 'Llegó una solicitud para inscribir a ${s.nombreCompleto}. '
        'Revísala en Integrantes.';
  }

  static String _tutorDe(CambioRemoto c) => c.usuarioOrigen.startsWith('tutor:')
      ? c.usuarioOrigen.substring('tutor:'.length)
      : c.usuarioOrigen;

  /// Lo que pide una familia desde su app vale solo para sus hijos. `true` si
  /// viene de una familia.
  bool _esDeFamilia(CambioRemoto c, Alumno alumno) {
    if (c.rolOrigen != 'tutor') {
      _soloDeRecepcion(c);
      return false;
    }
    if (alumno.tutorId != _tutorDe(c)) {
      throw StateError('el alumno no es de esa familia');
    }
    if (!alumno.activo || alumno.bloqueadoArco) {
      throw StateError('el alumno no está activo');
    }
    return true;
  }

  /// El cargo que mandó recepción; el de una familia siempre se calcula aquí,
  /// con los precios de la academia.
  void _agregarCargoDe(CambioRemoto c, bool deFamilia, CargoCuenta calculado) {
    final enviado = c.payload['cargo'];
    final cargo = !deFamilia && enviado is Map
        ? CargoCuenta.fromJson(Map<String, dynamic>.from(enviado))
        : calculado;
    if (cargos.any((x) => x.id == cargo.id)) {
      if (deFamilia) throw StateError('ese cargo ya existe');
      _recalcularPagosDeCargo(cargo.id);
      return;
    }
    cargos.add(cargo);
    _recalcularPagosDeCargo(cargo.id);
  }

  String? _aplicarAltaExamenRemota(CambioRemoto cambio) {
    var insc = InscripcionExamen.fromJson(cambio.payload);
    if (inscripcionesExamen.any((x) => x.id == insc.id)) return null;
    final alumno = obtenerAlumnoPorId(insc.alumnoId);
    final deFamilia = _esDeFamilia(cambio, alumno);
    final convocatoria =
        convocatoriasExamen[_indiceConvocatoria(insc.convocatoriaId)];
    if (inscripcionesExamen.any(
      (x) => x.convocatoriaId == insc.convocatoriaId && x.alumnoId == alumno.id,
    )) {
      throw StateError('${alumno.nombreCompleto} ya estaba inscrito a ese examen');
    }
    if (deFamilia) {
      final dictamen = elegibilidadPara(convocatoria, alumno.id);
      if (convocatoria.cerrada ||
          !insc.consentimientoTutorAceptado ||
          !dictamen.elegible ||
          dictamen.siguienteGrado == null) {
        throw StateError(
          '${alumno.nombreCompleto} pidió examen y todavía no cumple los requisitos',
        );
      }
      insc = InscripcionExamen(
        id: insc.id,
        convocatoriaId: convocatoria.id,
        alumnoId: alumno.id,
        gradoActualId: alumno.gradoActualId,
        gradoAspiradoId: dictamen.siguienteGrado!.id,
        cargoId: insc.cargoId,
        consentimientoTutorAceptado: true,
      );
    }
    _agregarCargoDe(
      cambio,
      deFamilia,
      _cargoDeExamen(
        cargoId: insc.cargoId,
        inscripcionId: insc.id,
        alumno: alumno,
        convocatoria: convocatoria,
        grado: obtenerGradoPorId(insc.gradoAspiradoId),
      ),
    );
    inscripcionesExamen.add(insc);
    return deFamilia
        ? 'La familia de ${alumno.nombreCompleto} lo inscribió a ${convocatoria.titulo}.'
        : null;
  }

  void _aplicarBajaExamenRemota(String inscripcionId) {
    final i = inscripcionesExamen.indexWhere((x) => x.id == inscripcionId);
    if (i < 0) return;
    final insc = inscripcionesExamen[i];
    if (insc.evaluacionOpcional != null) {
      throw StateError('ese alumno ya tiene calificación aquí');
    }
    cargos.removeWhere(
      (c) => c.id == insc.cargoId && c.saldoCentavos == c.totalCentavos,
    );
    inscripcionesExamen.removeAt(i);
  }

  String? _aplicarPedidoRemoto(CambioRemoto cambio) {
    var pedido = PedidoEquipo.fromJson(cambio.payload);
    if (pedidosEquipo.any((p) => p.id == pedido.id)) return null;
    final alumno = obtenerAlumnoPorId(pedido.alumnoId);
    final deFamilia = _esDeFamilia(cambio, alumno);
    final i = productosEquipo.indexWhere((p) => p.id == pedido.productoId);
    if (i < 0) throw StateError('el artículo del pedido no está en el inventario');
    final producto = productosEquipo[i];
    if (deFamilia) {
      if (!producto.activo || pedido.cantidad < 1 || pedido.cantidad > 20) {
        throw StateError('el pedido de ${alumno.nombreCompleto} no se puede surtir');
      }
      if (producto.existencias < pedido.cantidad) {
        throw StateError(
          '${alumno.nombreCompleto} pidió ${producto.nombre} ${producto.talla} y no '
          'hay existencias',
        );
      }
      pedido = PedidoEquipo(
        id: pedido.id,
        academiaId: academia.id,
        alumnoId: alumno.id,
        tutorId: alumno.tutorId,
        productoId: producto.id,
        nombreProductoSnapshot: producto.nombre,
        tallaSnapshot: producto.talla,
        cantidad: pedido.cantidad,
        precioUnitarioCentavos: producto.precioCentavos,
        totalCentavos: producto.precioCentavos * pedido.cantidad,
        cargoId: pedido.cargoId,
        estadoEntrega: EstadoEntregaEquipo.pendientePago,
        creadoEnIso: pedido.creadoEnIso,
      );
    }
    final calculado = _cargoDePedido(
      cargoId: pedido.cargoId,
      pedidoId: pedido.id,
      alumno: alumno,
      producto: producto,
      cantidad: pedido.cantidad,
      fechaIso: pedido.creadoEnIso,
    );
    pedidosEquipo.add(pedido);
    try {
      _agregarCargoDe(cambio, deFamilia, calculado);
    } on Object {
      pedidosEquipo.removeLast();
      rethrow;
    }
    final quedan = producto.existencias - pedido.cantidad;
    productosEquipo[i] = producto.copyWith(existencias: math.max(0, quedan));
    if (quedan < 0) {
      return 'Se pidieron más ${producto.nombre} ${producto.talla} de los que hay. '
          'Revisa el inventario.';
    }
    return deFamilia
        ? 'La familia de ${alumno.nombreCompleto} pidió ${pedido.cantidad} '
            '${producto.nombre} talla ${producto.talla}.'
        : null;
  }

  String? _aplicarAltaTorneoRemota(CambioRemoto cambio) {
    var insc = InscripcionTorneo.fromJson(cambio.payload);
    if (inscripcionesTorneo.any((x) => x.id == insc.id)) return null;
    final alumno = obtenerAlumnoPorId(insc.alumnoId);
    final deFamilia = _esDeFamilia(cambio, alumno);
    final torneo = torneos.where((t) => t.id == insc.torneoId).firstOrNull;
    if (torneo == null) throw StateError('ese torneo no está aquí');
    if (inscripcionesTorneo.any(
      (x) => x.torneoId == torneo.id && x.alumnoId == alumno.id,
    )) {
      throw StateError('${alumno.nombreCompleto} ya estaba inscrito a ${torneo.nombre}');
    }
    if (deFamilia) {
      if (!torneo.abierto || !insc.responsivaTutorAceptada) {
        throw StateError(
          '${alumno.nombreCompleto} pidió ${torneo.nombre}, que ya cerró inscripciones',
        );
      }
      insc = insc.copyWith(
        tutorId: alumno.tutorId,
        gradoIdAlInscribir: alumno.gradoActualId,
        medalla: MedallaTorneo.ninguna,
        notasResultado: '',
      );
    }
    _agregarCargoDe(
      cambio,
      deFamilia,
      _cargoDeTorneo(
        cargoId: insc.cargoId,
        inscripcionId: insc.id,
        alumno: alumno,
        torneo: torneo,
      ),
    );
    inscripcionesTorneo.add(insc);
    final i = alumnos.indexWhere((a) => a.id == alumno.id);
    alumnos[i] = alumno.copyWith(pesoKgOpcional: insc.pesoKgRegistrado);
    return deFamilia
        ? 'La familia de ${alumno.nombreCompleto} lo inscribió a ${torneo.nombre}.'
        : null;
  }

  CargoCuenta _cargoDeExamen({
    required String cargoId,
    required String inscripcionId,
    required Alumno alumno,
    required ConvocatoriaExamen convocatoria,
    required GradoCinta grado,
  }) {
    final costo = precioExamenDe(alumno, grado.id);
    return CargoCuenta(
      id: cargoId,
      academiaId: academia.id,
      tutorId: alumno.tutorId,
      alumnoId: alumno.id,
      tipo: TipoCargo.examenGrado,
      concepto: _conceptoConCuota(
        'Derecho a Examen ${grado.codigo} (${grado.nombre}) · ${alumno.nombre}',
        alumno.cuotaExamenCentavosOpcional,
      ),
      subtotalCentavos: costo,
      totalCentavos: costo,
      saldoCentavos: costo,
      fechaVencimientoIso: convocatoria.fechaIso,
      referenciaOrigenId: inscripcionId,
      // Un examen sin costo no tiene nada que cobrar: ya queda liquidado.
      estado: costo == 0 ? EstadoCargo.pagado : EstadoCargo.pendiente,
    );
  }

  CargoCuenta _cargoDePedido({
    required String cargoId,
    required String pedidoId,
    required Alumno alumno,
    required ProductoEquipo producto,
    required int cantidad,
    required String fechaIso,
  }) {
    final total = producto.precioCentavos * cantidad;
    return CargoCuenta(
      id: cargoId,
      academiaId: academia.id,
      tutorId: alumno.tutorId,
      alumnoId: alumno.id,
      tipo: TipoCargo.equipo,
      concepto:
          '${producto.nombre} Talla ${producto.talla} x$cantidad · ${alumno.nombre}',
      subtotalCentavos: total,
      totalCentavos: total,
      saldoCentavos: total,
      fechaVencimientoIso: _diaLocal(fechaIso),
      referenciaOrigenId: pedidoId,
      estado: EstadoCargo.pendiente,
    );
  }

  CargoCuenta _cargoDeTorneo({
    required String cargoId,
    required String inscripcionId,
    required Alumno alumno,
    required Torneo torneo,
  }) {
    final cuota = precioTorneoDe(alumno, torneo);
    return CargoCuenta(
      id: cargoId,
      academiaId: academia.id,
      tutorId: alumno.tutorId,
      alumnoId: alumno.id,
      tipo: TipoCargo.torneo,
      concepto: _conceptoConCuota(
        'Inscripción ${torneo.nombre} · ${alumno.nombre}',
        alumno.cuotaTorneoCentavosOpcional,
      ),
      subtotalCentavos: cuota,
      totalCentavos: cuota,
      saldoCentavos: cuota,
      fechaVencimientoIso: torneo.fechaLimiteInscripcionIso,
      referenciaOrigenId: inscripcionId,
      estado: cuota == 0 ? EstadoCargo.pagado : EstadoCargo.pendiente,
    );
  }

  /// Cambios que tocan el mismo registro, aunque se llamen distinto.
  static String _claveEntidad(String tipoOperacion, String entidadId) {
    const grupos = <String, String>{
      'REGISTRAR_CARGO': 'CARGO',
      'GENERAR_CARGO_MENSUALIDAD': 'CARGO',
      'APLICAR_RECARGO_MORA': 'CARGO',
      'ANULAR_CARGO': 'CARGO',
      'REGISTRAR_ALUMNO': 'ALUMNO',
      'ACTUALIZAR_ALUMNO': 'ALUMNO',
      'GUARDAR_GRADO': 'GRADO',
      'GUARDAR_GRADO_CINTA': 'GRADO',
      'ELIMINAR_GRADO': 'GRADO',
      'GUARDAR_EVENTO_CALENDARIO': 'EVENTO',
      'ELIMINAR_EVENTO_CALENDARIO': 'EVENTO',
      'CREAR_CONVOCATORIA_EXAMEN': 'EXAMEN',
      'ORGANIZAR_BLOQUES_EXAMEN': 'EXAMEN',
      'CAMBIAR_DATOS_EXAMEN': 'EXAMEN',
      'ACTUALIZAR_INSCRIPCION_EXAMEN': 'INSCRIPCION',
      'INVITAR_EXAMEN': 'INSCRIPCION',
      'PRESENCIA_EXAMEN': 'INSCRIPCION',
    };
    return '${grupos[tipoOperacion] ?? tipoOperacion}/$entidadId';
  }

  /// Lo que este mismo aparato mandó y el servidor le regresa: ya está aplicado.
  ///
  /// Con un prefijo que dio el servidor nadie más lo usa, así que basta el
  /// prefijo (la cola solo guarda los últimos enviados). Con el de la academia
  /// otro aparato podría usar el mismo, y se revisa la cola.
  ///
  /// Si dos aparatos llegaron a usar el mismo id para cosas distintas, el
  /// servidor guarda el segundo como `id~huella`: se compara el contenido.
  bool _esCambioPropio(CambioRemoto c) {
    final base = c.id.split('~').first;
    final mio = colaOutbox.where((e) => e.id == base).firstOrNull;
    if (mio != null) {
      return mio.tipoOperacion == c.tipoOperacion &&
          mio.entidadId == c.entidadId &&
          mio.creadoEnIso == c.creadoEnIso;
    }
    return base == c.id &&
        prefijoAparatoOpcional != null &&
        c.id.startsWith('outbox-$prefijoAparato-');
  }

  static const Set<String> _rolesDeRecepcion = <String>{'dueno', 'recepcion'};

  /// Cobros, alumnos y gastos solo los manda otra computadora o tablet de
  /// recepción, nunca un celular de familia o de instructor.
  static void _soloDeRecepcion(CambioRemoto c) {
    if (!_rolesDeRecepcion.contains(c.rolOrigen)) {
      throw StateError('ese cambio solo lo puede mandar recepción');
    }
  }

  /// El último que llega gana: el servidor los entrega en el orden en que los
  /// recibió.
  static void _reemplazarOAgregar<T>(
    List<T> lista,
    T nuevo,
    String Function(T) idDe,
  ) {
    final idx = lista.indexWhere((x) => idDe(x) == idDe(nuevo));
    if (idx >= 0) {
      lista[idx] = nuevo;
    } else {
      lista.add(nuevo);
    }
  }

  /// Un cargo que llega de otro aparato. Lo pagado no se copia: se vuelve a
  /// sumar de los tickets vigentes de aquí, para que un abono hecho en este
  /// aparato no se pierda.
  void _aplicarCargoRemoto(CargoCuenta cargo) {
    // Un cargo anulado no revive porque otro aparato le aplicó un recargo.
    if (cargos.any((c) => c.id == cargo.id && c.estado == EstadoCargo.cancelado)) {
      return;
    }
    _reemplazarOAgregar(cargos, cargo, (c) => c.id);
    _recalcularPagosDeCargo(cargo.id);
  }

  void _aplicarAnulacionRemota(CargoCuenta anulado) {
    final pagado = tickets.where((t) => !t.cancelado).any(
          (t) => t.lineas.any((l) => l.cargoId == anulado.id),
        );
    if (pagado) {
      throw StateError('ese cargo ya se cobró aquí; cancela primero su recibo');
    }
    _reemplazarOAgregar(cargos, anulado, (c) => c.id);
  }

  /// Un ticket cobrado en otro aparato. Un ticket nunca se descarta: el dinero
  /// ya se recibió. Si con él se paga de más (dos cajas cobraron lo mismo sin
  /// internet), se guarda igual y se avisa para devolver o abonar la diferencia.
  List<String> _aplicarTicketRemoto(TicketPago ticket) {
    if (tickets.any((t) => t.id == ticket.id)) return const <String>[];
    if (tickets.any((t) => t.folio == ticket.folio)) {
      throw StateError('ya hay otro ticket con el folio ${ticket.folio}');
    }
    // Llegó por el servidor: ya está en la nube.
    tickets.add(ticket.copyWith(sincronizadoNube: true));
    final avisos = <String>[];
    for (final linea in ticket.lineas) {
      final idx = cargos.indexWhere((c) => c.id == linea.cargoId);
      if (idx >= 0 && cargos[idx].estado == EstadoCargo.cancelado) {
        avisos.add(
          'El folio ${ticket.folio} cobró ${formatearMxn(linea.montoAbonadoCentavos)} de '
          '"${linea.concepto}", que ya se había anulado. Hay que devolverlo o abonarlo.',
        );
        continue;
      }
      final excedente = _recalcularPagosDeCargo(linea.cargoId);
      if (excedente > 0) {
        avisos.add(
          'El folio ${ticket.folio} pagó ${formatearMxn(excedente)} de más en '
          '"${linea.concepto}": otra caja ya lo había cobrado. Hay que devolverlo o abonarlo.',
        );
      }
    }
    promoverPendientesPagados(fechaIso: ticket.emitidoEnIso);
    return avisos;
  }

  List<String> _aplicarCancelacionTicketRemota(TicketPago cancelado) {
    final idx = tickets.indexWhere((t) => t.id == cancelado.id);
    if (idx < 0) {
      // Llegó la cancelación de un ticket que aquí nunca se vio: se guarda
      // cancelado para que el folio quede registrado.
      tickets.add(cancelado.copyWith(sincronizadoNube: true));
      return const <String>[];
    }
    if (tickets[idx].cancelado) return const <String>[];
    tickets[idx] = cancelado.copyWith(sincronizadoNube: tickets[idx].sincronizadoNube);
    for (final linea in cancelado.lineas) {
      _recalcularPagosDeCargo(linea.cargoId);
    }
    return const <String>[];
  }

  /// Vuelve a calcular lo pagado de un cargo con los tickets vigentes y ajusta
  /// su estado y el de su pedido de equipo. Devuelve cuánto se pagó de más.
  int _recalcularPagosDeCargo(String cargoId) {
    final idx = cargos.indexWhere((c) => c.id == cargoId);
    if (idx < 0) return 0;
    final cargo = cargos[idx];
    var pagado = 0;
    for (final t in tickets) {
      if (t.cancelado) continue;
      for (final l in t.lineas) {
        if (l.cargoId == cargoId) pagado += l.montoAbonadoCentavos;
      }
    }
    // Un cargo cancelado, o uno sin costo (examen gratis), se queda como está.
    if (cargo.estado == EstadoCargo.cancelado || cargo.totalCentavos == 0) {
      return 0;
    }
    final aplicado = math.min(pagado, cargo.totalCentavos);
    final saldo = cargo.totalCentavos - aplicado;
    final estado = aplicado == 0
        ? EstadoCargo.pendiente
        : (saldo == 0 ? EstadoCargo.pagado : EstadoCargo.abonadoParcial);
    cargos[idx] = cargo.copyWith(
      pagadoCentavos: aplicado,
      saldoCentavos: saldo,
      estado: estado,
    );
    for (var p = 0; p < pedidosEquipo.length; p++) {
      final pedido = pedidosEquipo[p];
      final esDeEsteCargo =
          pedido.cargoId == cargo.id || cargo.referenciaOrigenId == pedido.id;
      if (!esDeEsteCargo) continue;
      if (estado == EstadoCargo.pagado &&
          pedido.estadoEntrega == EstadoEntregaEquipo.pendientePago) {
        pedidosEquipo[p] =
            pedido.copyWith(estadoEntrega: EstadoEntregaEquipo.pagadoPendienteEntrega);
      } else if (estado != EstadoCargo.pagado &&
          pedido.estadoEntrega == EstadoEntregaEquipo.pagadoPendienteEntrega) {
        pedidosEquipo[p] =
            pedido.copyWith(estadoEntrega: EstadoEntregaEquipo.pendientePago);
      }
    }
    return pagado - aplicado;
  }

  /// Dos personas pueden mandar cambios con el mismo id.
  static String _claveDe(CambioRemoto c) => '${c.usuarioOrigen}/${c.id}';

  static String _motivoLegible(Object e) {
    if (e is! StateError && e is! ArgumentError && e is! UnsupportedError &&
        e is! Exception) {
      // Errores internos (tipos, nulos…): no dicen nada a quien los lee.
      return 'el cambio llegó con datos que no se entienden';
    }
    final texto = e.toString();
    for (final prefijo in <String>[
      'Bad state: ',
      'Invalid argument(s): ',
      'Unsupported operation: ',
      'ViolacionPrivacidadException: ',
    ]) {
      if (texto.startsWith(prefijo)) return texto.substring(prefijo.length);
    }
    return texto;
  }

  /// De la tablet solo se toma la evaluación; lo demás lo decide esta computadora.
  void _aplicarEvaluacionRemota(CambioRemoto cambio) {
    final idx = _indiceInscripcionExamen(cambio.entidadId);
    final insc = inscripcionesExamen[idx];
    final convocatoriaPayload = cambio.payload['convocatoriaId'];
    if (convocatoriaPayload != insc.convocatoriaId) {
      throw StateError('la calificación no corresponde al examen de ese alumno');
    }
    final alumnoPayload = cambio.payload['alumnoId'];
    if (alumnoPayload != null && alumnoPayload != insc.alumnoId) {
      throw StateError('la calificación era de otro alumno');
    }
    final cambioJson = cambio.payload['cambio'];
    final completa = cambio.payload['evaluacionOpcional'];
    if (cambioJson is! Map && completa is! Map) {
      throw StateError('la calificación llegó vacía');
    }
    if (insc.falto) {
      throw StateError('${obtenerAlumnoPorId(insc.alumnoId).nombreCompleto} está marcado como ausente');
    }
    final fecha = cambio.creadoEnIso;
    if (cambioJson is! Map) {
      // Desde Tatami llega la hoja completa del alumno, no solo un rubro.
      final hoja =
          EvaluacionExamen.fromJson(Map<String, dynamic>.from(completa as Map));
      final previa = insc.evaluacionOpcional;
      _guardarEvaluacionParcial(
        idx,
        EvaluacionExamen(
          calificaciones: <SeccionExamen, double>{
            ...?previa?.calificaciones,
            ...hoja.calificaciones,
          },
          notasPorSeccion: <SeccionExamen, String>{
            ...?previa?.notasPorSeccion,
            ...hoja.notasPorSeccion,
          },
          observaciones: hoja.observaciones.trim().isEmpty
              ? (previa?.observaciones ?? '')
              : hoja.observaciones,
          trazosSPenJsonOpcional:
              hoja.trazosSPenJsonOpcional ?? previa?.trazosSPenJsonOpcional,
          // Aprobar sin calificar es solo del dueño.
          dictamenManualOpcional: cambio.rolOrigen == 'dueno'
              ? hoja.dictamenManualOpcional
              : previa?.dictamenManualOpcional,
          evaluadoEnIso: fecha,
        ),
      );
      return;
    }
    // Se suma a lo que ya había: otra tablet o esta computadora pudieron
    // calificar otras secciones del mismo alumno.
    _guardarEvaluacionParcial(
      idx,
      (insc.evaluacionOpcional ?? EvaluacionExamen(evaluadoEnIso: fecha)).conCambio(
        Map<String, dynamic>.from(cambioJson),
        evaluadoEnIso: fecha,
      ),
    );
  }

  ResultadoFirmaBloque _aplicarFirmaRemota(CambioRemoto cambio) {
    final convocatoriaId = cambio.payload['convocatoriaId'];
    final bloque = cambio.payload['bloque'];
    final firmadoPor = cambio.payload['firmadoPor'];
    final firmadoEnIso = cambio.payload['firmadoEnIso'];
    if (convocatoriaId is! String ||
        bloque is! num ||
        firmadoPor is! String ||
        firmadoEnIso is! String) {
      throw StateError('la firma llegó incompleta');
    }
    final alumnos = cambio.payload['alumnos'];
    if (alumnos is Map) {
      for (final par in alumnos.entries) {
        final sigueIgual = inscripcionesExamen.any(
          (i) =>
              i.id == par.key &&
              i.alumnoId == par.value &&
              i.convocatoriaId == convocatoriaId,
        );
        if (!sigueIgual) {
          throw StateError('la firma era de un bloque con otros alumnos');
        }
      }
      // Quien entró al bloque después no subiría de grado con una firma de
      // alguien que no lo vio.
      final faltaVer = inscripcionesExamen.any((i) {
        if (i.convocatoriaId != convocatoriaId ||
            i.bloqueOpcional != bloque.toInt() ||
            i.falto ||
            alumnos.containsKey(i.id)) {
          return false;
        }
        final alumno = obtenerAlumnoPorId(i.alumnoId);
        return alumno.activo && !alumno.bloqueadoArco;
      });
      if (faltaVer) {
        throw StateError(
          'entraron alumnos al bloque $bloque después de que la tablet lo vio: '
          'hay que calificarlos y firmarlo otra vez',
        );
      }
    }
    return firmarBloqueExamen(
      convocatoriaId: convocatoriaId,
      bloque: bloque.toInt(),
      firmadoPor: firmadoPor,
      firmadoEnIso: firmadoEnIso,
    );
  }

  void _aplicarAsistenciaRemota(CambioRemoto cambio) {
    final alumnoId = cambio.payload['alumnoId'];
    final fechaDiaIso = cambio.payload['fechaDiaIso'];
    if (alumnoId is! String || fechaDiaIso is! String) {
      throw StateError('la asistencia llegó incompleta');
    }
    final estadoTexto = cambio.payload['estado'] as String?;
    final estado = estadoTexto == null
        ? EstadoAsistencia.presente
        : EstadoAsistencia.values.firstWhere(
            (e) => e.name == estadoTexto,
            orElse: () => EstadoAsistencia.presente,
          );
    final grupoId = cambio.payload['grupoIdOpcional'] as String?;
    final metodoTexto = cambio.payload['metodo'];
    final metodo = MetodoAsistencia.values.firstWhere(
      (m) => m.name == metodoTexto,
      orElse: () => MetodoAsistencia.manual,
    );
    final idxExistente = asistencias.indexWhere(
      (a) => a.alumnoId == alumnoId && a.fechaDiaIso == fechaDiaIso,
    );
    if (idxExistente >= 0) {
      final previa = asistencias[idxExistente];
      asistencias[idxExistente] = previa.copyWith(
        estado: estado,
        grupoIdOpcional: grupoId,
      );
      return;
    }
    if (estado != EstadoAsistencia.presente || grupoId != null) {
      final registro = Asistencia(
        id: (cambio.payload['id'] as String?) ?? _siguienteId('asist'),
        academiaId: academia.id,
        alumnoId: alumnoId,
        fechaDiaIso: fechaDiaIso,
        registradaEnIso:
            (cambio.payload['registradaEnIso'] as String?) ?? ahoraIso(),
        metodo: metodo,
        registradaPorUsuarioId: cambio.usuarioOrigen,
        estado: estado,
        grupoIdOpcional: grupoId,
      );
      asistencias.add(registro);
      return;
    }
    registrarAsistencia(
      alumnoId: alumnoId,
      fechaDiaIso: fechaDiaIso,
      metodo: metodo,
      registradaPorUsuarioId: cambio.usuarioOrigen,
      registradaEnIso: cambio.payload['registradaEnIso'] as String?,
    );
  }

  final List<InscripcionExamen> _promocionesRecientes = <InscripcionExamen>[];

  /// Quiénes subieron solos al pagar o al completarse, desde la última vez que
  /// se preguntó. La pantalla lo usa para avisar.
  List<InscripcionExamen> tomarPromocionesRecientes() {
    final r = List<InscripcionExamen>.of(_promocionesRecientes);
    _promocionesRecientes.clear();
    return r;
  }

  bool _aproboEnBloqueFirmado(InscripcionExamen insc) {
    final rubros = convocatoriasExamen
            .where((c) => c.id == insc.convocatoriaId)
            .firstOrNull
            ?.rubrosActivos ??
        SeccionExamen.values;
    return !insc.falto &&
        (insc.evaluacionOpcional?.aprobadoPara(rubros) ?? false) &&
        (_bloqueDeInscripcion(insc)?.firmado ?? false) &&
        _puedeSubir(insc);
  }

  /// Aprobaron en un bloque firmado y solo les falta pagar su examen.
  List<InscripcionExamen> pendientesDePagoExamen(String convocatoriaId) =>
      inscripcionesExamen
          .where((i) => i.convocatoriaId == convocatoriaId && _aproboEnBloqueFirmado(i))
          .toList();

  /// Sube de grado a quienes ya habían aprobado en un bloque firmado y acaban de
  /// liquidar su examen. Se llama sola después de cada cobro.
  List<InscripcionExamen> promoverPendientesPagados({required String fechaIso}) {
    final subieron = <InscripcionExamen>[];
    for (final insc in inscripcionesExamen.toList()) {
      if (!convocatoriasExamen.any((c) => c.id == insc.convocatoriaId)) continue;
      if (!_aproboEnBloqueFirmado(insc)) continue;
      final pagado = cargos.any(
        (c) => c.id == insc.cargoId && c.estado == EstadoCargo.pagado,
      );
      if (!pagado) continue;
      subieron.add(
        promoverPendienteDePagoExamen(
          inscripcionExamenId: insc.id,
          fechaIso: fechaIso,
        ),
      );
    }
    return subieron;
  }

  /// Para quien aprobó en un bloque ya firmado pero debía su derecho a examen:
  /// una vez pagado, sube de grado.
  InscripcionExamen promoverPendienteDePagoExamen({
    required String inscripcionExamenId,
    required String fechaIso,
  }) {
    final insc = inscripcionesExamen[_indiceInscripcionExamen(inscripcionExamenId)];
    final bloque = _bloqueDeInscripcion(insc);
    if (bloque == null || !bloque.firmado) {
      throw StateError('El bloque de este alumno todavía no se firma.');
    }
    final rubros = convocatoriasExamen
            .where((c) => c.id == insc.convocatoriaId)
            .firstOrNull
            ?.rubrosActivos ??
        SeccionExamen.values;
    final ev = insc.evaluacionOpcional;
    if (ev == null || !ev.aprobadoPara(rubros)) {
      throw StateError('Este alumno no aprobó el examen.');
    }
    final cargo = cargos.firstWhere(
      (c) => c.id == insc.cargoId,
      orElse: () => throw StateError('Cargo de examen no encontrado: ${insc.cargoId}'),
    );
    if (cargo.estado != EstadoCargo.pagado) {
      throw StateError('El derecho a examen todavía tiene saldo pendiente.');
    }
    if (yaSubioConExamen(insc)) {
      throw StateError('Este alumno ya subió de grado con este examen.');
    }
    if (!_promoverPorExamen(insc, fechaIso)) {
      throw StateError(
        'El grado del alumno cambió después de inscribirse o ya no está activo.',
      );
    }
    _promocionesRecientes.add(insc);
    _encolarOutbox(
      tipoOperacion: 'PROMOVER_PENDIENTE_EXAMEN',
      entidadId: insc.id,
      payload: <String, dynamic>{
        'convocatoriaId': insc.convocatoriaId,
        'inscripcionId': insc.id,
      },
      fechaIso: fechaIso,
    );
    return insc;
  }

  // ===========================================================================
  // M5 · EQUIPO E INVENTARIO DEL DOJANG
  // ===========================================================================

  /// Alta o cambio de un artículo desde Recepción › Equipo. Sin [productoId]
  /// es nuevo.
  ProductoEquipo guardarProductoEquipo({
    String? productoId,
    required String nombre,
    required CategoriaEquipo categoria,
    required String talla,
    required int precioCentavos,
    required int existencias,
    bool activo = true,
  }) {
    final limpio = nombre.trim();
    if (limpio.isEmpty) throw ArgumentError('Escribe el nombre del artículo.');
    final tallaLimpia = talla.trim().isEmpty ? 'Única' : talla.trim();
    final repetido = productosEquipo.any(
      (p) =>
          p.id != productoId &&
          p.nombre.toLowerCase() == limpio.toLowerCase() &&
          p.talla.toLowerCase() == tallaLimpia.toLowerCase(),
    );
    if (repetido) {
      throw ArgumentError('Ya existe "$limpio" en talla $tallaLimpia. Edítalo en la lista.');
    }
    return agregarProductoEquipo(
      ProductoEquipo(
        id: productoId ?? _siguienteId('prod'),
        academiaId: academia.id,
        nombre: limpio,
        categoria: categoria,
        talla: tallaLimpia,
        precioCentavos: precioCentavos,
        existencias: existencias,
        activo: activo,
      ),
    );
  }

  ProductoEquipo agregarProductoEquipo(ProductoEquipo producto) {
    final index = productosEquipo.indexWhere((p) => p.id == producto.id);
    if (index >= 0) {
      productosEquipo[index] = producto;
    } else {
      productosEquipo.add(producto);
    }
    _encolarOutbox(
      tipoOperacion: 'GUARDAR_PRODUCTO_EQUIPO',
      entidadId: producto.id,
      payload: producto.toJson(),
    );
    return producto;
  }

  /// Crea un pedido de uniforme/equipo, descuenta las existencias del
  /// inventario y genera el cargo vinculado en el estado de cuenta familiar.
  PedidoEquipo crearPedidoEquipo({
    required String alumnoId,
    required String productoId,
    int cantidad = 1,
    String? creadoEnIso,
  }) {
    if (cantidad <= 0) {
      throw ArgumentError.value(cantidad, 'cantidad', 'Debe ser >= 1.');
    }
    final alumno = obtenerAlumnoPorId(alumnoId);
    if (!alumno.activo || alumno.bloqueadoArco) {
      throw StateError('El alumno está inactivo o bloqueado por ARCO.');
    }
    final idxProd = productosEquipo.indexWhere((p) => p.id == productoId);
    if (idxProd < 0) {
      throw ArgumentError('Producto no encontrado: $productoId');
    }
    final producto = productosEquipo[idxProd];
    if (!producto.activo) {
      throw StateError('El artículo ${producto.nombre} no está activo.');
    }
    if (producto.existencias < cantidad) {
      throw StateError(
        'Existencias insuficientes para ${producto.nombre} (${producto.talla}). Disponible: ${producto.existencias}, solicitado: $cantidad.',
      );
    }

    productosEquipo[idxProd] = producto.copyWith(
      existencias: producto.existencias - cantidad,
    );

    final fechaPedido = creadoEnIso ?? ahoraIso();
    final total = producto.precioCentavos * cantidad;
    final pedidoId = _siguienteId('ped-eq');
    final cargoId = _siguienteId('cargo');

    final cargo = _cargoDePedido(
      cargoId: cargoId,
      pedidoId: pedidoId,
      alumno: alumno,
      producto: producto,
      cantidad: cantidad,
      fechaIso: fechaPedido,
    );
    cargos.add(cargo);

    final pedido = PedidoEquipo(
      id: pedidoId,
      academiaId: academia.id,
      alumnoId: alumno.id,
      tutorId: alumno.tutorId,
      productoId: producto.id,
      nombreProductoSnapshot: producto.nombre,
      tallaSnapshot: producto.talla,
      cantidad: cantidad,
      precioUnitarioCentavos: producto.precioCentavos,
      totalCentavos: total,
      cargoId: cargo.id,
      estadoEntrega: EstadoEntregaEquipo.pendientePago,
      creadoEnIso: fechaPedido,
    );
    pedidosEquipo.add(pedido);

    _encolarOutbox(
      tipoOperacion: 'CREAR_PEDIDO_EQUIPO',
      entidadId: pedido.id,
      payload: <String, dynamic>{...pedido.toJson(), 'cargo': cargo.toJson()},
      fechaIso: fechaPedido,
    );
    return pedido;
  }

  /// Marca un [PedidoEquipo] como entregado físicamente en mostrador.
  ///
  /// Regla estricta: solo puede entregarse si su estado es
  /// [EstadoEntregaEquipo.pagadoPendienteEntrega] y el cargo está 100% pagado.
  PedidoEquipo entregarPedidoEquipo({
    required String pedidoId,
    String? entregadoEnIso,
  }) {
    final idxPedido = pedidosEquipo.indexWhere((p) => p.id == pedidoId);
    if (idxPedido < 0) {
      throw ArgumentError('Pedido de equipo no encontrado: $pedidoId');
    }
    final pedido = pedidosEquipo[idxPedido];
    if (pedido.estadoEntrega == EstadoEntregaEquipo.entregado) {
      throw StateError('El pedido $pedidoId ya fue entregado anteriormente.');
    }

    final cargo = cargos.firstWhere(
      (c) => c.id == pedido.cargoId,
      orElse: () =>
          throw StateError('Cargo vinculado no encontrado: ${pedido.cargoId}'),
    );

    if (!cargo.estaLiquidado ||
        pedido.estadoEntrega != EstadoEntregaEquipo.pagadoPendienteEntrega) {
      throw StateError(
        'No se puede entregar el artículo ${pedido.nombreProductoSnapshot} porque presenta un saldo pendiente de ${formatearMxn(cargo.saldoCentavos)}.',
      );
    }

    final fechaEntrega = entregadoEnIso ?? ahoraIso();
    final entregado = pedido.copyWith(
      estadoEntrega: EstadoEntregaEquipo.entregado,
      entregadoEnIsoOpcional: fechaEntrega,
    );
    pedidosEquipo[idxPedido] = entregado;

    _encolarOutbox(
      tipoOperacion: 'ENTREGAR_PEDIDO_EQUIPO',
      entidadId: entregado.id,
      payload: entregado.toJson(),
      fechaIso: fechaEntrega,
    );
    return entregado;
  }

  // ===========================================================================
  // M6 · TORNEOS, RESPONSIVAS DIGITALES E INTEROPERABILIDAD CUPA (D-12)
  // ===========================================================================

  /// Alta o cambio de un torneo desde Tatami › Torneos. Sin [torneoId] es nuevo.
  Torneo guardarTorneo({
    String? torneoId,
    required String nombre,
    required String sede,
    required String fechaEventoIso,
    required String fechaLimiteInscripcionIso,
    required int cuotaCentavos,
    bool abierto = true,
  }) {
    if (nombre.trim().isEmpty) throw ArgumentError('Escribe el nombre del torneo.');
    if (sede.trim().isEmpty) throw ArgumentError('Escribe la sede del torneo.');
    if (fechaLimiteInscripcionIso.compareTo(fechaEventoIso) > 0) {
      throw ArgumentError('La fecha límite no puede ser después del torneo.');
    }
    return crearTorneo(
      Torneo(
        id: torneoId ?? _siguienteId('torneo'),
        academiaId: academia.id,
        nombre: nombre.trim(),
        sede: sede.trim(),
        fechaEventoIso: fechaEventoIso,
        fechaLimiteInscripcionIso: fechaLimiteInscripcionIso,
        cuotaCentavos: cuotaCentavos,
        abierto: abierto,
      ),
    );
  }

  Torneo crearTorneo(Torneo torneo) {
    final index = torneos.indexWhere((t) => t.id == torneo.id);
    if (index >= 0) {
      torneos[index] = torneo;
    } else {
      torneos.add(torneo);
    }
    _encolarOutbox(
      tipoOperacion: 'CREAR_TORNEO',
      entidadId: torneo.id,
      payload: torneo.toJson(),
    );
    return torneo;
  }

  /// Inscribe a un alumno a un [Torneo] exigiendo la aceptación digital de la
  /// carta responsiva del padre/tutor y generando el cargo en caja.
  InscripcionTorneo inscribirAlumnoTorneo({
    required String torneoId,
    required String alumnoId,
    required ModalidadTorneo modalidad,
    required double pesoKgRegistrado,
    required String categoriaDivision,
    required bool responsivaTutorAceptada,
    String? responsivaAceptadaEnIso,
  }) {
    if (!responsivaTutorAceptada) {
      throw ViolacionPrivacidadException(
        'Es obligatoria la aceptación digital de la carta responsiva del padre o tutor para inscribir al alumno al torneo.',
      );
    }
    if (pesoKgRegistrado.isNaN || pesoKgRegistrado <= 0) {
      throw ArgumentError('El peso debe ser mayor a 0.');
    }
    final torneo = torneos.firstWhere(
      (t) => t.id == torneoId,
      orElse: () => throw ArgumentError('Torneo no encontrado: $torneoId'),
    );
    if (!torneo.abierto) {
      throw StateError(
        'Las inscripciones para el torneo ${torneo.nombre} están cerradas.',
      );
    }

    final idxAlumno = alumnos.indexWhere((a) => a.id == alumnoId);
    if (idxAlumno < 0) {
      throw ArgumentError('Alumno no encontrado: $alumnoId');
    }
    final alumno = alumnos[idxAlumno];
    if (!alumno.activo || alumno.bloqueadoArco) {
      throw StateError('El alumno está inactivo o bloqueado por ARCO.');
    }
    if (inscripcionesTorneo.any(
      (i) => i.torneoId == torneoId && i.alumnoId == alumnoId,
    )) {
      throw StateError(
        'El alumno $alumnoId ya está inscrito en el torneo $torneoId.',
      );
    }

    final fechaResp = responsivaAceptadaEnIso ?? ahoraIso();
    final inscripcionId = _siguienteId('insc-tor');
    final cargoId = _siguienteId('cargo');
    final inscripcion = InscripcionTorneo(
      id: inscripcionId,
      torneoId: torneoId,
      alumnoId: alumno.id,
      tutorId: alumno.tutorId,
      modalidad: modalidad,
      pesoKgRegistrado: pesoKgRegistrado,
      gradoIdAlInscribir: alumno.gradoActualId,
      categoriaDivision: categoriaDivision,
      responsivaTutorAceptada: responsivaTutorAceptada,
      responsivaAceptadaEnIso: fechaResp,
      cargoId: cargoId,
      medalla: MedallaTorneo.ninguna,
      notasResultado: '',
    );
    final cargo = _cargoDeTorneo(
      cargoId: cargoId,
      inscripcionId: inscripcionId,
      alumno: alumno,
      torneo: torneo,
    );

    alumnos[idxAlumno] = alumno.copyWith(pesoKgOpcional: pesoKgRegistrado);
    cargos.add(cargo);
    inscripcionesTorneo.add(inscripcion);

    _encolarOutbox(
      tipoOperacion: 'INSCRIBIR_ALUMNO_TORNEO',
      entidadId: inscripcion.id,
      payload: <String, dynamic>{...inscripcion.toJson(), 'cargo': cargo.toJson()},
      fechaIso: fechaResp,
    );
    return inscripcion;
  }

  InscripcionTorneo registrarMedallaTorneo({
    required String inscripcionTorneoId,
    required MedallaTorneo medalla,
    String notasResultado = '',
  }) {
    final idx =
        inscripcionesTorneo.indexWhere((i) => i.id == inscripcionTorneoId);
    if (idx < 0) {
      throw ArgumentError(
        'Inscripción a torneo no encontrada: $inscripcionTorneoId',
      );
    }
    final actualizada = inscripcionesTorneo[idx].copyWith(
      medalla: medalla,
      notasResultado: notasResultado,
    );
    inscripcionesTorneo[idx] = actualizada;
    _encolarOutbox(
      tipoOperacion: 'REGISTRAR_MEDALLA_TORNEO',
      entidadId: actualizada.id,
      payload: actualizada.toJson(),
    );
    return actualizada;
  }

  List<Map<String, dynamic>> _competidoresConfirmadosCupa(String torneoId) {
    final resultado = <Map<String, dynamic>>[];
    for (final insc in inscripcionesTorneo) {
      if (insc.torneoId != torneoId || !insc.responsivaTutorAceptada) {
        continue;
      }
      final cargoMatch = cargos.where((c) => c.id == insc.cargoId);
      if (cargoMatch.isEmpty || !cargoMatch.first.estaLiquidado) {
        continue;
      }
      final alumnoMatch = alumnos.where(
        (a) => a.id == insc.alumnoId && !a.bloqueadoArco,
      );
      if (alumnoMatch.isEmpty) {
        continue;
      }
      final alumno = alumnoMatch.first;
      final grado = obtenerGradoPorId(insc.gradoIdAlInscribir);

      resultado.add(<String, dynamic>{
        'inscripcion_id': insc.id,
        'alumno_id': alumno.id,
        'nombre_display': alumno.nombreCompleto,
        'club': academia.nombre,
        'rama': alumno.sexoRama.name,
        'fecha_nacimiento': alumno.fechaNacimientoIso,
        'peso_kg': insc.pesoKgRegistrado,
        'codigo_grado': grado.codigo,
        'grado_cinta': grado.nombre,
        'modalidad': insc.modalidad.name,
        'categoria_division': insc.categoriaDivision,
      });
    }
    return resultado;
  }

  /// Exporta en JSON estándar (`cupa-torneo-roster-v1`, D-12) únicamente a los
  /// competidores inscritos al [torneoId] que tienen **responsiva del tutor
  /// aceptada** y **cuota 100% pagada**.
  String exportarInscritosTorneoCupaJson(String torneoId) {
    final torneo = torneos.firstWhere(
      (t) => t.id == torneoId,
      orElse: () => throw ArgumentError('Torneo no encontrado: $torneoId'),
    );
    final competidores = _competidoresConfirmadosCupa(torneoId);
    final payload = <String, dynamic>{
      'formato': 'cupa-torneo-roster-v1',
      'academia_id': academia.id,
      'academia_nombre': academia.nombre,
      'torneo_id': torneo.id,
      'torneo_nombre': torneo.nombre,
      'fecha_evento': torneo.fechaEventoIso,
      'total_competidores': competidores.length,
      'competidores': competidores,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Exporta en CSV estándar (D-12) únicamente a los competidores inscritos al
  /// [torneoId] con responsiva del tutor aceptada y cuota pagada.
  String exportarInscritosTorneoCupaCsv(String torneoId) {
    torneos.firstWhere(
      (t) => t.id == torneoId,
      orElse: () => throw ArgumentError('Torneo no encontrado: $torneoId'),
    );
    final competidores = _competidoresConfirmadosCupa(torneoId);
    final buffer = StringBuffer();
    buffer.writeln(
      'alumno_id,nombre_display,club,rama,fecha_nacimiento,peso_kg,codigo_grado,grado_cinta,modalidad,categoria_division',
    );
    for (final c in competidores) {
      buffer.writeln(
        '${_escaparCsv(c['alumno_id'].toString())},'
        '${_escaparCsv(c['nombre_display'].toString())},'
        '${_escaparCsv(c['club'].toString())},'
        '${_escaparCsv(c['rama'].toString())},'
        '${_escaparCsv(c['fecha_nacimiento'].toString())},'
        '${c['peso_kg']},'
        '${_escaparCsv(c['codigo_grado'].toString())},'
        '${_escaparCsv(c['grado_cinta'].toString())},'
        '${_escaparCsv(c['modalidad'].toString())},'
        '${_escaparCsv(c['categoria_division'].toString())}',
      );
    }
    return buffer.toString().trimRight();
  }

  // ===========================================================================
  // DERECHOS ARCO (LFPDPPP 2025 · ACCESO, PORTABILIDAD Y CANCELACIÓN)
  // ===========================================================================

  /// Derecho de Acceso y Portabilidad ARCO: exporta el expediente íntegro de
  /// una familia ([tutorId]) en formato JSON estructurado y deja rastro en la
  /// bitácora de auditoría.
  String exportarExpedienteArcoJson(
    String tutorId, {
    String ejecutadoPorId = 'dueno-1',
    RolUsuario rolEjecutor = RolUsuario.dueno,
    String? fechaIso,
  }) {
    final permitido = rolEjecutor == RolUsuario.dueno ||
        (rolEjecutor == RolUsuario.tutor && ejecutadoPorId == tutorId);
    if (!permitido) {
      throw StateError(
        'Solo el rol Dueño o el propio Tutor titular pueden exportar el expediente ARCO.',
      );
    }
    final tutor = obtenerTutorPorId(tutorId);
    final hijos = alumnos.where((a) => a.tutorId == tutorId).toList();
    final idsHijos = hijos.map((h) => h.id).toSet();

    final asistenciasFamilia =
        asistencias.where((a) => idsHijos.contains(a.alumnoId)).toList();
    final historialFamilia =
        historialGrados.where((h) => idsHijos.contains(h.alumnoId)).toList();
    final examenesFamilia =
        inscripcionesExamen.where((e) => idsHijos.contains(e.alumnoId)).toList();
    final pedidosFamilia =
        pedidosEquipo.where((p) => idsHijos.contains(p.alumnoId)).toList();
    final torneosFamilia =
        inscripcionesTorneo.where((t) => idsHijos.contains(t.alumnoId)).toList();
    final cargosFamilia =
        cargos.where((c) => c.tutorId == tutorId || idsHijos.contains(c.alumnoId)).toList();
    final ticketsFamilia =
        tickets.where((t) => t.tutorId == tutorId).toList();

    final fechaExportacion = fechaIso ?? ahoraIso();
    _registrarBitacora(
      actorUsuarioId: ejecutadoPorId,
      rolActor: rolEjecutor,
      accion: 'EXPORTACION_EXPEDIENTE_ARCO',
      entidad: 'tutores',
      registroId: tutorId,
      detalle:
          'Exportación ARCO de tutor ${tutor.id} con ${hijos.length} alumno(s) vinculado(s).',
      fechaIso: fechaExportacion,
    );
    _encolarOutbox(
      tipoOperacion: 'EXPORTAR_EXPEDIENTE_ARCO',
      entidadId: tutorId,
      payload: <String, dynamic>{
        'tutorId': tutorId,
        'ejecutadoPorId': ejecutadoPorId,
        'rolEjecutor': rolEjecutor.name,
      },
      fechaIso: fechaExportacion,
    );

    final expediente = <String, dynamic>{
      'marco_legal': 'LFPDPPP 2025 · Derecho de Acceso y Portabilidad ARCO',
      'academia_responsable': academia.nombre,
      'exportado_en_iso': fechaExportacion,
      'tutor': tutor.toJson(),
      'alumnos': hijos.map((h) => h.toJson()).toList(),
      'asistencias': asistenciasFamilia.map((a) => a.toJson()).toList(),
      'historial_grados': historialFamilia.map((h) => h.toJson()).toList(),
      'examenes': examenesFamilia.map((e) => e.toJson()).toList(),
      'pedidos_equipo': pedidosFamilia.map((p) => p.toJson()).toList(),
      'torneos': torneosFamilia.map((t) => t.toJson()).toList(),
      'cargos_cuenta': cargosFamilia.map((c) => c.toJson()).toList(),
      'tickets_pago': ticketsFamilia.map((t) => t.toJson()).toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(expediente);
  }

  /// Derecho de Cancelación ARCO:
  /// 1. Purga datos sensibles de salud (`tipoSangreOpcional`, `alergiasCuidadosOpcional`)
  ///    y contacto de emergencia.
  /// 2. Bloquea el expediente (`bloqueadoArco = true`, `activo = false`) y
  ///    anonimiza nombres identificables.
  /// 3. Disocia los folios contables históricos (`CargoCuenta` y `TicketPago`)
  ///    reemplazando referencias personales por `'ANONIMIZADO-ARCO'` sin alterar
  ///    la suma del corte de caja (`totalPagadoCentavos`).
  void ejecutarBajaArcoTutorOAlumno({
    String? alumnoId,
    String? tutorId,
    required String ejecutadoPorId,
    RolUsuario rolEjecutor = RolUsuario.dueno,
    String? ejecutadoEnIso,
  }) {
    if (rolEjecutor != RolUsuario.dueno) {
      throw StateError(
        'Solo el rol Dueño puede ejecutar una baja y cancelación ARCO.',
      );
    }
    if (alumnoId == null && tutorId == null) {
      throw ArgumentError(
        'Debe proporcionar alumnoId o tutorId para ejecutar la baja ARCO.',
      );
    }

    final idsAlumnosAfectados = <String>{};
    if (alumnoId != null) {
      idsAlumnosAfectados.add(alumnoId);
    }
    if (tutorId != null) {
      for (final al in alumnos.where((a) => a.tutorId == tutorId)) {
        idsAlumnosAfectados.add(al.id);
      }
    }

    final nombresOriginalesAlumnos = <String>{};
    for (var i = 0; i < alumnos.length; i++) {
      final actual = alumnos[i];
      if (idsAlumnosAfectados.contains(actual.id)) {
        nombresOriginalesAlumnos.add(actual.nombreCompleto);
        alumnos[i] = actual.copyWith(
          nombre: 'REGISTRO CANCELADO',
          apellidos: 'ARCO',
          activo: false,
          bloqueadoArco: true,
          limpiarPeso: true,
          limpiarTipoSangre: true,
          limpiarAlergias: true,
          limpiarTelefonoEmergencia: true,
        );
      }
    }

    // Disociación de cargos históricos o cancelación de saldos futuros.
    for (var i = 0; i < cargos.length; i++) {
      final cargo = cargos[i];
      final afectaAlumno =
          cargo.alumnoId != null && idsAlumnosAfectados.contains(cargo.alumnoId);
      final afectaTutor = tutorId != null && cargo.tutorId == tutorId;
      if (afectaAlumno || afectaTutor) {
        final esAbonoParcial =
            cargo.pagadoCentavos > 0 && cargo.saldoCentavos > 0;
        cargos[i] = cargo.copyWith(
          tutorId: tutorId != null ? 'ANONIMIZADO-ARCO' : cargo.tutorId,
          limpiarAlumnoId: afectaAlumno,
          concepto: 'CONCEPTO DISOCIADO ARCO #${cargo.id}',
          totalCentavos:
              esAbonoParcial ? cargo.pagadoCentavos : cargo.totalCentavos,
          saldoCentavos: 0,
          estado: cargo.pagadoCentavos == 0
              ? EstadoCargo.cancelado
              : EstadoCargo.pagado,
        );
      }
    }

    // Saneamiento de payloads previos en colaOutbox para alumnos/tutor dados de baja ARCO.
    for (var i = 0; i < colaOutbox.length; i++) {
      final ev = colaOutbox[i];
      final afectaAlumnoOutbox = idsAlumnosAfectados.contains(ev.entidadId) ||
          idsAlumnosAfectados.contains(ev.payload['id']) ||
          idsAlumnosAfectados.contains(ev.payload['alumnoId']);
      final afectaTutorOutbox = tutorId != null &&
          (ev.entidadId == tutorId ||
              ev.payload['id'] == tutorId ||
              ev.payload['tutorId'] == tutorId);
      if (afectaAlumnoOutbox || afectaTutorOutbox) {
        final nuevoPayload = Map<String, dynamic>.from(ev.payload);
        if (afectaAlumnoOutbox) {
          if (nuevoPayload.containsKey('tipoSangreOpcional')) {
            nuevoPayload['tipoSangreOpcional'] = null;
          }
          if (nuevoPayload.containsKey('alergiasCuidadosOpcional')) {
            nuevoPayload['alergiasCuidadosOpcional'] = null;
          }
          if (nuevoPayload.containsKey('telefonoEmergenciaOpcional')) {
            nuevoPayload['telefonoEmergenciaOpcional'] = null;
          }
          if (nuevoPayload.containsKey('pesoKgOpcional')) {
            nuevoPayload['pesoKgOpcional'] = null;
          }
          if (nuevoPayload.containsKey('nombre')) {
            nuevoPayload['nombre'] = 'REGISTRO CANCELADO ARCO';
          }
          if (nuevoPayload.containsKey('apellidos')) {
            nuevoPayload['apellidos'] = 'ARCO';
          }
        }
        if (afectaTutorOutbox) {
          if (nuevoPayload.containsKey('nombreCompleto')) {
            nuevoPayload['nombreCompleto'] = 'TUTOR CANCELADO ARCO';
          }
          if (nuevoPayload.containsKey('telefonoWhatsapp')) {
            nuevoPayload['telefonoWhatsapp'] = '0000000000';
          }
          if (nuevoPayload.containsKey('correo')) {
            nuevoPayload['correo'] = 'cancelado.arco@anonimo.local';
          }
        }
        colaOutbox[i] = EventoOutbox(
          id: ev.id,
          academiaId: ev.academiaId,
          tipoOperacion: ev.tipoOperacion,
          entidadId: ev.entidadId,
          creadoEnIso: ev.creadoEnIso,
          payload: nuevoPayload,
          sincronizado: ev.sincronizado,
        );
      }
    }

    // Disociación irreversible de folios de tickets conservando intactos los montos.
    final idsCargosAlumnos = cargos
        .where((c) => c.concepto.startsWith('CONCEPTO DISOCIADO ARCO'))
        .map((c) => c.id)
        .toSet();

    for (var i = 0; i < tickets.length; i++) {
      final ticket = tickets[i];
      final afectaTutor = tutorId != null && ticket.tutorId == tutorId;
      final afectaLinea = ticket.lineas.any(
        (l) =>
            idsCargosAlumnos.contains(l.cargoId) ||
            nombresOriginalesAlumnos.contains(l.alumnoNombre),
      );
      if (afectaTutor || afectaLinea) {
        final lineasAnonimizadas = ticket.lineas.map((l) {
          if (afectaTutor ||
              idsCargosAlumnos.contains(l.cargoId) ||
              nombresOriginalesAlumnos.contains(l.alumnoNombre)) {
            return l.copyWith(
              alumnoNombre: 'REGISTRO CANCELADO ARCO #${ticket.folio}',
            );
          }
          return l;
        }).toList();

        tickets[i] = ticket.copyWith(
          tutorId: afectaTutor ? 'ANONIMIZADO-ARCO' : ticket.tutorId,
          lineas: lineasAnonimizadas,
        );
      }
    }

    if (tutorId != null) {
      final idxTutor = tutores.indexWhere((t) => t.id == tutorId);
      if (idxTutor >= 0) {
        tutores[idxTutor] = tutores[idxTutor].copyWith(
          nombreCompleto: 'TUTOR CANCELADO ARCO',
          telefonoWhatsapp: '0000000000',
          correo: 'cancelado.arco@anonimo.local',
          bloqueadoArco: true,
          consentimiento: tutores[idxTutor].consentimiento.copyWith(
                consentimientoSaludExpreso: false,
                consentimientoFotoInterna: false,
                consentimientoPromociones: false,
              ),
        );
      }
    }

    final registroObjetivo = tutorId ?? alumnoId!;
    _registrarBitacora(
      actorUsuarioId: ejecutadoPorId,
      rolActor: rolEjecutor,
      accion: 'BAJA_CANCELACION_ARCO',
      entidad: tutorId != null ? 'tutores' : 'alumnos',
      registroId: registroObjetivo,
      detalle:
          'Bloqueo ARCO, purga de datos médicos y disociación contable sin alterar suma de caja.',
      fechaIso: ejecutadoEnIso,
    );
    _encolarOutbox(
      tipoOperacion: 'EJECUTAR_BAJA_ARCO',
      entidadId: registroObjetivo,
      payload: <String, dynamic>{
        'alumnoId': alumnoId,
        'tutorId': tutorId,
        'ejecutadoPorId': ejecutadoPorId,
      },
      fechaIso: ejecutadoEnIso,
    );
  }

  // ===========================================================================
  // DATOS SEMILLA DEMO (`MotorDoyang.demo()`) Y SERIALIZACIÓN JSON
  // ===========================================================================

  /// Crea una instancia preconfigurada con datos realistas para demostración,
  /// pruebas manuales y arranque offline ("Doyang Leones TKD").
  factory MotorDoyang.demo() {
    final academia = AcademiaConfig(
      id: 'acad-leones-tkd',
      nombre: 'Doyang Leones TKD',
      lema: 'Disciplina, Honor y Perseverancia',
      telefono: '55 4123 8910',
      direccion: 'Av. Universidad 1420, Col. Del Valle, CDMX',
      rfcOpcional: 'DLT210415AB9',
      colorPrimarioHex: '#1644AD',
      prefijoCaja: 'CAJA1',
      diaLimitePago: 5,
      mensualidadBaseCentavos: 80000,
      inscripcionCentavos: 60000,
      recargoMoraCentavos: 8000,
      descuentoSegundoHermanoPct: 10,
      descuentoTercerHermanoPct: 20,
      instructoresActivosCount: 1,
      sueldoSemanalPlantillaCentavos: 22500,
      leyendaTicket:
          'Comprobante interno de control escolar — Este documento no es un comprobante fiscal CFDI.',
    );

    final grados = EscalafonGrados.taekwondoWtMexico();

    final tutorHernandez = TutorFamilia(
      id: 'tutor-laura',
      academiaId: academia.id,
      nombreCompleto: 'Laura López de Hernández',
      telefonoWhatsapp: '5541238910',
      correo: 'laura.lopez@familia.mx',
      parentesco: 'Madre',
      consentimiento: const ConsentimientoTutor(
        tutorId: 'tutor-laura',
        declaracionPatriaPotestad: true,
        aceptoAvisoIntegral: true,
        consentimientoSaludExpreso: true,
        consentimientoFotoInterna: true,
        consentimientoPromociones: false,
        versionAviso: 'v2026.1-LFPDPPP',
        registradoEnIso: '2026-01-10T17:00:00Z',
      ),
    );

    final tutorRamirez = TutorFamilia(
      id: 'tutor-carlos',
      academiaId: academia.id,
      nombreCompleto: 'Roberto Ramírez Soto',
      telefonoWhatsapp: '5587654321',
      correo: 'roberto.ramirez@familia.mx',
      parentesco: 'Padre',
      consentimiento: const ConsentimientoTutor(
        tutorId: 'tutor-carlos',
        declaracionPatriaPotestad: true,
        aceptoAvisoIntegral: true,
        consentimientoSaludExpreso: true,
        consentimientoFotoInterna: true,
        consentimientoPromociones: true,
        versionAviso: 'v2026.1-LFPDPPP',
        registradoEnIso: '2026-02-01T18:00:00Z',
      ),
    );

    // Hermano 1: Mateo en Cinta Verde (6.º Kup), elegible para examen a 5.º Kup
    // (requiere 24 asistencias y 3 meses, y pagos al corriente).
    final mateo = Alumno(
      id: 'alumno-mateo',
      academiaId: academia.id,
      tutorId: tutorHernandez.id,
      nombre: 'Mateo',
      apellidos: 'Hernández López',
      fechaNacimientoIso: '2015-04-12',
      sexoRama: SexoRama.varonil,
      pesoKgOpcional: 36.5,
      gradoActualId: 'grado-6-kup',
      fechaUltimoGradoIso: '2026-06-15',
      asistenciasEnGradoActual: 25,
      horarioGrupo: 'Infantil Avanzados L-M-V 18:00',
      activo: true,
      bloqueadoArco: false,
      tipoSangreOpcional: 'O+',
      alergiasCuidadosOpcional: null,
      telefonoEmergenciaOpcional: '5541238910',
      codigoQr: 'DOYANG-QR-MATEO-001',
    );

    // Hermana 2: Sofía en Cinta Amarilla (8.º Kup).
    final sofia = Alumno(
      id: 'alumno-sofia',
      academiaId: academia.id,
      tutorId: tutorHernandez.id,
      nombre: 'Sofía',
      apellidos: 'Hernández López',
      fechaNacimientoIso: '2018-09-03',
      sexoRama: SexoRama.femenil,
      pesoKgOpcional: 26.0,
      gradoActualId: 'grado-8-kup',
      fechaUltimoGradoIso: '2026-09-10',
      asistenciasEnGradoActual: 18,
      horarioGrupo: 'Infantil Principiantes M-J 17:00',
      activo: true,
      bloqueadoArco: false,
      tipoSangreOpcional: 'O+',
      alergiasCuidadosOpcional: null,
      telefonoEmergenciaOpcional: '5541238910',
      codigoQr: 'DOYANG-QR-SOFIA-002',
    );

    // Tercer alumno con otro tutor: Diego Ramírez en Cinta Azul (4.º Kup).
    final diego = Alumno(
      id: 'alumno-diego',
      academiaId: academia.id,
      tutorId: tutorRamirez.id,
      nombre: 'Diego',
      apellidos: 'Ramírez Vega',
      fechaNacimientoIso: '2013-11-20',
      sexoRama: SexoRama.varonil,
      pesoKgOpcional: 44.0,
      gradoActualId: 'grado-4-kup',
      fechaUltimoGradoIso: '2026-05-10',
      asistenciasEnGradoActual: 27,
      horarioGrupo: 'Cadetes Competidores L-M-V 19:00',
      activo: true,
      bloqueadoArco: false,
      tipoSangreOpcional: 'A+',
      alergiasCuidadosOpcional: 'Alergia a penicilina',
      telefonoEmergenciaOpcional: '5587654321',
      codigoQr: 'DOYANG-QR-DIEGO-003',
    );

    // Cargos de mensualidad con descuento de hermanos:
    // Mensualidad de Mateo ($800.00 MXN) ya pagada en el ticket CAJA1-2026-00001
    // para que Mateo esté 100% al corriente y elegible para examen.
    final cargoMateo = CargoCuenta(
      id: 'cargo-mens-mateo-2026-11',
      academiaId: academia.id,
      tutorId: tutorHernandez.id,
      alumnoId: mateo.id,
      tipo: TipoCargo.mensualidad,
      concepto: 'Mensualidad 2026-11 · Mateo',
      periodoOpcional: '2026-11',
      subtotalCentavos: 80000,
      descuentoCentavos: 0,
      recargoCentavos: 0,
      totalCentavos: 80000,
      pagadoCentavos: 80000,
      saldoCentavos: 0,
      fechaVencimientoIso: '2026-11-05',
      estado: EstadoCargo.pagado,
    );

    // Mensualidad de Sofía con 10% de descuento de 2.º hermano ($720.00 MXN), pendiente.
    final cargoSofia = CargoCuenta(
      id: 'cargo-mens-sofia-2026-11',
      academiaId: academia.id,
      tutorId: tutorHernandez.id,
      alumnoId: sofia.id,
      tipo: TipoCargo.mensualidad,
      concepto: 'Mensualidad 2026-11 · Sofía (Desc. hermano 10%)',
      periodoOpcional: '2026-11',
      subtotalCentavos: 80000,
      descuentoCentavos: 8000,
      recargoCentavos: 0,
      totalCentavos: 72000,
      pagadoCentavos: 0,
      saldoCentavos: 72000,
      fechaVencimientoIso: '2026-11-05',
      estado: EstadoCargo.pendiente,
    );

    final cargoDiego = CargoCuenta(
      id: 'cargo-mens-diego-2026-11',
      academiaId: academia.id,
      tutorId: tutorRamirez.id,
      alumnoId: diego.id,
      tipo: TipoCargo.mensualidad,
      concepto: 'Mensualidad 2026-11 · Diego',
      periodoOpcional: '2026-11',
      subtotalCentavos: 80000,
      descuentoCentavos: 0,
      recargoCentavos: 0,
      totalCentavos: 80000,
      pagadoCentavos: 0,
      saldoCentavos: 80000,
      fechaVencimientoIso: '2026-11-05',
      estado: EstadoCargo.pendiente,
    );

    const folioTicketDemo = 'CAJA1-2026-00001';
    const emitidoTicketDemoIso = '2026-11-03T18:14:00Z';
    const totalTicketDemoCentavos = 80000;
    final hashTicketDemo = _calcularHashCorto(
      '${academia.id}|$folioTicketDemo|$totalTicketDemoCentavos|$emitidoTicketDemoIso',
    );
    final ticketEmitido = TicketPago(
      id: 'tkt-demo-1',
      folio: folioTicketDemo,
      academiaId: academia.id,
      tutorId: tutorHernandez.id,
      emitidoEnIso: emitidoTicketDemoIso,
      metodoPago: MetodoPago.efectivo,
      lineas: <LineaTicket>[
        LineaTicket(
          cargoId: cargoMateo.id,
          alumnoNombre: mateo.nombreCompleto,
          concepto: cargoMateo.concepto,
          montoAbonadoCentavos: totalTicketDemoCentavos,
          saldoRestanteCargoCentavos: 0,
        ),
      ],
      totalPagadoCentavos: totalTicketDemoCentavos,
      cajeroUsuarioId: 'recepcion-1',
      cancelado: false,
      sincronizadoNube: true,
      codigoVerificacionQr:
          'dojang://verify/${academia.id}/$folioTicketDemo/$hashTicketDemo',
    );

    final convocatoriaInvierno = ConvocatoriaExamen(
      id: 'conv-invierno-2026',
      academiaId: academia.id,
      titulo: 'Examen de Grados Invierno 2026',
      fechaIso: '2026-12-12',
      sinodal: 'Sabonim Kim Tae-Hyun (7.º Dan)',
      cerrada: false,
      bloques: <BloqueExamen>[
        BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:30'),
        BloqueExamen(numero: 2, horaInicio: '10:45', horaFin: '12:15'),
      ],
    );

    final catalogoEquipo = <ProductoEquipo>[
      ProductoEquipo(
        id: 'prod-dobok-140',
        academiaId: academia.id,
        nombre: 'Dobok Oficial Cuello Blanco/Negro',
        categoria: CategoriaEquipo.dobok,
        talla: '140 cm',
        precioCentavos: 95000,
        existencias: 8,
      ),
      ProductoEquipo(
        id: 'prod-peto-ch',
        academiaId: academia.id,
        nombre: 'Peto Reversible Reglamentario WT',
        categoria: CategoriaEquipo.peto,
        talla: 'CH (#2)',
        precioCentavos: 85000,
        existencias: 5,
      ),
      ProductoEquipo(
        id: 'prod-casco-m',
        academiaId: academia.id,
        nombre: 'Casco de Combate Espuma Alta Densidad',
        categoria: CategoriaEquipo.casco,
        talla: 'M',
        precioCentavos: 78000,
        existencias: 4,
      ),
      ProductoEquipo(
        id: 'prod-bucal-jr',
        academiaId: academia.id,
        nombre: 'Protector Bucal Termoformable con Estuche',
        categoria: CategoriaEquipo.bucal,
        talla: 'Infantil/Jr',
        precioCentavos: 18000,
        existencias: 15,
      ),
    ];

    final torneoPrimavera = Torneo(
      id: 'torneo-copa-primavera',
      academiaId: academia.id,
      nombre: 'Torneo Copa Primavera TKD',
      sede: 'Gimnasio Olímpico Juan de la Barrera',
      fechaEventoIso: '2027-03-20',
      fechaLimiteInscripcionIso: '2027-03-10',
      cuotaCentavos: 75000,
      abierto: true,
    );

    return MotorDoyang(
      academia: academia,
      grados: grados,
      tutores: <TutorFamilia>[tutorHernandez, tutorRamirez],
      alumnos: <Alumno>[mateo, sofia, diego],
      asistencias: <Asistencia>[
        Asistencia(
          id: 'asist-demo-1',
          academiaId: academia.id,
          alumnoId: mateo.id,
          fechaDiaIso: '2026-11-20',
          registradaEnIso: '2026-11-20T18:02:00Z',
          metodo: MetodoAsistencia.qr,
          registradaPorUsuarioId: 'inst-1',
        ),
      ],
      cargos: <CargoCuenta>[cargoMateo, cargoSofia, cargoDiego],
      tickets: <TicketPago>[ticketEmitido],
      gastos: <GastoAcademia>[
        GastoAcademia(
          id: 'gasto-demo-1',
          academiaId: academia.id,
          concepto: 'Compra de cintas Kup y tablas de rompimiento',
          categoria: CategoriaGasto.equipoYMaterial,
          montoCentavos: 32000,
          metodoPago: MetodoPago.transferencia,
          fechaIso: '2026-11-18',
          referenciaOpcional: 'PROV-TKD-402',
        ),
        GastoAcademia(
          id: 'gasto-demo-2',
          academiaId: academia.id,
          concepto: 'Insumos de limpieza de tatami y garrafones',
          categoria: CategoriaGasto.mantenimientoTatami,
          montoCentavos: 18000,
          metodoPago: MetodoPago.efectivo,
          fechaIso: '2026-11-22',
        ),
      ],
      convocatoriasExamen: <ConvocatoriaExamen>[convocatoriaInvierno],
      historialGrados: <RegistroHistorialGrado>[
        RegistroHistorialGrado(
          id: 'hist-mateo-6kup',
          alumnoId: mateo.id,
          gradoId: 'grado-6-kup',
          obtenidoEnIso: '2026-06-15',
          sinodal: 'Sabonim Kim Tae-Hyun (7.º Dan)',
        ),
      ],
      productosEquipo: catalogoEquipo,
      torneos: <Torneo>[torneoPrimavera],
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'academia': academia.toJson(),
        'grados': grados.map((g) => g.toJson()).toList(),
        'tutores': tutores.map((t) => t.toJson()).toList(),
        'alumnos': alumnos.map((a) => a.toJson()).toList(),
        'asistencias': asistencias.map((a) => a.toJson()).toList(),
        'cargos': cargos.map((c) => c.toJson()).toList(),
        'tickets': tickets.map((t) => t.toJson()).toList(),
        'gastos': gastos.map((g) => g.toJson()).toList(),
        'cierresCaja': cierresCaja.map((c) => c.toJson()).toList(),
        if (solicitudesInscripcion.isNotEmpty)
          'solicitudesInscripcion':
              solicitudesInscripcion.map((s) => s.toJson()).toList(),
        if (prospectos.isNotEmpty)
          'prospectos': prospectos.map((p) => p.toJson()).toList(),
        'convocatoriasExamen':
            convocatoriasExamen.map((c) => c.toJson()).toList(),
        'inscripcionesExamen':
            inscripcionesExamen.map((i) => i.toJson()).toList(),
        'historialGrados': historialGrados.map((h) => h.toJson()).toList(),
        'productosEquipo': productosEquipo.map((p) => p.toJson()).toList(),
        'pedidosEquipo': pedidosEquipo.map((p) => p.toJson()).toList(),
        'torneos': torneos.map((t) => t.toJson()).toList(),
        'inscripcionesTorneo':
            inscripcionesTorneo.map((i) => i.toJson()).toList(),
        if (eventosCalendario.isNotEmpty)
          'eventosCalendario':
              eventosCalendario.map((e) => e.toJson()).toList(),
        'colaOutbox': colaOutbox.map((e) => e.toJson()).toList(),
        'bitacoraAuditoria':
            bitacoraAuditoria.map((b) => b.toJson()).toList(),
        'puestosPersonal': puestosPersonal.map((p) => p.toJson()).toList(),
        'personalAcademia': personalAcademia.map((p) => p.toJson()).toList(),
        'pagosSueldo': pagosSueldo.map((p) => p.toJson()).toList(),
        'gruposAcademia': gruposAcademia.map((g) => g.toJson()).toList(),
        'secuenciaInterna': _secuenciaInterna,
        'ultimaSecuenciaCambiosRemotos': ultimaSecuenciaCambiosRemotos,
        'ultimoCambioRemotoIdOpcional': ultimoCambioRemotoIdOpcional,
        'idsCambiosRemotos': idsCambiosRemotos.toList(),
        'identidadServidorOpcional': identidadServidorOpcional,
        'cambiosOmitidos': cambiosOmitidos.map((c) => c.toJson()).toList(),
        'prefijoAparatoOpcional': prefijoAparatoOpcional,
        if (prefijoApartado) 'prefijoApartado': true,
        'empezadoEnIsoOpcional': empezadoEnIsoOpcional,
        'foliosUsados': Map<String, int>.from(foliosUsados),
      };

  /// Lo que se sube al servidor: todo menos la cola de envíos, que ya viaja
  /// aparte y solo haría crecer cada subida.
  Map<String, dynamic> aEstadoParaServidor() =>
      toJson()
        ..['colaOutbox'] = const <dynamic>[]
        ..remove('prefijoAparatoOpcional')
        ..remove('prefijoApartado');

  factory MotorDoyang.fromJson(Map<String, dynamic> json) {
    return MotorDoyang(
      academia: AcademiaConfig.fromJson(
        Map<String, dynamic>.from(json['academia'] as Map),
      ),
      grados: (json['grados'] as List<dynamic>?)
          ?.map(
            (item) =>
                GradoCinta.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      tutores: (json['tutores'] as List<dynamic>?)
          ?.map(
            (item) =>
                TutorFamilia.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      alumnos: (json['alumnos'] as List<dynamic>?)
          ?.map(
            (item) => Alumno.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      asistencias: (json['asistencias'] as List<dynamic>?)
          ?.map(
            (item) =>
                Asistencia.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      cargos: (json['cargos'] as List<dynamic>?)
          ?.map(
            (item) =>
                CargoCuenta.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      tickets: (json['tickets'] as List<dynamic>?)
          ?.map(
            (item) =>
                TicketPago.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      solicitudesInscripcion: (json['solicitudesInscripcion'] as List<dynamic>?)
          ?.map(
            (e) => SolicitudInscripcion.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
      prospectos: (json['prospectos'] as List<dynamic>?)
          ?.map((e) => Prospecto.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      cierresCaja: (json['cierresCaja'] as List<dynamic>?)
          ?.map(
            (item) => CierreCaja.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      gastos: (json['gastos'] as List<dynamic>?)
          ?.map(
            (item) =>
                GastoAcademia.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      convocatoriasExamen: (json['convocatoriasExamen'] as List<dynamic>?)
          ?.map(
            (item) => ConvocatoriaExamen.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      inscripcionesExamen: (json['inscripcionesExamen'] as List<dynamic>?)
          ?.map(
            (item) => InscripcionExamen.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      historialGrados: (json['historialGrados'] as List<dynamic>?)
          ?.map(
            (item) => RegistroHistorialGrado.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      productosEquipo: (json['productosEquipo'] as List<dynamic>?)
          ?.map(
            (item) =>
                ProductoEquipo.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      pedidosEquipo: (json['pedidosEquipo'] as List<dynamic>?)
          ?.map(
            (item) =>
                PedidoEquipo.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      torneos: (json['torneos'] as List<dynamic>?)
          ?.map(
            (item) => Torneo.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      inscripcionesTorneo: (json['inscripcionesTorneo'] as List<dynamic>?)
          ?.map(
            (item) => InscripcionTorneo.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      eventosCalendario: (json['eventosCalendario'] as List<dynamic>?)
          ?.map(
            (item) => EventoCalendario.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      colaOutbox: (json['colaOutbox'] as List<dynamic>?)
          ?.map(
            (item) =>
                EventoOutbox.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      bitacoraAuditoria: (json['bitacoraAuditoria'] as List<dynamic>?)
          ?.map(
            (item) => EntradaBitacoraAuditoria.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      puestosPersonal: (json['puestosPersonal'] as List<dynamic>?)
          ?.map(
            (item) =>
                PuestoPersonal.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      personalAcademia: (json['personalAcademia'] as List<dynamic>?)
          ?.map(
            (item) => PersonalAcademia.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      pagosSueldo: (json['pagosSueldo'] as List<dynamic>?)
          ?.map(
            (item) =>
                PagoSueldo.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      gruposAcademia: (json['gruposAcademia'] as List<dynamic>?)
          ?.map(
            (item) =>
                GrupoAcademia.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      secuenciaInterna: (json['secuenciaInterna'] as int?) ?? 100,
      ultimaSecuenciaCambiosRemotos:
          (json['ultimaSecuenciaCambiosRemotos'] as num?)?.toInt() ?? 0,
      ultimoCambioRemotoIdOpcional:
          json['ultimoCambioRemotoIdOpcional'] as String?,
      idsCambiosRemotos: (json['idsCambiosRemotos'] as List<dynamic>?)
          ?.whereType<String>()
          .toList(),
      identidadServidorOpcional: json['identidadServidorOpcional'] as String?,
      cambiosOmitidos: (json['cambiosOmitidos'] as List<dynamic>?)
          ?.map(
            (c) => CambioOmitido.fromJson(Map<String, dynamic>.from(c as Map)),
          )
          .toList(),
      prefijoAparatoOpcional: json['prefijoAparatoOpcional'] as String?,
      prefijoApartado: (json['prefijoApartado'] as bool?) ?? false,
      empezadoEnIsoOpcional: json['empezadoEnIsoOpcional'] as String?,
      foliosUsados: (json['foliosUsados'] as Map<dynamic, dynamic>?)
          ?.map((k, v) => MapEntry('$k', (v as num).toInt())),
    );
  }
}

String _calcularHashCorto(String entrada) {
  var hash = 0x811C9DC5;
  for (final codeUnit in entrada.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0').toUpperCase();
}

final RegExp _patronInicioFormulaCsv = RegExp(r'^[=+\-@\t\r]');
final RegExp _patronNumeroPuroCsv = RegExp(r'^[+-]?\d+(?:\.\d+)?$');

String _escaparCsv(String valor) {
  var limpio = valor;
  if (_patronInicioFormulaCsv.hasMatch(limpio) &&
      !_patronNumeroPuroCsv.hasMatch(limpio)) {
    limpio = "'$limpio";
  }
  if (limpio.contains(',') ||
      limpio.contains('"') ||
      limpio.contains('\n') ||
      limpio.contains('\r')) {
    return '"${limpio.replaceAll('"', '""')}"';
  }
  return limpio;
}
