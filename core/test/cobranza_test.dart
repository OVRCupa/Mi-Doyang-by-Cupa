import 'dart:convert';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  MotorDoyang copia(MotorDoyang m) =>
      MotorDoyang.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>);

  List<CambioRemoto> enviar(MotorDoyang m, {String rol = 'dueno', int desde = 0}) =>
      <CambioRemoto>[
        for (final (n, e) in m.colaOutbox.indexed)
          CambioRemoto(
            secuencia: desde + n + 1,
            id: e.id,
            tipoOperacion: e.tipoOperacion,
            entidadId: e.entidadId,
            payload: jsonDecode(jsonEncode(e.payload)) as Map<String, dynamic>,
            rolOrigen: rol,
            usuarioOrigen: 'u',
            creadoEnIso: e.creadoEnIso,
          ),
      ];

  MotorDoyang base() {
    final m = MotorDoyang.demo();
    m.colaOutbox.clear();
    return m;
  }

  const mes = '2027-03';

  test('Genera el mes de toda la academia una sola vez', () {
    final m = base();
    final activos = m.alumnosActivos.length;
    final previa = m.mensualidadesPorGenerar(mes);
    expect(previa, hasLength(activos));
    expect(m.cargos.where((c) => c.periodoOpcional == mes), isEmpty);
    expect(m.generarMensualidadesAcademia(mes), hasLength(activos));
    expect(m.generarMensualidadesAcademia(mes), isEmpty);
  });

  test('Cuota propia sin descuento de hermano, y beca completa sin cargo', () {
    final m = base();
    m.guardarCuotasAlumno(
      alumnoId: 'alumno-mateo',
      mensualidadCentavos: 45000,
      examenCentavos: null,
      torneoCentavos: null,
    );
    final otro = m.alumnosActivos.firstWhere((a) => a.id != 'alumno-mateo');
    m.guardarCuotasAlumno(
      alumnoId: otro.id,
      mensualidadCentavos: 0,
      examenCentavos: null,
      torneoCentavos: null,
    );
    final g = copia(m).generarMensualidadesAcademia(mes);
    expect(g.firstWhere((c) => c.alumnoId == 'alumno-mateo').totalCentavos, 45000);
    expect(g.where((c) => c.alumnoId == otro.id), isEmpty);
    expect(
      () => m.guardarCuotasAlumno(
        alumnoId: 'alumno-mateo',
        mensualidadCentavos: 0,
        examenCentavos: null,
        torneoCentavos: null,
        rolActor: RolUsuario.recepcion,
      ),
      throwsStateError,
    );
  });

  test('Dos cajas que generan el mismo mes sin internet no duplican el cargo', () {
    final a = base()..asignarPrefijoAparato('CAJA1');
    final b = copia(a)..asignarPrefijoAparato('TAB1');
    a.generarMensualidadesAcademia(mes);
    b.generarMensualidadesAcademia(mes);
    final n = a.cargos.where((c) => c.periodoOpcional == mes).length;
    expect(a.aplicarCambiosRemotos(enviar(b)).omitidos, isEmpty);
    expect(a.cargos.where((c) => c.periodoOpcional == mes).length, n);
  });

  test('Anular: solo dueño, con motivo y sin pagos; no revive ni se vuelve a generar', () {
    final m = base()..asignarPrefijoAparato('CAJA1');
    final otra = copia(m)..asignarPrefijoAparato('TAB1');
    final c = m.generarMensualidadesAcademia(mes).first;
    otra.aplicarCambiosRemotos(enviar(m));
    m.colaOutbox.clear();

    expect(() => m.anularCargo(cargoId: c.id, motivo: ' '), throwsArgumentError);
    expect(
      () => m.anularCargo(cargoId: c.id, motivo: 'x', rolActor: RolUsuario.recepcion),
      throwsStateError,
    );
    m.anularCargo(cargoId: c.id, motivo: 'Se generó por error');
    expect(m.cargosPendientesTutor(c.tutorId).any((x) => x.id == c.id), isFalse);
    expect(m.mensualidadesPorGenerar(mes), isEmpty);

    // Otro aparato le puso recargo antes de enterarse.
    otra.aplicarRecargosMora(fechaCorteIso: '2027-04-20');
    final recargo = enviar(otra, desde: 500).where((x) => x.entidadId == c.id).toList();
    m.aplicarCambiosRemotos(recargo);
    expect(m.cargos.firstWhere((x) => x.id == c.id).estado, EstadoCargo.cancelado);

    otra.colaOutbox.clear();
    otra.aplicarCambiosRemotos(enviar(m, desde: 900));
    expect(otra.cargos.firstWhere((x) => x.id == c.id).estado, EstadoCargo.cancelado);
  });

  test('Un cargo con pagos no se anula, y si ya se cobró en otra caja se avisa', () {
    final m = base()..asignarPrefijoAparato('CAJA1');
    final otra = copia(m)..asignarPrefijoAparato('TAB1');
    final c = m.generarMensualidadesAcademia(mes).first;
    otra.aplicarCambiosRemotos(enviar(m));
    otra.registrarCobro(
      tutorId: c.tutorId,
      abonosPorCargoId: <String, int>{c.id: 10000},
      metodoPago: MetodoPago.efectivo,
    );
    expect(() => otra.anularCargo(cargoId: c.id, motivo: 'x'), throwsStateError);
    m.anularCargo(cargoId: c.id, motivo: 'Error');
    final r = m.aplicarCambiosRemotos(enviar(otra, rol: 'recepcion', desde: 100));
    expect(r.avisos.single, contains('ya se había anulado'));
  });

  test('Adeudos: suma por familia, separa lo vencido y ordena por antigüedad', () {
    final m = base()..cargos.clear();
    final t = m.tutores.first;
    m.agregarCargo(tutorId: t.id, concepto: 'Inscripción', tipo: TipoCargo.inscripcion, montoCentavos: 60000, vencimientoIso: '2027-01-05');
    m.agregarCargo(tutorId: t.id, concepto: 'Playera', montoCentavos: 20000, vencimientoIso: '2027-02-20');
    final a = m.adeudosPorFamilia(hoy: '2027-02-01').single;
    expect((a.saldoCentavos, a.vencidoCentavos, a.desdeIso), (80000, 60000, '2027-01-05'));
    expect(m.adeudosPorFamilia(hoy: '2027-01-05').single.vencido, isFalse);
    expect(() => m.agregarCargo(tutorId: t.id, concepto: '', montoCentavos: 1), throwsArgumentError);
  });

  test('Sin recargo configurado no se marca nada', () {
    final m = base();
    m.actualizarAcademia(m.academia.copyWith(recargoMoraCentavos: 0));
    m.generarMensualidadesAcademia('2025-01');
    expect(m.aplicarRecargosMora(), 0);
    expect(m.mensualidadesPorRecargar(), 0);
  });

  test('Cierre de caja: cuenta efectivo cobrado y gastado, y pide nota si no cuadra', () {
    final m = base()..tickets.clear()..gastos.clear();
    final t = m.tutores.first;
    final c = m.agregarCargo(tutorId: t.id, concepto: 'Playera', montoCentavos: 30000);
    m.registrarCobro(
      tutorId: t.id,
      abonosPorCargoId: <String, int>{c.id: 30000},
      metodoPago: MetodoPago.efectivo,
    );
    m.registrarGasto(
      concepto: 'Agua',
      categoria: CategoriaGasto.otros,
      montoCentavos: 5000,
      metodoPago: MetodoPago.efectivo,
    );
    expect(
      () => m.cerrarCaja(fondoInicialCentavos: 10000, contadoCentavos: 30000, cerradoPor: 'Ana'),
      throwsArgumentError,
    );
    final cierre =
        m.cerrarCaja(fondoInicialCentavos: 10000, contadoCentavos: 35000, cerradoPor: 'Ana');
    expect(cierre.diferenciaCentavos, 0);
    expect(copia(m).cierresCaja.single.esperadoCentavos, 35000);
  });

  test('Baja con motivo y reingreso', () {
    final m = base();
    expect(
      () => m.editarAlumno(alumnoId: 'alumno-mateo', activo: false, motivoBaja: ' '),
      throwsArgumentError,
    );
    m.editarAlumno(alumnoId: 'alumno-mateo', activo: false, motivoBaja: 'Se mudó');
    final a = copia(m).obtenerAlumnoPorId('alumno-mateo');
    expect((a.activo, a.motivoBajaOpcional, a.fechaBajaIsoOpcional), (false, 'Se mudó', hoyIso()));
    final b = m.editarAlumno(alumnoId: 'alumno-mateo', activo: true);
    expect((b.activo, b.motivoBajaOpcional, b.fechaBajaIsoOpcional), (true, null, null));
  });
}
