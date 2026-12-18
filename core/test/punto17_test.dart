import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

MotorDoyang _motorBase() => MotorDoyang(
      academia: AcademiaConfig(
        id: 'acad-1',
        nombre: 'Leones Woo',
        lema: 'Disciplina',
        telefono: '6621234567',
        direccion: 'Av. Ejemplo 123',
        colorPrimarioHex: '#1F4FD1',
        prefijoCaja: 'CAJA1',
        diaLimitePago: 10,
        mensualidadBaseCentavos: 65000,
        inscripcionCentavos: 0,
        recargoMoraCentavos: 0,
        descuentoSegundoHermanoPct: 30,
        descuentoTercerHermanoPct: 30,
      ),
    );

TutorFamilia _tutor(MotorDoyang m, String id) => m.registrarTutor(
      TutorFamilia(
        id: id,
        academiaId: m.academia.id,
        nombreCompleto: 'Laura Ramírez',
        telefonoWhatsapp: '6625550101',
        correo: 'laura@ejemplo.mx',
        parentesco: 'Madre',
        consentimiento: ConsentimientoTutor(
          tutorId: id,
          declaracionPatriaPotestad: true,
          aceptoAvisoIntegral: true,
          versionAviso: 'v1',
          registradoEnIso: '2026-08-01T10:00:00Z',
        ),
      ),
    );

Alumno _alumno(
  MotorDoyang m,
  String id,
  String tutorId, {
  String nombre = 'Mateo',
  String apellidos = 'Ramírez',
  String desde = '2026-08-01',
}) =>
    m.registrarAlumno(
      Alumno(
        id: id,
        academiaId: m.academia.id,
        tutorId: tutorId,
        nombre: nombre,
        apellidos: apellidos,
        fechaNacimientoIso: '2016-05-10',
        sexoRama: SexoRama.varonil,
        gradoActualId: 'grado-10-kup',
        fechaUltimoGradoIso: desde,
        asistenciasEnGradoActual: 0,
        horarioGrupo: '',
        activo: true,
        bloqueadoArco: false,
        codigoQr: 'QR-$id',
      ),
    );

