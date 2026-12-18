import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  group('Cambios 17 dic · Nómina mensual, Grupos y Grupos de examen', () {
    test('1.1.1 · Instructor semanal en mes de 5 semanas: marca 2, desmarca 1 y queda 1 de 5', () {
      // Mayo 2026 tiene 5 viernes: 1, 8, 15, 22, 29.
      final motor = MotorDoyang.demo();
      final puesto = motor.guardarPuestoPersonal(nombre: 'Instructor');
      final persona = motor.guardarPersonalAcademia(
        nombre: 'Itzel Woo',
        puestoId: puesto.id,
        montoSueldoCentavos: 150000,
        periodoSueldo: PeriodoSueldo.semanal,
      );

      final resumenInicial = motor.resumenPagosMesPersonal(
        persona.id,
        anio: 2026,
        mes: 5,
      );
      expect(resumenInicial.totalEsperados, 5);
      expect(resumenInicial.entregados, 0);

      final pago1 = motor.marcarPagoMesPersonal(
        personalId: persona.id,
        anio: 2026,
        mes: 5,
        indiceCasilla: 0,
        fechaCasillaIso: resumenInicial.casillas[0].fechaIso,
        marcadoPorNombre: 'María Jesús',
      );
      final pago2 = motor.marcarPagoMesPersonal(
        personalId: persona.id,
        anio: 2026,
        mes: 5,
        indiceCasilla: 1,
        fechaCasillaIso: resumenInicial.casillas[1].fechaIso,
        marcadoPorNombre: 'María Jesús',
      );

      var resumen = motor.resumenPagosMesPersonal(persona.id, anio: 2026, mes: 5);
      expect(resumen.entregados, 2);
      expect(pago1.marcadoPorNombreOpcional, 'María Jesús');

      motor.desmarcarPagoMesPersonal(pagoSueldoId: pago2.id);
      resumen = motor.resumenPagosMesPersonal(persona.id, anio: 2026, mes: 5);
      expect(resumen.entregados, 1);
      expect(motor.pagosDePersonal(persona.id).length, 1);

      // Mes nuevo (junio 2026) arranca en 0.
      final junio = motor.resumenPagosMesPersonal(persona.id, anio: 2026, mes: 6);
      expect(junio.entregados, 0);
    });

    test('4 · Eliminar grupo con 3 alumnos conserva los 3 alumnos y los marca sin grupo', () {
      final motor = MotorDoyang.demo();
      final grupo = motor.guardarGrupoAcademia(
        nombre: 'Tigres A',
        nivel: NivelGrupo.intermedio,
        diasTexto: 'Lun, Mié, Vie',
        horaInicio: '17:00',
        horaFin: '18:00',
        instructorId: 'inst-1',
        instructoresIds: const <String>['inst-1', 'inst-2'],
      );

      for (final a in motor.alumnos.take(3)) {
        motor.actualizarAlumnoEnGrupo(
          grupoId: grupo.id,
          alumnoId: a.id,
          asignar: true,
        );
      }
      expect(motor.alumnos.take(3).every((a) => motor.alumnoTieneGrupoActivo(a.id)), isTrue);

      final cantidadSinGrupo = motor.eliminarGrupoAcademia(grupoId: grupo.id);
      expect(cantidadSinGrupo, 3);
      expect(motor.alumnos.length, greaterThanOrEqualTo(3));
      for (final a in motor.alumnos.take(3)) {
        expect(motor.alumnoTieneGrupoActivo(a.id), isFalse);
      }
    });

    test('4.1 · Mover alumno entre grupos de examen conserva calificaciones y grupo de clase', () {
      final motor = MotorDoyang.demo();
      final grupoClase = motor.guardarGrupoAcademia(
        nombre: 'Grupo Clase A',
        nivel: NivelGrupo.basico,
        diasTexto: 'Mar, Jue',
        horaInicio: '16:00',
        horaFin: '17:00',
        instructorId: 'inst-1',
      );
      final alumno = motor.alumnos.first;
      motor.actualizarAlumnoEnGrupo(
        grupoId: grupoClase.id,
        alumnoId: alumno.id,
        asignar: true,
      );

      final conv = motor.crearExamen(
        titulo: 'Examen Diciembre',
        fechaIso: hoyIso(),
        sinodal: 'Sinodal Prueba',
      );
      final gExB = motor.guardarGrupoExamen(
        convocatoriaId: conv.id,
        nombre: 'Grupo Examen B',
        instructoresIds: const <String>['inst-1'],
      );
      final gExC = motor.guardarGrupoExamen(
        convocatoriaId: conv.id,
        nombre: 'Grupo Examen C',
        instructoresIds: const <String>['inst-2'],
      );

      final ins = InscripcionExamen(
        id: 'ins-41',
        convocatoriaId: conv.id,
        alumnoId: alumno.id,
        gradoActualId: alumno.gradoActualId,
        gradoAspiradoId: 'kup-9',
        cargoId: 'cargo-test',
        consentimientoTutorAceptado: true,
        grupoExamenIdOpcional: gExB.id,
        evaluacionOpcional: EvaluacionExamen(
          calificaciones: const <SeccionExamen, double>{
            SeccionExamen.soguiKisul: 9.0,
          },
          evaluadoEnIso: hoyIso(),
        ),
      );
      motor.inscripcionesExamen.add(ins);

      motor.moverInscripcionesAGrupoExamen(
        convocatoriaId: conv.id,
        inscripcionIds: <String>[ins.id],
        grupoExamenId: gExC.id,
      );

      final movida = motor.inscripcionesExamen.firstWhere((i) => i.id == ins.id);
      expect(movida.grupoExamenIdOpcional, gExC.id);
      expect(movida.evaluacionOpcional?.calificaciones[SeccionExamen.soguiKisul], 9.0);
      expect(
        motor.gruposAcademia
            .firstWhere((g) => g.id == grupoClase.id)
            .alumnosIds
            .contains(alumno.id),
        isTrue,
      );
    });
  });
}
