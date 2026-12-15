// Dos aparatos de recepción (la computadora y una tablet) trabajan sin internet
// y luego se juntan por el servidor central. Nada de lo cobrado se pierde y los
// dos terminan viendo lo mismo.
import 'dart:convert';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

const _sofia = 'cargo-mens-sofia-2026-11'; // $720.00 pendiente, familia Hernández
const _diego = 'cargo-mens-diego-2026-11'; // $800.00 pendiente, familia Ramírez
const _laura = 'tutor-laura';
const _carlos = 'tutor-carlos';

/// Lo mismo que hace el servidor: guarda en orden lo que manda cada aparato y
/// le entrega a cada uno lo que llegó después de lo último que pidió.
class _Servidor {
  final List<CambioRemoto> registro = <CambioRemoto>[];
  final Map<MotorDoyang, int> _enviados = <MotorDoyang, int>{};

  void subir(MotorDoyang aparato, {String rol = 'recepcion'}) {
    final desde = _enviados[aparato] ?? 0;
    for (final e in aparato.colaOutbox.skip(desde)) {
      registro.add(CambioRemoto.fromJson(<String, dynamic>{
        'secuencia': registro.length + 1,
        'id': e.id,
        'tipoOperacion': e.tipoOperacion,
        'entidadId': e.entidadId,
        'payload': jsonDecode(jsonEncode(e.payload)),
        'rolOrigen': rol,
        'usuarioOrigen': '$rol-1',
        'creadoEnIso': e.creadoEnIso,
      }));
    }
    _enviados[aparato] = aparato.colaOutbox.length;
    // Como la app: lo que el servidor recibió queda marcado como enviado.
    aparato.marcarOutboxSincronizado();
  }

  ResultadoCambiosRemotos bajar(MotorDoyang aparato) => aparato.aplicarCambiosRemotos(
        registro.where((c) => c.secuencia > aparato.ultimaSecuenciaCambiosRemotos).toList(),
      );

  /// Los dos suben lo suyo y bajan lo del otro.
  List<ResultadoCambiosRemotos> juntar(MotorDoyang a, MotorDoyang b) {
    subir(a);
    subir(b);
    return <ResultadoCambiosRemotos>[bajar(a), bajar(b)];
  }
}

/// Un aparato recién instalado con los datos de la academia y su propio prefijo.
MotorDoyang _aparato(String prefijo) {
  final datos = jsonDecode(jsonEncode(MotorDoyang.demo().aEstadoParaServidor()))
      as Map<String, dynamic>;
  return MotorDoyang.fromJson(datos)..asignarPrefijoAparato(prefijo);
}

CargoCuenta _cargo(MotorDoyang m, String id) => m.cargos.firstWhere((c) => c.id == id);

/// Lo que los dos aparatos deben ver igual.
Map<String, dynamic> _cuentas(MotorDoyang m) => <String, dynamic>{
      'cargos': {for (final c in m.cargos) c.id: jsonEncode(c.toJson())},
      'tickets': {
        for (final t in m.tickets) t.id: jsonEncode(t.toJson()..remove('sincronizadoNube')),
      },
      'gastos': {for (final g in m.gastos) g.id: jsonEncode(g.toJson())},
      'alumnos': {for (final a in m.alumnos) a.id: jsonEncode(a.toJson())},
    };

TicketPago _cobrar(MotorDoyang m, String tutorId, Map<String, int> abonos) => m.registrarCobro(
      tutorId: tutorId,
      abonosPorCargoId: abonos,
      metodoPago: MetodoPago.efectivo,
      emitidoEnIso: '2026-12-15T17:30:00Z',
    );

