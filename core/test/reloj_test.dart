import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  tearDown(() => relojDoyang = DateTime.now);

  group('Reloj de dominio (hora local y UTC)', () {
    test('hoyIso y periodoActual devuelven el día y mes locales aunque en UTC ya sea el día siguiente', () {
      final nocheLocal = DateTime(2026, 11, 23, 21, 45);
      relojDoyang = () => nocheLocal.toUtc();

      expect(hoyIso(), equals('2026-11-23'));
      expect(periodoActual(), equals('2026-11'));

      final instante = ahoraIso();
      expect(instante, endsWith('Z'));
      expect(DateTime.parse(instante), equals(nocheLocal.toUtc()));
    });

    test('asistencia sin fecha usa hoyIso y ahoraIso del reloj', () {
      final momentoClase = DateTime(2027, 4, 8, 20, 15);
      relojDoyang = () => momentoClase;

      final motor = MotorDoyang.demo();
      final asistenciasAntes =
          motor.obtenerAlumnoPorId('alumno-mateo').asistenciasEnGradoActual;

      final asistencia = motor.registrarAsistencia(
        alumnoId: 'alumno-mateo',
      );

      expect(asistencia.fechaDiaIso, equals('2027-04-08'));
      expect(
        asistencia.registradaEnIso,
        equals(momentoClase.toUtc().toIso8601String()),
      );
      expect(
        motor.obtenerAlumnoPorId('alumno-mateo').asistenciasEnGradoActual,
        equals(asistenciasAntes + 1),
      );

      // No permite duplicar la asistencia en el mismo día del reloj.
      expect(
        () => motor.registrarAsistencia(alumnoId: 'alumno-mateo'),
        throwsStateError,
      );
    });

    test('corte de caja incluye un ticket emitido en la noche en su día local, usa año local en folio y respeta días puros', () {
      // 31 de diciembre a las 22:30 locales: en México ya es 1 de enero en UTC.
      final nocheFinAnio = DateTime(2026, 12, 31, 22, 30);
      relojDoyang = () => nocheFinAnio;

      final motor = MotorDoyang.demo();
      final ticketNoche = motor.registrarCobro(
        tutorId: 'tutor-laura',
        abonosPorCargoId: const <String, int>{
          'cargo-mens-sofia-2026-11': 72000,
        },
        metodoPago: MetodoPago.efectivo,
      );

      expect(
        ticketNoche.emitidoEnIso,
        equals(nocheFinAnio.toUtc().toIso8601String()),
      );
      expect(ticketNoche.folio, equals('CAJA1-2026-00002'));

      final corteNoche = motor.calcularCorteCaja(fechaDiaIso: '2026-12-31');
      expect(corteNoche.totalCobradoCentavos, equals(72000));
      expect(corteNoche.ticketsVigentesCount, equals(1));

      final corteDiaSiguiente =
          motor.calcularCorteCaja(fechaDiaIso: '2027-01-01');
      expect(corteDiaSiguiente.totalCobradoCentavos, equals(0));
      expect(corteDiaSiguiente.ticketsVigentesCount, equals(0));

      // También respeta fechas puras 'AAAA-MM-DD' sin alterar el día.
      final ticketDiaPuro = motor.registrarCobro(
        tutorId: 'tutor-carlos',
        abonosPorCargoId: const <String, int>{
          'cargo-mens-diego-2026-11': 80000,
        },
        metodoPago: MetodoPago.transferencia,
        emitidoEnIso: '2026-11-23',
      );
      expect(ticketDiaPuro.folio, equals('CAJA1-2026-00003'));

      final corteDiaPuro = motor.calcularCorteCaja(fechaDiaIso: '2026-11-23');
      expect(corteDiaPuro.totalCobradoCentavos, equals(80000));
      expect(corteDiaPuro.ticketsVigentesCount, equals(1));
    });

    test('calcularEdadAnios y esMenorDeEdad usan el día local del reloj cuando no se pasa fechaReferencia', () {
      final alumno = Alumno(
        id: 'alumno-cumple',
        academiaId: 'acad-leones-tkd',
        tutorId: 'tutor-laura',
        nombre: 'Camila',
        apellidos: 'Hernández López',
        fechaNacimientoIso: '2009-05-20',
        sexoRama: SexoRama.femenil,
        gradoActualId: 'grado-6-kup',
        fechaUltimoGradoIso: '2027-01-15',
        asistenciasEnGradoActual: 30,
        horarioGrupo: 'Juvenil 18:00',
        codigoQr: 'DOYANG-QR-CAMILA',
      );

      // Noche anterior al cumpleaños: aunque en UTC ya sea día 20, localmente aún es 19.
      relojDoyang = () => DateTime(2027, 5, 19, 22, 0);
      expect(alumno.calcularEdadAnios(), equals(17));
      expect(alumno.esMenorDeEdad(), isTrue);

      // Mañana del cumpleaños: ya cumplió 18 años.
      relojDoyang = () => DateTime(2027, 5, 20, 8, 0);
      expect(alumno.calcularEdadAnios(), equals(18));
      expect(alumno.esMenorDeEdad(), isFalse);
    });

    test('evaluarElegibilidadExamen usa el día local del reloj cuando no se pasa fechaReferencia', () {
      relojDoyang = () => DateTime(2027, 1, 15, 12, 0);
      final motor = MotorDoyang.demo();

      final alumno = Alumno(
        id: 'alumno-elegible-reloj',
        academiaId: motor.academia.id,
        tutorId: 'tutor-laura',
        nombre: 'Emilio',
        apellidos: 'Hernández López',
        fechaNacimientoIso: '2015-03-10',
        sexoRama: SexoRama.varonil,
        gradoActualId: 'grado-6-kup',
        fechaUltimoGradoIso: '2027-01-15',
        asistenciasEnGradoActual: 30,
        horarioGrupo: 'Infantil 17:00',
        codigoQr: 'DOYANG-QR-EMILIO',
      );
      motor.registrarAlumno(alumno);

      // Noche anterior a cumplir los 3 meses mínimos (2027-04-14 22:00 local).
      relojDoyang = () => DateTime(2027, 4, 14, 22, 0);
      final antes = motor.evaluarElegibilidadExamen(alumno.id);
      expect(antes.cumpleAsistencias, isTrue);
      expect(antes.cumplePagosAlCorriente, isTrue);
      expect(antes.cumpleTiempoMeses, isFalse);
      expect(antes.mesesTranscurridos, equals(2));
      expect(antes.elegible, isFalse);

      // Al día siguiente local ya cumplió los 3 meses.
      relojDoyang = () => DateTime(2027, 4, 15, 9, 0);
      final despues = motor.evaluarElegibilidadExamen(alumno.id);
      expect(despues.cumpleTiempoMeses, isTrue);
      expect(despues.mesesTranscurridos, equals(3));
      expect(despues.elegible, isTrue);
    });
  });
}
