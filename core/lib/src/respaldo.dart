import 'caja_tickets.dart' show TicketPago;
import 'familia_alumnos.dart' show RolUsuario;
import 'motor_doyang.dart';

/// Qué trae un respaldo, para enseñarlo antes de restaurar.
typedef ResumenRespaldo = ({
  String academia,
  String creadoEnIso,
  int alumnosActivos,
  int familias,
  int recibos,
});

const _formato = 'mi-doyang-respaldo';
const _version = 1;

/// El contenido de un respaldo: el estado completo de la academia. Las
/// contraseñas y la conexión con el servidor no viajan aquí.
Map<String, dynamic> armarRespaldo(MotorDoyang motor, {required String creadoEnIso}) =>
    <String, dynamic>{
      'formato': _formato,
      'version': _version,
      'creadoEnIso': creadoEnIso,
      'academia': motor.academia.nombre,
      'estado': motor.toJson(),
    };

/// Abre lo que guardó [armarRespaldo]. Lanza [FormatException] con un texto para
/// la persona si no es un respaldo o lo hizo una versión más nueva.
({MotorDoyang motor, ResumenRespaldo resumen}) abrirRespaldo(Object? json) {
  if (json is! Map || json['formato'] != _formato || json['estado'] is! Map) {
    throw const FormatException('Ese archivo no es un respaldo de Mi Doyang.');
  }
  final version = json['version'];
  if (version is! int || version > _version) {
    throw const FormatException(
      'El respaldo se hizo con una versión más nueva de Mi Doyang. Actualiza la app.',
    );
  }
  final MotorDoyang motor;
  try {
    motor = MotorDoyang.fromJson(Map<String, dynamic>.from(json['estado'] as Map));
  } on Object {
    throw const FormatException('El respaldo está incompleto y no se puede abrir.');
  }
  return (
    motor: motor,
    resumen: (
      academia: motor.academia.nombre,
      creadoEnIso: '${json['creadoEnIso'] ?? ''}',
      alumnosActivos: motor.alumnosActivos.length,
      familias: motor.tutores.where((t) => !t.bloqueadoArco).length,
      recibos: motor.tickets.length,
    ),
  );
}

/// Los datos del [respaldo] listos para usarse en lugar de [actual].
///
/// - Un folio ya emitido nunca se repite, aunque su recibo sea posterior al
///   respaldo.
/// - Una baja ARCO o un permiso médico retirado después del respaldo se vuelven
///   a aplicar: restaurar no revive datos que se pidieron borrar.
/// - Se conserva lo propio de este aparato: su prefijo y hasta dónde va con el
///   servidor.
MotorDoyang prepararRestauracion({
  required MotorDoyang respaldo,
  required MotorDoyang actual,
  required String ahoraIso,
}) {
  final mismaAcademia = _esLaMisma(respaldo, actual);
  final json = respaldo.toJson()
    ..['colaOutbox'] = const <dynamic>[]
    ..['cambiosOmitidos'] = const <dynamic>[]
    ..['foliosUsados'] = _foliosDe(<MotorDoyang>[respaldo, actual])
    ..['ultimaSecuenciaCambiosRemotos'] = actual.ultimaSecuenciaCambiosRemotos
    ..['ultimoCambioRemotoIdOpcional'] = actual.ultimoCambioRemotoIdOpcional
    ..['idsCambiosRemotos'] = actual.idsCambiosRemotos.toList()
    ..['identidadServidorOpcional'] = actual.identidadServidorOpcional
    ..['secuenciaInterna'] = respaldo.secuenciaInterna > actual.secuenciaInterna
        ? respaldo.secuenciaInterna
        : actual.secuenciaInterna
    ..['prefijoAparatoOpcional'] = actual.prefijoAparatoOpcional ??
        (mismaAcademia ? null : _prefijoNuevo(ahoraIso))
    ..['prefijoApartado'] = actual.prefijoApartado
    // Con esto los otros aparatos saben que los datos cambiaron y preguntan.
    ..['empezadoEnIsoOpcional'] = ahoraIso;
  final motor = MotorDoyang.fromJson(json);

  if (mismaAcademia) {
    // La bitácora no se recorta: lo que pasó después del respaldo también cuenta.
    final ya = motor.bitacoraAuditoria.map(_claveBitacora).toSet();
    motor.bitacoraAuditoria.addAll(
      actual.bitacoraAuditoria.where((e) => !ya.contains(_claveBitacora(e))),
    );
    _repetirPrivacidad(motor, actual, ahoraIso);
  }
  motor.registrarRestauracion(fechaIso: ahoraIso);
  return motor;
}