void main() {
  setUp(() => relojDoyang = () => DateTime.utc(2026, 11, 23, 18));
  tearDown(() => relojDoyang = DateTime.now);

  test('Cada aparato arma folios e ids con su propio prefijo y no se repiten', () {
    final pc = _aparato('CAJA1');
    final tablet = _aparato('TAB1');
    final enPc = _cobrar(pc, _laura, <String, int>{_sofia: 72000});
    final enTablet = _cobrar(tablet, _carlos, <String, int>{_diego: 80000});

    // El demo ya trae el folio CAJA1-2026-00001.
    expect(enPc.folio, 'CAJA1-2026-00002');
    expect(enTablet.folio, 'TAB1-2026-00001');
    expect(enPc.id, isNot(enTablet.id));
    expect(tablet.colaOutbox.every((e) => e.id.startsWith('outbox-TAB1-')), isTrue);

    final r = _Servidor().juntar(pc, tablet);
    expect(r.every((x) => x.omitidos.isEmpty && x.avisos.isEmpty), isTrue);
    expect(_cuentas(pc), _cuentas(tablet));
    expect(_cargo(pc, _sofia).estado, EstadoCargo.pagado);
    expect(_cargo(pc, _diego).estado, EstadoCargo.pagado);
    expect(pc.tickets.map((t) => t.folio), containsAll(<String>['CAJA1-2026-00002', 'TAB1-2026-00001']));
  });

  test('Dos abonos al mismo cargo en dos cajas se suman', () {
    final pc = _aparato('CAJA1');
    final tablet = _aparato('TAB1');
    _cobrar(pc, _laura, <String, int>{_sofia: 30000});
    _cobrar(tablet, _laura, <String, int>{_sofia: 20000});

    _Servidor().juntar(pc, tablet);
    for (final m in <MotorDoyang>[pc, tablet]) {
      final c = _cargo(m, _sofia);
      expect(c.pagadoCentavos, 50000);
      expect(c.saldoCentavos, 22000);
      expect(c.estado, EstadoCargo.abonadoParcial);
    }
    expect(_cuentas(pc), _cuentas(tablet));
  });

  test('Si dos cajas cobran lo mismo sin internet, se guardan los dos tickets y se avisa', () {
    final pc = _aparato('CAJA1');
    final tablet = _aparato('TAB1');
    _cobrar(pc, _laura, <String, int>{_sofia: 72000});
    _cobrar(tablet, _laura, <String, int>{_sofia: 72000});

    final r = _Servidor().juntar(pc, tablet);
    for (final m in <MotorDoyang>[pc, tablet]) {
      expect(m.tickets.where((t) => t.lineas.any((l) => l.cargoId == _sofia)), hasLength(2));
      expect(_cargo(m, _sofia).estado, EstadoCargo.pagado);
      expect(_cargo(m, _sofia).saldoCentavos, 0);
    }
    expect(r[0].avisos.single, contains(r'$720.00'));
    expect(r[1].avisos.single, contains('de más'));
    // El dinero de los dos tickets sí cuenta en caja.
    expect(pc.tickets.where((t) => !t.cancelado).fold<int>(0, (s, t) => s + t.totalPagadoCentavos),
        tablet.tickets.where((t) => !t.cancelado).fold<int>(0, (s, t) => s + t.totalPagadoCentavos));
  });

  test('Un cargo nuevo de la tablet se cobra en la computadora y la tablet lo ve pagado', () {
    final pc = _aparato('CAJA1');
    final tablet = _aparato('TAB1');
    final servidor = _Servidor();
    tablet.registrarCargo(CargoCuenta(
      id: 'cargo-dobok-tab',
      academiaId: tablet.academia.id,
      tutorId: _carlos,
      tipo: TipoCargo.equipo,
      concepto: 'Dobok talla 3',
      subtotalCentavos: 65000,
      totalCentavos: 65000,
      saldoCentavos: 65000,
      fechaVencimientoIso: '2026-12-20',
      estado: EstadoCargo.pendiente,
    ));
    servidor.juntar(pc, tablet);
    expect(_cargo(pc, 'cargo-dobok-tab').saldoCentavos, 65000);

    _cobrar(pc, _carlos, <String, int>{'cargo-dobok-tab': 65000});
    servidor.juntar(pc, tablet);
    expect(_cargo(tablet, 'cargo-dobok-tab').estado, EstadoCargo.pagado);
    expect(_cuentas(pc), _cuentas(tablet));
  });

  test('Un cargo que llega después no borra un abono hecho aquí', () {
    final pc = _aparato('CAJA1');
    final tablet = _aparato('TAB1');
    final servidor = _Servidor();
    _cobrar(pc, _carlos, <String, int>{_diego: 30000});
    // La tablet, sin saber del abono, le pone recargo al mismo cargo.
    tablet.registrarCargo(_cargo(tablet, _diego).copyWith(recargoCentavos: 5000, totalCentavos: 85000, saldoCentavos: 85000));

    servidor.juntar(pc, tablet);
    for (final m in <MotorDoyang>[pc, tablet]) {
      final c = _cargo(m, _diego);
      expect(c.totalCentavos, 85000);
      expect(c.pagadoCentavos, 30000);
      expect(c.saldoCentavos, 55000);
    }
  });

  test('Cancelar un ticket en un aparato regresa el saldo en el otro', () {
    final pc = _aparato('CAJA1');
    final tablet = _aparato('TAB1');
    final servidor = _Servidor();
    final ticket = _cobrar(tablet, _carlos, <String, int>{_diego: 80000});
    servidor.juntar(pc, tablet);
    expect(_cargo(pc, _diego).estado, EstadoCargo.pagado);

    pc.cancelarTicket(ticketId: ticket.id, motivo: 'Se cobró al alumno equivocado', actorUsuarioId: 'dueno-1');
    servidor.juntar(pc, tablet);
    expect(tablet.tickets.firstWhere((t) => t.id == ticket.id).cancelado, isTrue);
    expect(_cargo(tablet, _diego).saldoCentavos, 80000);
    expect(_cargo(tablet, _diego).estado, EstadoCargo.pendiente);
    expect(_cuentas(pc), _cuentas(tablet));
  });

  test('Alumnos y gastos de un aparato llegan al otro; gana el último cambio', () {
    final pc = _aparato('CAJA1');
    final tablet = _aparato('TAB1');
    final servidor = _Servidor();
    final mateo = pc.alumnos.firstWhere((a) => a.id == 'alumno-mateo');
    pc.registrarAlumno(mateo.copyWith(apellidos: 'Hernández (PC)'));
    servidor.subir(pc);
    tablet.registrarAlumno(mateo.copyWith(apellidos: 'Hernández (tablet)'));
    servidor.subir(tablet);
    final gasto = tablet.registrarGasto(
      concepto: 'Garrafones de agua',
      categoria: CategoriaGasto.values.first,
      montoCentavos: 12000,
      rolActor: RolUsuario.recepcion,
    );
    tablet.cancelarGasto(gastoId: gasto.id, motivo: 'Se capturó dos veces', rolActor: RolUsuario.recepcion);
    servidor.juntar(pc, tablet);

    for (final m in <MotorDoyang>[pc, tablet]) {
      expect(m.alumnos.firstWhere((a) => a.id == 'alumno-mateo').apellidos, 'Hernández (tablet)');
      expect(m.gastos.firstWhere((g) => g.id == gasto.id).cancelado, isTrue);
    }
  });

  test('Un cambio que este aparato aún no sube no se pisa con uno más viejo de otro', () {
    final pc = _aparato('CAJA1');
    final tablet = _aparato('TAB1');
    final servidor = _Servidor();
    final mateo = pc.alumnos.firstWhere((a) => a.id == 'alumno-mateo');
    pc.registrarAlumno(mateo.copyWith(apellidos: 'Hernández (PC)'));
    servidor.subir(pc);
    // La tablet estaba sin internet y lo corrigió después.
    tablet.registrarAlumno(mateo.copyWith(apellidos: 'Hernández (tablet)'));
    servidor.bajar(tablet);
    expect(tablet.alumnos.firstWhere((a) => a.id == 'alumno-mateo').apellidos, 'Hernández (tablet)');
    servidor.juntar(pc, tablet);
    expect(pc.alumnos.firstWhere((a) => a.id == 'alumno-mateo').apellidos, 'Hernández (tablet)');
  });

  test('Lo que el aparato mandó y le regresa no se aplica dos veces', () {
    final pc = _aparato('CAJA1');
    final servidor = _Servidor();
    _cobrar(pc, _laura, <String, int>{_sofia: 30000});
    servidor.subir(pc);
    final r = servidor.bajar(pc);
    expect(r.aplicados, 0);
    expect(r.omitidos, isEmpty);
    expect(_cargo(pc, _sofia).pagadoCentavos, 30000);
    expect(pc.ultimaSecuenciaCambiosRemotos, servidor.registro.length);
  });

  test('Un celular de familia no puede meter cobros ni alumnos', () {
    final pc = _aparato('CAJA1');
    final falso = _aparato('TAB9');
    final servidor = _Servidor();
    _cobrar(falso, _laura, <String, int>{_sofia: 72000});
    servidor.subir(falso, rol: 'tutor');
    final r = servidor.bajar(pc);
    expect(r.aplicados, 0);
    expect(r.omitidos.single.motivo, contains('recepción'));
    expect(_cargo(pc, _sofia).saldoCentavos, 72000);
  });

  test('El prefijo es de cada aparato: se guarda aquí pero no viaja al servidor', () {
    final pc = _aparato('CAJA1');
    expect(MotorDoyang.fromJson(pc.toJson()).prefijoAparato, 'CAJA1');
    expect(pc.aEstadoParaServidor().containsKey('prefijoAparatoOpcional'), isFalse);
    expect(() => pc.asignarPrefijoAparato('caja 1'), throwsArgumentError);
    expect(() => pc.asignarPrefijoAparato('X'), throwsArgumentError);
    pc.asignarPrefijoAparato('tab2');
    expect(pc.prefijoAparato, 'TAB2');
    // Sin prefijo propio usa el de la caja de la academia, como antes.
    final viejo = MotorDoyang.demo();
    expect(viejo.prefijoAparato, viejo.academia.prefijoCaja.toUpperCase());
  });

  test('Lo propio se reconoce aunque la cola ya no lo guarde', () {
    final pc = _aparato('CAJA1');
    final servidor = _Servidor();
    _cobrar(pc, _laura, <String, int>{_sofia: 30000});
    servidor.subir(pc);
    // La app solo conserva los últimos enviados.
    pc.colaOutbox.clear();
    final r = servidor.bajar(pc);
    expect(r.aplicados, 0);
    expect(r.omitidos, isEmpty);
    expect(_cargo(pc, _sofia).pagadoCentavos, 30000);
  });

  test(
    'Sin prefijo del servidor, lo de otro aparato con el mismo prefijo sí se aplica',
    () {
      // Dos aparatos viejos con el prefijo de la academia: solo la cola dice qué es propio.
      final datos =
          jsonDecode(jsonEncode(MotorDoyang.demo().aEstadoParaServidor()))
              as Map<String, dynamic>;
      final pc = MotorDoyang.fromJson(datos);
      final otro = MotorDoyang.fromJson(
        jsonDecode(jsonEncode(datos)) as Map<String, dynamic>,
      )..asignarPrefijoAparato(pc.prefijoAparato);
      final servidor = _Servidor();
      otro.registrarGasto(
        concepto: 'Agua',
        montoCentavos: 5000,
        categoria: CategoriaGasto.otros,
        fechaIso: '2026-12-15',
      );
      servidor.subir(otro);
      final r = servidor.bajar(pc);
      expect(r.aplicados, 1);
    },
  );

  test('El aviso de pago de más sale en el resumen y pide atención', () {
    final pc = _aparato('CAJA1');
    final tablet = _aparato('TAB1');
    _cobrar(pc, _laura, <String, int>{_sofia: 72000});
    _cobrar(tablet, _laura, <String, int>{_sofia: 72000});
    final r = _Servidor().juntar(pc, tablet);
    expect(r[1].necesitaAtencion, isTrue);
    expect(r[1].resumen, contains('de más'));
    expect(r[1].resumen, startsWith('Llegó 1 cambio de otro aparato'));
  });
}
