import 'dart:convert';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  const despues = '2027-01-10T12:00:00.000Z';
  MotorDoyang copia(MotorDoyang m) => abrirRespaldo(
        jsonDecode(jsonEncode(armarRespaldo(m, creadoEnIso: '2027-01-01T12:00:00.000Z'))),
      ).motor;

  TicketPago cobrar(MotorDoyang m) {
    final tutor = m.tutores.first.id;
    final cargo = m.agregarCargo(
      tutorId: tutor,
      concepto: 'Playera',
      montoCentavos: 20000,
      vencimientoIso: '2027-01-05',
    );
    return m.registrarCobro(
      tutorId: tutor,
      abonosPorCargoId: <String, int>{cargo.id: 20000},
      metodoPago: MetodoPago.efectivo,
      cajeroUsuarioId: 'dueno-1',
    );
  }

  test('ida y vuelta: no se pierde nada', () {
    final m = MotorDoyang.demo();
    expect(jsonEncode(copia(m).toJson()), jsonEncode(m.toJson()));
  });

  test('lo que no es un respaldo se rechaza con un texto claro', () {
    for (final malo in <Object?>[
      null,
      <dynamic>[],
      <String, dynamic>{'formato': 'otro'},
      <String, dynamic>{'formato': 'mi-doyang-respaldo', 'version': 9, 'estado': <String, dynamic>{}},
      <String, dynamic>{'formato': 'mi-doyang-respaldo', 'version': 1, 'estado': <String, dynamic>{}},
    ]) {
      expect(() => abrirRespaldo(malo), throwsFormatException);
    }
  });

  test('un folio emitido después del respaldo no se repite', () {
    final m = MotorDoyang.demo();
    final viejo = copia(m);
    final despuesDelRespaldo = cobrar(m);
    final r = prepararRestauracion(respaldo: viejo, actual: m, ahoraIso: despues);
    expect(r.tickets.any((t) => t.folio == despuesDelRespaldo.folio), isFalse);
    expect(cobrar(r).folio, isNot(despuesDelRespaldo.folio));
    expect(r.prefijoAparato, m.prefijoAparato);
  });

  test('en una computadora nueva los folios llevan otra serie', () {
    final vieja = MotorDoyang.demo()..empezarSinDatosDeEjemplo(nombreAcademia: 'Dojo A');
    final respaldo = copia(vieja);
    final r = prepararRestauracion(
      respaldo: respaldo,
      actual: MotorDoyang.demo(),
      ahoraIso: despues,
    );
    expect(r.prefijoAparato, isNot(vieja.prefijoAparato));
    expect(r.prefijoAparato, matches(RegExp(r'^[A-Z0-9]{2,12}$')));
    expect(r.academia.nombre, 'Dojo A');
  });

  test('restaurar no revive una baja ARCO ni un permiso médico retirado', () {
    final m = MotorDoyang.demo();
    final viejo = copia(m);
    final conSalud = m.tutores.firstWhere((t) => t.consentimiento.consentimientoSaludExpreso);
    final otro = m.tutores.firstWhere((t) => t.id != conSalud.id);
    m.revocarConsentimientoSaludTutor(
      conSalud.id,
      rolActor: RolUsuario.dueno,
      actorUsuarioId: 'dueno-1',
    );
    m.ejecutarBajaArcoTutorOAlumno(tutorId: otro.id, ejecutadoPorId: 'dueno-1');
    final r = prepararRestauracion(respaldo: viejo, actual: m, ahoraIso: despues);
    expect(r.obtenerTutorPorId(otro.id).nombreCompleto, 'TUTOR CANCELADO ARCO');
    for (final a in r.alumnos.where((a) => a.tutorId == otro.id)) {
      expect(a.bloqueadoArco, isTrue);
    }
    for (final a in r.alumnos.where((a) => a.tutorId == conSalud.id)) {
      expect(a.tieneDatosSaludSensibles, isFalse);
    }
    expect(r.bitacoraAuditoria.any((e) => e.accion == 'BAJA_CANCELACION_ARCO'), isTrue);
  });

  test('dos academias con los mismos ids no mezclan sus bajas', () {
    final a = MotorDoyang.demo()..empezarSinDatosDeEjemplo(nombreAcademia: 'A');
    final respaldo = copia(MotorDoyang.demo());
    final b = MotorDoyang.demo()
      ..ejecutarBajaArcoTutorOAlumno(tutorId: 'tutor-laura', ejecutadoPorId: 'dueno-1');
    a.tutores.addAll(b.tutores);
    final r = prepararRestauracion(respaldo: respaldo, actual: a, ahoraIso: despues);
    expect(r.obtenerTutorPorId('tutor-laura').bloqueadoArco, isFalse);
  });

  test('conserva el servidor de este aparato y avisa a los demás', () {
    final m = MotorDoyang.demo();
    final viejo = copia(m);
    m
      ..ligarAServidor('srv-1', desde: 40)
      ..asignarPrefijoAparato('TAB1', apartado: true);
    final r = prepararRestauracion(respaldo: viejo, actual: m, ahoraIso: despues);
    expect(r.identidadServidorOpcional, 'srv-1');
    expect(r.ultimaSecuenciaCambiosRemotos, 40);
    expect(r.prefijoAparato, 'TAB1');
    expect(r.prefijoApartado, isTrue);
    expect(r.empezadoEnIsoOpcional, despues);
    expect(r.ultimoRespaldoIso, despues);
  });
}
