import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  late MotorDoyang m;
  setUp(() {
    relojDoyang = () => DateTime(2027, 1, 10, 12);
    m = MotorDoyang.demo();
  });
  tearDown(() => relojDoyang = DateTime.now);

  Prospecto nuevo({String? clase, bool aviso = true, String tel = '55 1234 5678'}) =>
      m.guardarProspecto(
        nombreContacto: 'Laura Ríos',
        whatsapp: tel,
        nombreInteresado: 'Emilio',
        edad: 7,
        origen: OrigenProspecto.redes,
        fechaClaseIso: clase,
        notas: 'Prefiere las tardes',
        conocioAviso: aviso,
      );

  test('Un prospecto pasa por clase muestra y al inscribirse se borran sus datos', () {
    final p = nuevo();
    expect(p.estado, EstadoProspecto.nuevo);
    expect(p.whatsapp, '5512345678');

    final citado = m.guardarProspecto(
      id: p.id,
      nombreContacto: p.nombreContacto,
      whatsapp: p.whatsapp,
      fechaClaseIso: '2027-01-12',
      conocioAviso: true,
    );
    expect(citado.estado, EstadoProspecto.citado);
    expect(m.marcarProspectoAsistio(p.id).estado, EstadoProspecto.asistio);

    m.cerrarProspecto(p.id, inscrito: true);
    expect(m.prospectosAbiertos, isEmpty);
    // Ni en la lista ni en lo que falta por mandar quedan sus datos.
    final guardado = m.toJson();
    expect('${guardado['prospectos']}${guardado['colaOutbox']}', isNot(contains('5512345678')));
    expect('${guardado['prospectos']}${guardado['colaOutbox']}', isNot(contains('Laura')));
    expect(() => m.cerrarProspecto(p.id, inscrito: true), throwsStateError);
    expect(m.reporteMes('2027-01').prospectosInscritos, 1);
  });

  test('Sin aviso de privacidad, teléfono o permiso no se guarda', () {
    expect(() => nuevo(aviso: false), throwsArgumentError);
    expect(() => nuevo(tel: '123'), throwsArgumentError);
    expect(
      () => m.guardarProspecto(
        nombreContacto: 'X',
        whatsapp: '5512345678',
        conocioAviso: true,
        rolActor: RolUsuario.instructor,
      ),
      throwsStateError,
    );
    expect(m.prospectos, isEmpty);
  });

  test('El prospecto se guarda y se vuelve a abrir igual', () {
    nuevo(clase: '2027-01-12');
    final otro = MotorDoyang.fromJson(m.toJson());
    expect(otro.prospectosAbiertos.single.toJson(), m.prospectos.single.toJson());
  });

  test('El reporte cuenta solo el mes y deja fuera lo cancelado', () {
    final c = m.cargos.firstWhere((c) => c.saldoCentavos >= 20000);
    TicketPago cobrar(String cuando) => m.registrarCobro(
          tutorId: c.tutorId,
          abonosPorCargoId: <String, int>{c.id: 10000},
          metodoPago: MetodoPago.transferencia,
          emitidoEnIso: cuando,
        );
    cobrar('2027-01-05T18:00:00Z');
    final malo = cobrar('2027-01-06T18:00:00Z');
    m.cancelarTicket(
      ticketId: malo.id,
      motivo: 'Cobro equivocado',
      actorUsuarioId: 'dueno-1',
      rolActor: RolUsuario.dueno,
    );
    final r = m.reporteMes('2027-01');
    expect(r.cobradoCentavos, 10000);
    expect(r.cobradoPorMetodo[MetodoPago.transferencia], 10000);
    expect(r.recibosCancelados, 1);
    expect(r.quedoCentavos, 10000);
    expect(r.grupos.every((g) => g.asistenciaPct == null), isTrue);

    final nov = m.reporteMes('2026-11');
    expect(nov.gastosCentavos, 50000);
    expect(nov.quedoCentavos, nov.cobradoCentavos - 50000 - nov.sueldosCentavos);
    expect(
      () => m.reporteMes('2027-01', rolActor: RolUsuario.recepcion),
      throwsStateError,
    );
  });

  test('Inicio solo suma lo cobrado y los honorarios del mes en curso', () {
    // El único recibo de ejemplo es de noviembre.
    expect(m.ingresosObtenidosCentavos, 0);
    final antes = m.sueldosMensualesEstimadosCentavos;
    for (final dia in <String>['2026-12-20', '2027-01-08']) {
      m.registrarGasto(
        categoria: CategoriaGasto.nominaInstructores,
        concepto: 'Clase extra',
        montoCentavos: 30000,
        metodoPago: MetodoPago.efectivo,
        fechaIso: dia,
      );
    }
    expect(m.sueldosMensualesEstimadosCentavos, antes + 30000);
  });

  test('Quien se da de alta cuenta en su mes y editarlo no mueve la fecha', () {
    final base = m.alumnosActivos.first;
    expect(m.reporteMes('2027-01').altas, 0);
    m.registrarAlumno(Alumno.fromJson(<String, dynamic>{...base.toJson(), 'id': 'nuevo-1'}));
    relojDoyang = () => DateTime(2027, 2, 3, 12);
    m.editarAlumno(alumnoId: 'nuevo-1', nombre: 'Otro');
    expect(m.reporteMes('2027-01').altas, 1);
    expect(m.reporteMes('2027-02').altas, 0);
  });
}
