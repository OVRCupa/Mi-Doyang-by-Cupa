import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  group('Revisión necesaria en alta masiva y examen (17 dic)', () {
    test('Alumno sin fecha ni tutor se guarda con revisionNecesaria=true; sin cinta o fecha imposible es error', () {
      final motor = MotorDoyang.demo();
      const csv =
          'nombre_tutor,whatsapp_tutor,whatsapp_alterno,nombre_alumno,apellidos_alumno,fecha_nacimiento,rama,cinta_actual\n'
          ',,,Mateo,Luna, ,varonil,Blanca\n'
          'Ana,5512345678,,Sofía,Cruz,10/03/2017,femenil,\n'
          'Luis,551234567,,Pedro,Solís,30/02/2018,varonil,Amarilla\n';

      final previa = previsualizarImportacionCsv(motor, csv);
      expect(previa.length, equals(3));

      // Fila 1: solo nombre, apellidos, rama y cinta -> válida con faltantes
      expect(previa[0].esValida, isTrue);
      expect(previa[0].tieneFaltantesRevision, isTrue);
      expect(
        previa[0].faltantesRevision,
        containsAll(<String>['Fecha de nacimiento', 'Nombre del tutor', 'WhatsApp del tutor']),
      );

      // Fila 2: sin cinta -> error, no se guarda
      expect(previa[1].esValida, isFalse);
      expect(previa[1].errorValidacion, contains('cinta'));

      // Fila 3: fecha imposible (30/02) -> error, no se guarda
      expect(previa[2].esValida, isFalse);
      expect(previa[2].errorValidacion, contains('Fecha de nacimiento inválida'));

      final res = guardarFilasPreviaImportacion(motor, previa, permisoConfirmado: true);
      expect(res.alumnosRegistrados, equals(1));
      final guardado = motor.obtenerAlumnoPorId(res.idsAlumnosCreados.single);
      expect(guardado.revisionNecesaria, isTrue);
      expect(guardado.calcularEdadAnios(), equals(0));

      // Completar los 3 datos quita la marca revisionNecesaria automáticamente
      final actualizado = motor.completarDatosRevisionAlumno(
        alumnoId: guardado.id,
        fechaNacimientoIso: '2016-05-12',
        nombreTutor: 'Carlos Luna',
        whatsappTutor: '5511223344',
      );
      expect(actualizado.revisionNecesaria, isFalse);
      expect(actualizado.fechaNacimientoIso, equals('2016-05-12'));
      final tutor = motor.obtenerTutorPorId(actualizado.tutorId);
      expect(tutor.nombreCompleto, equals('Carlos Luna'));
      expect(tutor.telefonoWhatsapp, equals('5511223344'));
    });

    test('Un alumno con revisionNecesaria puede inscribirse a examen sin bloqueo', () {
      final motor = MotorDoyang.demo();
      const csv =
          'nombre_tutor,whatsapp_tutor,nombre_alumno,apellidos_alumno,fecha_nacimiento,rama,cinta_actual\n'
          ',,Diego,Ríos,,varonil,Blanca\n';
      final previa = previsualizarImportacionCsv(motor, csv);
      final res = guardarFilasPreviaImportacion(motor, previa, permisoConfirmado: true);
      final alumnoId = res.idsAlumnosCreados.single;

      final conv = motor.convocatoriasExamen.first;
      final insc = motor.inscribirAlumnoExamen(
        convocatoriaId: conv.id,
        alumnoId: alumnoId,
        consentimientoTutorAceptado: true,
        excepcionAutorizada: true,
        motivoExcepcionOpcional: 'Autorizado por profesor',
      );
      expect(insc.alumnoId, equals(alumnoId));
    });

    test('Divide nombre completo en nombre y apellidos desde columna única en Excel/CSV', () {
      expect(
        dividirNombreCompletoAlumno('Mateo Luna'),
        equals(('Mateo', 'Luna')),
      );
      expect(
        dividirNombreCompletoAlumno('Valentina Pérez Gómez'),
        equals(('Valentina', 'Pérez Gómez')),
      );
      expect(
        dividirNombreCompletoAlumno('Juan Carlos Pérez Gómez'),
        equals(('Juan Carlos', 'Pérez Gómez')),
      );
      expect(
        dividirNombreCompletoAlumno('Sofía de la Cruz'),
        equals(('Sofía', 'de la Cruz')),
      );

      final motor = MotorDoyang.demo();
      const csv =
          'nombre_completo,rama,cinta_actual\n'
          'Juan Carlos Pérez Gómez,varonil,Blanca\n'
          'Sofía de la Cruz,femenil,Amarilla\n';
      final previa = previsualizarImportacionCsv(motor, csv);
      expect(previa.length, equals(2));
      expect(previa[0].nombreAlumno, equals('Juan Carlos'));
      expect(previa[0].apellidosAlumno, equals('Pérez Gómez'));
      expect(previa[0].esValida, isTrue);
      expect(previa[1].nombreAlumno, equals('Sofía'));
      expect(previa[1].apellidosAlumno, equals('de la Cruz'));
      expect(previa[1].esValida, isTrue);

      final res = guardarFilasPreviaImportacion(motor, previa, permisoConfirmado: true);
      expect(res.alumnosRegistrados, equals(2));
    });
  });
}