/// Los ids son consecutivos y dos academias pueden repetirlos: se compara algo
/// que solo coincide si los datos vienen del mismo lugar.
bool _esLaMisma(MotorDoyang a, MotorDoyang b) {
  if (b.tieneDatosDeEjemplo != a.tieneDatosDeEjemplo) return false;
  if (a.empezadoEnIsoOpcional != null &&
      a.empezadoEnIsoOpcional == b.empezadoEnIsoOpcional) {
    return true;
  }
  String clave(TicketPago t) => '${t.id}|${t.folio}|${t.emitidoEnIso}';
  final deB = b.tickets.map(clave).toSet();
  if (a.tickets.isNotEmpty) return a.tickets.map(clave).any(deB.contains);
  final deBitacora = b.bitacoraAuditoria.map(_claveBitacora).toSet();
  return a.bitacoraAuditoria.map(_claveBitacora).any(deBitacora.contains);
}

String _claveBitacora(EntradaBitacoraAuditoria e) => '${e.id}|${e.fechaIso}|${e.accion}';

Map<String, int> _foliosDe(List<MotorDoyang> motores) {
  final usados = <String, int>{};
  void anotar(String inicio, int n) {
    if (n > (usados[inicio] ?? 0)) usados[inicio] = n;
  }

  for (final m in motores) {
    m.foliosUsados.forEach(anotar);
    for (final t in m.tickets) {
      final corte = t.folio.lastIndexOf('-') + 1;
      anotar(t.folio.substring(0, corte), int.tryParse(t.folio.substring(corte)) ?? 0);
    }
  }
  return usados;
}

/// En una computadora nueva no se sabe qué folios emitió la anterior después
/// del respaldo, así que empieza una serie propia.
String _prefijoNuevo(String ahoraIso) =>
    'R${ahoraIso.replaceAll(RegExp('[^0-9]'), '').padRight(14, '0').substring(2, 12)}';

void _repetirPrivacidad(MotorDoyang motor, MotorDoyang actual, String ahoraIso) {
  for (final t in actual.tutores) {
    final antes = motor.tutores.where((x) => x.id == t.id).firstOrNull;
    if (antes == null) continue;
    if (t.bloqueadoArco && !antes.bloqueadoArco) {
      motor.ejecutarBajaArcoTutorOAlumno(
        tutorId: t.id,
        ejecutadoPorId: 'dueno-1',
        ejecutadoEnIso: ahoraIso,
      );
    } else if (!t.consentimiento.consentimientoSaludExpreso &&
        antes.consentimiento.consentimientoSaludExpreso) {
      motor.revocarConsentimientoSaludTutor(
        t.id,
        actorUsuarioId: 'dueno-1',
        rolActor: RolUsuario.dueno,
        fechaIso: ahoraIso,
      );
    }
  }
  for (final a in actual.alumnos.where((a) => a.bloqueadoArco)) {
    final antes = motor.alumnos.where((x) => x.id == a.id).firstOrNull;
    if (antes == null || antes.bloqueadoArco) continue;
    motor.ejecutarBajaArcoTutorOAlumno(
      alumnoId: a.id,
      ejecutadoPorId: 'dueno-1',
      ejecutadoEnIso: ahoraIso,
    );
  }
}
