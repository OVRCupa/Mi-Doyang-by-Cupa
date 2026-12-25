import 'dart:convert';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  const id = 'alumno-mateo';
  const mes = '2027-03';

  MotorDoyang base() => MotorDoyang.demo()..colaOutbox.clear();

  MotorDoyang copia(MotorDoyang m) =>
      MotorDoyang.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>);

  void cuotas(MotorDoyang m, {int? mes, int? examen, int? torneo, bool ajustar = false}) =>
      m.guardarCuotasAlumno(
        alumnoId: id,
        mensualidadCentavos: mes,
        examenCentavos: examen,
        torneoCentavos: torneo,
        ajustarSinPagar: ajustar,
      );

  CargoCuenta examen(MotorDoyang m) {
    final conv = m.crearExamen(titulo: 'Prueba', fechaIso: '2027-03-20', sinodal: 'S');
    final i = m.inscribirAlumnoExamen(
      convocatoriaId: conv.id,
      alumnoId: id,
      consentimientoTutorAceptado: true,
      excepcionAutorizada: true,
    );
    return m.cargos.firstWhere((c) => c.id == i.cargoId);
  }

  CargoCuenta torneo(MotorDoyang m) {
    m.inscripcionesTorneo.removeWhere((i) => i.alumnoId == id);
    final i = m.inscribirAlumnoTorneo(
      torneoId: m.torneos.first.id,
      alumnoId: id,
      modalidad: ModalidadTorneo.kyorugi,
      pesoKgRegistrado: 36,
      categoriaDivision: 'x',
      responsivaTutorAceptada: true,
    );
    return m.cargos.firstWhere((c) => c.id == i.cargoId);
  }

  test('Becado en examen y torneo: queda inscrito y no debe nada', () {
    final m = base();
    cuotas(m, examen: 0, torneo: 0);
    for (final c in <CargoCuenta>[examen(m), torneo(m)]) {
      expect((c.totalCentavos, c.saldoCentavos, c.estado), (0, 0, EstadoCargo.pagado));
      expect(c.concepto, endsWith('(Becado)'));
      expect(m.cargosPendientesTutor(c.tutorId).any((x) => x.id == c.id), isFalse);
    }
    // La beca de examen y torneo no toca la mensualidad.
    expect(m.mensualidadesPorGenerar(mes).any((c) => c.alumnoId == id), isTrue);
  });

  test('Monto distinto en cada concepto, y se conserva al guardar y abrir', () {
    final m = base();
    cuotas(m, mes: 30000, examen: 20000, torneo: 10000);
    final n = copia(m);
    expect(examen(n).totalCentavos, 20000);
    expect(torneo(n).totalCentavos, 10000);
    expect(
      n.mensualidadesPorGenerar(mes).firstWhere((c) => c.alumnoId == id).totalCentavos,
      30000,
    );
    cuotas(n);
    expect(n.obtenerAlumnoPorId(id).tieneCuotaEspecial, isFalse);
    expect(torneo(n).totalCentavos, n.torneos.first.cuotaCentavos);
  });

  test('Los cobros anteriores solo cambian si se pide, y nunca los que tienen pagos', () {
    final m = base();
    m.cargos.removeWhere((c) => c.alumnoId == id);
    final e = examen(m);
    final t = torneo(m);
    final mens = m.generarMensualidadesAcademia(mes).firstWhere((c) => c.alumnoId == id);
    m.registrarCobro(
      tutorId: t.tutorId,
      abonosPorCargoId: <String, int>{t.id: 100},
      metodoPago: MetodoPago.efectivo,
    );
    CargoCuenta ver(CargoCuenta c) => m.cargos.firstWhere((x) => x.id == c.id);

    cuotas(m, mes: 0, examen: 0, torneo: 0);
    expect(ver(e).saldoCentavos, e.saldoCentavos);
    expect(m.cobrosPorAjustar(m.obtenerAlumnoPorId(id)), hasLength(2));

    m.colaOutbox.clear();
    cuotas(m, mes: 0, examen: 0, torneo: 0, ajustar: true);
    expect(ver(mens).estado, EstadoCargo.cancelado);
    expect((ver(e).totalCentavos, ver(e).estado), (0, EstadoCargo.pagado));
    expect(ver(t).totalCentavos, t.totalCentavos);
    expect(
      m.colaOutbox.map((x) => x.tipoOperacion),
      unorderedEquals(<String>['ANULAR_CARGO', 'REGISTRAR_CARGO']),
    );
  });

  test('Ajustar conserva el recargo y quita el descuento de hermano del concepto', () {
    final m = base();
    m.cargos.removeWhere((c) => c.alumnoId == id);
    final c = m.generarMensualidadesAcademia(mes).firstWhere((c) => c.alumnoId == id);
    m.registrarCargo(
      c.copyWith(
        concepto: '${c.concepto} (Desc. hermano 10%)',
        recargoCentavos: 5000,
        totalCentavos: c.totalCentavos + 5000,
        saldoCentavos: c.totalCentavos + 5000,
      ),
    );
    cuotas(m, mes: 30000, ajustar: true);
    final n = m.cargos.firstWhere((x) => x.id == c.id);
    expect((n.totalCentavos, n.saldoCentavos, n.descuentoCentavos), (35000, 35000, 0));
    expect(n.concepto, isNot(contains('hermano')));
  });

  test('Solo el dueño, sin montos negativos', () {
    final m = base();
    expect(
      () => m.guardarCuotasAlumno(
        alumnoId: id,
        mensualidadCentavos: 0,
        examenCentavos: null,
        torneoCentavos: null,
        rolActor: RolUsuario.recepcion,
      ),
      throwsStateError,
    );
    expect(() => cuotas(m, examen: -1), throwsArgumentError);
    expect(m.obtenerAlumnoPorId(id).tieneCuotaEspecial, isFalse);
  });
}