void main() {
  group('Punto 17 · Horario por día, clase junta y porcentaje de asistencia', () {
    test('Horario por día agrupa días y detecta coincidencia', () {
      final grupoA = GrupoAcademia(
        id: 'grp-a',
        academiaId: 'acad-1',
        nombre: 'Grupo A',
        horarioPorDia: const <int, HorarioDiaGrupo>{
          DateTime.monday: HorarioDiaGrupo(
            diaSemana: DateTime.monday,
            horaInicio: '4:30 PM',
            horaFin: '5:30 PM',
          ),
          DateTime.wednesday: HorarioDiaGrupo(
            diaSemana: DateTime.wednesday,
            horaInicio: '4:30 PM',
            horaFin: '5:30 PM',
          ),
          DateTime.friday: HorarioDiaGrupo(
            diaSemana: DateTime.friday,
            horaInicio: '4:30 PM',
            horaFin: '5:30 PM',
          ),
        },
        instructorId: 'inst-1',
      );

      final grupoB = GrupoAcademia(
        id: 'grp-b',
        academiaId: 'acad-1',
        nombre: 'Grupo B',
        horarioPorDia: const <int, HorarioDiaGrupo>{
          DateTime.tuesday: HorarioDiaGrupo(
            diaSemana: DateTime.tuesday,
            horaInicio: '5:00 PM',
            horaFin: '6:00 PM',
          ),
          DateTime.thursday: HorarioDiaGrupo(
            diaSemana: DateTime.thursday,
            horaInicio: '5:00 PM',
            horaFin: '6:00 PM',
          ),
          DateTime.friday: HorarioDiaGrupo(
            diaSemana: DateTime.friday,
            horaInicio: '4:30 PM',
            horaFin: '5:30 PM',
          ),
        },
        instructorId: 'inst-1',
      );

      expect(
        grupoA.resumenHorariosAgrupados(),
        equals(<String>['Lun, Mié y Vie · 4:30 a 5:30 PM']),
      );
      expect(
        grupoB.resumenHorariosAgrupados(),
        equals(<String>[
          'Mar y Jue · 5:00 a 6:00 PM',
          'Vie · 4:30 a 5:30 PM',
        ]),
      );
      expect(grupoA.coincideCon(grupoB, DateTime.friday), isTrue);
      expect(grupoA.coincideCon(grupoB, DateTime.monday), isFalse);

      final rehidratado = GrupoAcademia.fromJson(grupoB.toJson());
      expect(rehidratado.horarioPorDia.length, 3);
      expect(rehidratado.coincideCon(grupoA, DateTime.friday), isTrue);
    });

    test('Clase junta en viernes une ambos grupos y suma asistencia a su propio grupo', () {
      final motor = _motorBase();
      final t1 = _tutor(motor, 't-1');
      final alA = _alumno(motor, 'al-a', t1.id, nombre: 'Mateo', desde: '2026-09-01');
      final alB = _alumno(motor, 'al-b', t1.id, nombre: 'Sofía', desde: '2026-09-01');

      final grpA = motor.guardarGrupoAcademia(
        id: 'grp-a',
        nombre: 'Grupo A',
        horarioPorDia: const <int, HorarioDiaGrupo>{
          DateTime.monday: HorarioDiaGrupo(diaSemana: DateTime.monday, horaInicio: '4:30 PM', horaFin: '5:30 PM'),
          DateTime.friday: HorarioDiaGrupo(diaSemana: DateTime.friday, horaInicio: '4:30 PM', horaFin: '5:30 PM'),
        },
        instructorId: 'inst-1',
        alumnosIds: <String>[alA.id],
      );
      final grpB = motor.guardarGrupoAcademia(
        id: 'grp-b',
        nombre: 'Grupo B',
        horarioPorDia: const <int, HorarioDiaGrupo>{
          DateTime.tuesday: HorarioDiaGrupo(diaSemana: DateTime.tuesday, horaInicio: '5:00 PM', horaFin: '6:00 PM'),
          DateTime.friday: HorarioDiaGrupo(diaSemana: DateTime.friday, horaInicio: '4:30 PM', horaFin: '5:30 PM'),
        },
        instructorId: 'inst-1',
        alumnosIds: <String>[alB.id],
      );

      // 2026-12-18 es viernes
      final clasesViernes = motor.clasesDelDia('2026-12-18');
      expect(clasesViernes.length, 1);
      expect(clasesViernes.first.esClaseJunta, isTrue);
      expect(
        clasesViernes.first.grupos.map((g) => g.id),
        containsAll(<String>[grpA.id, grpB.id]),
      );

      motor.guardarPaseDeLista(
        fechaDiaIso: '2026-12-18',
        estadosPorAlumnoId: <String, EstadoAsistencia>{
          alA.id: EstadoAsistencia.presente,
          alB.id: EstadoAsistencia.falta,
        },
        grupoPorAlumnoId: <String, String>{
          alA.id: grpA.id,
          alB.id: grpB.id,
        },
        registradaPorUsuarioId: 'inst-1',
      );

      expect(motor.asistenciaMesGrupo(grpA.id, referencia: DateTime(2026, 12, 18)), 100);
      expect(motor.asistenciaMesGrupo(grpB.id, referencia: DateTime(2026, 12, 18)), 0);
    });

    test('Porcentaje = P / (P + F) con J neutral, y cambio de 80% a 90% actualiza elegibilidad', () {
      final motor = _motorBase();
      final t1 = _tutor(motor, 't-1');
      final al = _alumno(motor, 'al-1', t1.id, desde: '2026-08-01');

      // 19 P, 3 F, 2 J -> 19 / 22 = 86%
      for (var i = 1; i <= 24; i++) {
        final dia = '2026-09-${i.toString().padLeft(2, '0')}';
        final estado = i <= 19
            ? EstadoAsistencia.presente
            : (i <= 22 ? EstadoAsistencia.falta : EstadoAsistencia.justificada);
        motor.guardarPaseDeLista(
          fechaDiaIso: dia,
          estadosPorAlumnoId: <String, EstadoAsistencia>{al.id: estado},
          registradaPorUsuarioId: 'inst-1',
        );
      }

      final resumen = motor.calcularAsistenciaAlumno(al.id);
      expect(resumen.presentes, 19);
      expect(resumen.faltas, 3);
      expect(resumen.justificadas, 2);
      expect(resumen.totalComputables, 22);
      expect(resumen.porcentaje, 86);

      final d1 = motor.evaluarElegibilidadExamen(
        al.id,
        fechaReferencia: DateTime(2026, 12, 18),
      );
      expect(d1.cumpleAsistencias, isTrue);
      expect(d1.porcentajeAsistenciaActual, 86);

      final sig = d1.siguienteGrado!;
      motor.guardarGrado(sig.copyWith(porcentajeAsistenciaMinimo: 90));

      final d2 = motor.evaluarElegibilidadExamen(
        al.id,
        fechaReferencia: DateTime(2026, 12, 18),
      );
      expect(d2.cumpleAsistencias, isFalse);
      expect(d2.porcentajeAsistenciaRequerido, 90);
    });
  });
}
