import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  test('resumen del examen: presentaron, primer examen y grado más avanzado', () {
    final motor = MotorDoyang.demo();
    const conv = 'conv-invierno-2026';
    final ids = <String>['alumno-mateo', 'alumno-sofia', 'alumno-diego'];
    final insc = [
      for (final a in ids)
        motor.inscribirAlumnoExamen(
          convocatoriaId: conv,
          alumnoId: a,
          consentimientoTutorAceptado: true,
          excepcionAutorizada: true,
          motivoExcepcionOpcional: 'Prueba',
        ),
    ];
    final grados = [for (final i in insc) motor.obtenerGradoPorId(i.gradoActualId)];
    final inicial = motor.grados.map((g) => g.orden).reduce((a, b) => a < b ? a : b);

    var r = motor.resumenDeExamen(conv);
    expect(r.presentaron, 3);
    expect(r.primeraVez, grados.where((g) => g.orden == inicial).length);
    final maxOrden = grados.map((g) => g.orden).reduce((a, b) => a > b ? a : b);
    expect(r.gradoMasAvanzado!.orden, maxOrden);
    expect(r.alumnosEnGradoMasAvanzado, grados.where((g) => g.orden == maxOrden).length);

    // Quien faltó no cuenta.
    motor.marcarPresenciaExamen(inscripcionExamenId: insc.first.id, presente: false);
    r = motor.resumenDeExamen(conv);
    expect(r.presentaron, 2);

    final texto = r.textoParaCompartir(academia: 'Leones', examen: 'Invierno');
    expect(texto, contains('Presentaron examen: 2 alumnos'));
    expect(texto, contains('Su primer examen:'));
    expect(texto, contains('Grado más avanzado:'));
  });

  test('sin alumnos el resumen no truena', () {
    final r = MotorDoyang.demo().resumenDeExamen('no-existe');
    expect(r.presentaron, 0);
    expect(r.gradoMasAvanzado, isNull);
  });
}
