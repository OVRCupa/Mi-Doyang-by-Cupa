import 'dart:convert';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  const mes = '2027-03';

  /// Tres hermanos activos en la misma familia.
  MotorDoyang conHermanos() {
    final m = MotorDoyang.demo();
    final tutor = m.tutores.first.id;
    for (var i = 0; i < 3; i++) {
      m.alumnos[i] = m.alumnos[i].copyWith(tutorId: tutor, activo: true);
    }
    for (var i = 3; i < m.alumnos.length; i++) {
      m.alumnos[i] = m.alumnos[i].copyWith(activo: false);
    }
    return m;
  }

  List<CargoCuenta> delMes(MotorDoyang m) =>
      MotorDoyang.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>)
          .mensualidadesPorGenerar(mes);

  void fijos(MotorDoyang m, int dos, int tres) => m.actualizarAcademia(
        m.academia.copyWith(
          mensualidadBaseCentavos: 80000,
          descuentoSegundoHermanoCentavosOpcional: dos,
          descuentoTercerHermanoCentavosOpcional: tres,
        ),
      );

  test('Cantidad fija por hermano, y al quitarla vuelve el porcentaje', () {
    final m = conHermanos();
    fijos(m, 10000, 15050);
    final c = delMes(m);
    expect(c.map((x) => x.totalCentavos), <int>[80000, 70000, 64950]);
    expect(c.map((x) => x.descuentoCentavos), <int>[0, 10000, 15050]);
    expect(c.first.concepto, isNot(contains('Desc.')));
    expect(c.last.concepto, endsWith('(Desc. hermano ${formatearMxn(15050)})'));
    expect(m.colegiaturasMensualesEstimadasCentavos, 80000 + 70000 + 64950);

    m.actualizarAcademia(m.academia.copyWith(limpiarDescuentoFijoHermanos: true));
    expect(delMes(m).map((x) => x.totalCentavos), <int>[80000, 72000, 64000]);
  });

  test('El descuento fijo nunca pasa de la mensualidad ni puede ser negativo', () {
    final m = conHermanos();
    fijos(m, 90000, 0);
    expect(delMes(m).map((x) => x.totalCentavos), <int>[80000, 0, 80000]);
    expect(() => fijos(m, -1, 0), throwsArgumentError);
  });

  test('La beca gana al descuento y al ajustar se quita del concepto', () {
    final m = conHermanos();
    fijos(m, 10000, 10000);
    m.cargos.clear();
    final segundo = m.generarMensualidadesAcademia(mes)[1];
    m.guardarCuotasAlumno(
      alumnoId: segundo.alumnoId!,
      mensualidadCentavos: 30000,
      examenCentavos: null,
      torneoCentavos: null,
      ajustarSinPagar: true,
    );
    final c = m.cargos.firstWhere((x) => x.id == segundo.id);
    expect((c.totalCentavos, c.descuentoCentavos), (30000, 0));
    expect(c.concepto, isNot(contains('Desc.')));
    expect(m.colegiaturasMensualesEstimadasCentavos, 80000 + 30000 + 70000);
  });
}
