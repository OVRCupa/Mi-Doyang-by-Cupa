import 'package:mi_doyang_core/mi_doyang_core.dart';

/// Lo que un instructor tiene en su aparato es una copia recortada (sin dinero
/// ni datos completos de las familias). Se reconoce por esta identidad para
/// nunca subirla como si fuera el estado completo de la academia.
const _marcaVistaInstructor = 'vista-instructor:';

String identidadVistaInstructor(String academiaId, String usuarioId) =>
    '$_marcaVistaInstructor$academiaId:$usuarioId';

bool esVistaInstructor(MotorDoyang motor) =>
    motor.identidadServidorOpcional?.startsWith(_marcaVistaInstructor) ?? false;

/// Arma el estado del aparato con lo que el servidor deja ver al instructor.
///
/// El servidor no manda dinero, consentimientos ni quién registró cada cosa.
/// Esos campos se llenan vacíos solo para poder abrir la vista; nunca se suben.
/// [enviados] son los cambios ya mandados desde aquí: si recepción todavía no
/// los junta, se vuelven a poner para que no desaparezcan de la pantalla.
MotorDoyang motorDesdeVistaInstructor(
  Map<String, dynamic> vista, {
  required String academiaId,
  required String usuarioId,
  required String prefijo,
  required int secuenciaInterna,
  List<EventoOutbox> enviados = const <EventoOutbox>[],
}) {
  List<Map<String, dynamic>> filas(
    String campo,
    Map<String, dynamic> faltantes,
  ) =>
      <Map<String, dynamic>>[
        for (final f in (vista[campo] as List<dynamic>? ?? const <dynamic>[]))
          if (f is Map) <String, dynamic>{...faltantes, ...f},
      ];

  final motor = MotorDoyang.fromJson(<String, dynamic>{
    'academia': <String, dynamic>{
      'id': academiaId,
      'nombre': '',
      'lema': '',
      'telefono': '',
      'direccion': '',
      'colorPrimarioHex': '#1644AD',
      'prefijoCaja': prefijo,
      'diaLimitePago': 5,
      'mensualidadBaseCentavos': 0,
      'inscripcionCentavos': 0,
      'recargoMoraCentavos': 0,
      'descuentoSegundoHermanoPct': 0,
      'descuentoTercerHermanoPct': 0,
      ...Map<String, dynamic>.from(vista['academia'] as Map? ?? const <String, dynamic>{}),
    },
    'grados': filas('grados', const <String, dynamic>{'costoExamenCentavos': 0}),
    'tutores': <Map<String, dynamic>>[
      for (final t in filas('tutores', <String, dynamic>{
        'academiaId': academiaId,
        'telefonoWhatsapp': '',
        'correo': '',
        'parentesco': '',
      }))
        <String, dynamic>{
          ...t,
          // El servidor ya quitó la salud de quien no dio permiso.
          'consentimiento': <String, dynamic>{
            'tutorId': t['id'],
            'declaracionPatriaPotestad': false,
            'aceptoAvisoIntegral': false,
            'versionAviso': '',
            'registradoEnIso': '',
          },
        },
    ],
    'alumnos': filas('alumnos', <String, dynamic>{'academiaId': academiaId}),
    'asistencias': filas('asistencias', <String, dynamic>{
      'academiaId': academiaId,
      'registradaPorUsuarioId': '',
    }),
    'convocatoriasExamen': filas('convocatoriasExamen', const <String, dynamic>{}),
    'inscripcionesExamen':
        filas('inscripcionesExamen', const <String, dynamic>{'cargoId': ''}),
    'historialGrados': filas('historialGrados', const <String, dynamic>{}),
    'torneos': filas('torneos', <String, dynamic>{
      'academiaId': academiaId,
      'cuotaCentavos': 0,
    }),
    'inscripcionesTorneo':
        filas('inscripcionesTorneo', const <String, dynamic>{'cargoId': ''}),
    'gruposAcademia': filas('gruposAcademia', <String, dynamic>{
      'academiaId': academiaId,
      'instructorId': '',
    }),
    'eventosCalendario': filas('eventosCalendario', const <String, dynamic>{}),
    'secuenciaInterna': secuenciaInterna,
  });

  _reponerEnviados(motor, enviados, usuarioId);
  motor
    ..colaOutbox.clear()
    ..colaOutbox.addAll(enviados)
    ..cambiosOmitidos.clear()
    ..identidadServidorOpcional = identidadVistaInstructor(academiaId, usuarioId)
    ..asignarPrefijoAparato(prefijo);
  return motor;
}

void _reponerEnviados(
  MotorDoyang motor,
  List<EventoOutbox> enviados,
  String usuarioId,
) {
  bool masNuevo(String? enServidor, String aqui) =>
      enServidor == null || enServidor.compareTo(aqui) < 0;
  final faltan = enviados.where((e) {
    switch (e.tipoOperacion) {
      case 'REGISTRAR_ASISTENCIA':
        final a = motor.asistencias
            .where((a) =>
                a.alumnoId == e.payload['alumnoId'] &&
                a.fechaDiaIso == e.payload['fechaDiaIso'])
            .firstOrNull;
        return masNuevo(a?.registradaEnIso, e.creadoEnIso);
      case 'EVALUAR_EXAMEN_GRADO':
        final i = motor.inscripcionesExamen
            .where((i) => i.id == e.entidadId)
            .firstOrNull;
        return i != null &&
            masNuevo(i.evaluacionOpcional?.evaluadoEnIso, e.creadoEnIso);
      default:
        return false;
    }
  }).toList();
  motor.aplicarCambiosRemotos(<CambioRemoto>[
    for (final (n, e) in faltan.indexed)
      CambioRemoto(
        secuencia: n + 1,
        id: e.id,
        tipoOperacion: e.tipoOperacion,
        entidadId: e.entidadId,
        payload: e.payload,
        rolOrigen: 'instructor',
        usuarioOrigen: usuarioId,
        creadoEnIso: e.creadoEnIso,
      ),
  ]);
}
