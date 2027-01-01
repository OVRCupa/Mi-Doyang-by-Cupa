import 'package:mi_doyang_core/mi_doyang_core.dart';

/// Lo que tiene la app de una familia es una copia recortada: solo sus hijos.
/// Se reconoce por esta identidad para nunca subirla como la academia completa.
const _marcaVistaFamilia = 'vista-familia:';

String identidadVistaFamilia(String academiaId, String usuarioId) =>
    '$_marcaVistaFamilia$academiaId:$usuarioId';

bool esVistaFamilia(MotorDoyang motor) =>
    motor.identidadServidorOpcional?.startsWith(_marcaVistaFamilia) ?? false;

/// Cuánto se sigue mostrando un pedido que recepción todavía no junta.
const _diasDeEspera = 3;

/// Arma el estado de la app con lo que el servidor deja ver a la familia.
///
/// Los campos que el servidor no manda se llenan vacíos solo para abrir la
/// vista. [enviados]: lo que ya pidió desde aquí y puede no estar en recepción.
MotorDoyang motorDesdeVistaFamilia(
  Map<String, dynamic> vista, {
  required String academiaId,
  required String usuarioId,
  required String prefijo,
  required int secuenciaInterna,
  List<EventoOutbox> enviados = const <EventoOutbox>[],
}) {
  List<Map<String, dynamic>> filas(
    String campo, [
    Map<String, dynamic> faltantes = const <String, dynamic>{},
  ]) =>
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
      ...Map<String, dynamic>.from(
        vista['academia'] as Map? ?? const <String, dynamic>{},
      ),
    },
    'grados': filas('grados', const <String, dynamic>{'costoExamenCentavos': 0}),
    'tutores': filas('tutores'),
    'alumnos': filas('alumnos'),
    'asistencias':
        filas('asistencias', const <String, dynamic>{'registradaPorUsuarioId': ''}),
    'cargos': filas('cargos'),
    'tickets': filas('tickets', const <String, dynamic>{'cajeroUsuarioId': ''}),
    'convocatoriasExamen': filas('convocatoriasExamen'),
    'inscripcionesExamen': filas('inscripcionesExamen'),
    'historialGrados': filas('historialGrados'),
    'productosEquipo': filas('productosEquipo'),
    'pedidosEquipo': filas('pedidosEquipo'),
    'torneos': filas('torneos'),
    'inscripcionesTorneo': filas('inscripcionesTorneo'),
    // Solo los grupos de sus hijos; el instructor no viene.
    'gruposAcademia': filas(
      'gruposAcademia',
      const <String, dynamic>{'instructorId': 'instructor'},
    ),
    'eventosCalendario': filas('eventosCalendario'),
    'secuenciaInterna': secuenciaInterna,
  });

  final desde = DateTime.now()
      .subtract(const Duration(days: _diasDeEspera))
      .toIso8601String();
  motor.aplicarCambiosRemotos(<CambioRemoto>[
    for (final (n, e) in enviados.indexed)
      if (e.creadoEnIso.compareTo(desde) > 0)
        CambioRemoto(
          secuencia: n + 1,
          id: e.id,
          tipoOperacion: e.tipoOperacion,
          entidadId: e.entidadId,
          payload: e.payload,
          rolOrigen: 'tutor',
          usuarioOrigen: usuarioId,
          creadoEnIso: e.creadoEnIso,
        ),
  ]);
  motor
    ..colaOutbox.clear()
    ..colaOutbox.addAll(enviados)
    ..cambiosOmitidos.clear()
    ..identidadServidorOpcional = identidadVistaFamilia(academiaId, usuarioId)
    ..asignarPrefijoAparato(prefijo);
  return motor;
}
