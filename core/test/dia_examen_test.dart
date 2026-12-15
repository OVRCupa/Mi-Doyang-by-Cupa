import 'dart:convert';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

const _conv = 'conv-invierno-2026';
const _hora = '2026-12-12T10:00:00Z';

/// Inscribe a los 3 alumnos del demo al examen de invierno.
Map<String, InscripcionExamen> _inscribirTodos(MotorDoyang motor) {
  InscripcionExamen inscribir(String alumnoId, {bool excepcion = true}) =>
      motor.inscribirAlumnoExamen(
        convocatoriaId: _conv,
        alumnoId: alumnoId,
        consentimientoTutorAceptado: true,
        excepcionAutorizada: excepcion,
        motivoExcepcionOpcional: excepcion ? 'Prueba del día de examen' : null,
      );
  return <String, InscripcionExamen>{
    'mateo': inscribir('alumno-mateo', excepcion: false),
    'sofia': inscribir('alumno-sofia'),
    'diego': inscribir('alumno-diego'),
  };
}

void _pagarDerecho(MotorDoyang motor, InscripcionExamen insc) {
  final cargo = motor.cargos.firstWhere((c) => c.id == insc.cargoId);
  motor.registrarCobro(
    tutorId: cargo.tutorId,
    abonosPorCargoId: <String, int>{cargo.id: cargo.saldoCentavos},
    metodoPago: MetodoPago.efectivo,
  );
}

void _calificarTodo(MotorDoyang motor, String inscripcionId, double calificacion) {
  for (final seccion in SeccionExamen.values) {
    motor.calificarSeccionExamen(
      inscripcionExamenId: inscripcionId,
      seccion: seccion,
      calificacion: calificacion,
      evaluadoEnIso: _hora,
    );
  }
}

void main() {
  setUp(() => relojDoyang = () => DateTime.utc(2026, 11, 23, 18));
  tearDown(() => relojDoyang = DateTime.now);

  group('Hoja de examen de 5 secciones', () {
    test('las 5 secciones siguen el orden de la hoja de papel', () {
      expect(
        SeccionExamen.values.map((s) => s.descripcion).toList(),
        <String>['Básicos', 'Pateo', 'Formas', 'Defensa personal', 'Rompimiento de tabla'],
      );
    });

    test('aprueba con promedio de 7.0 o más y las 5 secciones calificadas', () {
      var ev = EvaluacionExamen(evaluadoEnIso: _hora);
      for (final s in SeccionExamen.values.take(4)) {
        ev = ev.conCalificacion(s, 9, evaluadoEnIso: _hora);
      }
      expect(ev.completa, isFalse);
      expect(ev.aprobado, isFalse, reason: 'Sin las 5 secciones no hay resultado por promedio.');
      ev = ev.conCalificacion(SeccionExamen.kyokPa, 3, evaluadoEnIso: _hora);
      expect(ev.promedio, closeTo(7.8, 1e-9));
      expect(ev.aprobado, isTrue);

      final justo = EvaluacionExamen(
        calificaciones: <SeccionExamen, double>{for (final s in SeccionExamen.values) s: 7},
        evaluadoEnIso: _hora,
      );
      expect(justo.aprobado, isTrue);
      final abajo = justo.conCalificacion(SeccionExamen.poomsae, 6.5, evaluadoEnIso: _hora);
      expect(abajo.aprobado, isFalse);
    });

    test('el dictamen del sinodal manda sobre el promedio', () {
      final alto = EvaluacionExamen(
        calificaciones: <SeccionExamen, double>{for (final s in SeccionExamen.values) s: 9},
        evaluadoEnIso: _hora,
      );
      expect(alto.conDictamen(false, evaluadoEnIso: _hora).aprobado, isFalse);
      expect(EvaluacionExamen(dictamenManualOpcional: true, evaluadoEnIso: _hora).aprobado, isTrue);
    });

    test('guarda y recupera calificaciones, notas y dictamen', () {
      final ev = EvaluacionExamen(
        calificaciones: <SeccionExamen, double>{SeccionExamen.balKisul: 8.5},
        notasPorSeccion: <SeccionExamen, String>{SeccionExamen.balKisul: 'Bajar la guardia'},
        observaciones: 'Buen espíritu',
        trazosSPenJsonOpcional: '[[1,2],[3,4]]',
        dictamenManualOpcional: false,
        evaluadoEnIso: _hora,
      );
      final copia = EvaluacionExamen.fromJson(
        jsonDecode(jsonEncode(ev.toJson())) as Map<String, dynamic>,
      );
      expect(copia.calificaciones[SeccionExamen.balKisul], 8.5);
      expect(copia.notasPorSeccion[SeccionExamen.balKisul], 'Bajar la guardia');
      expect(copia.trazosSPenJsonOpcional, '[[1,2],[3,4]]');
      expect(copia.dictamenManualOpcional, isFalse);
    });

    test('una evaluación vieja de 0 a 100 se abre sin perder su resultado', () {
      final vieja = EvaluacionExamen.fromJson(<String, dynamic>{
        'poomsae': 92,
        'kyorugi': 88,
        'rompimiento': 95,
        'teoria': 90,
        'aprobado': true,
        'observaciones': 'Muy bien',
        'evaluadoEnIso': _hora,
      });
      expect(vieja.aprobado, isTrue);
      expect(vieja.calificaciones, isEmpty);
      expect(vieja.observaciones, contains('Poomsae 92'));
      expect(vieja.observaciones, startsWith('Muy bien'));
    });
  });

  group('Día del examen: bloques, números y filas de 5', () {
    test('ordena por cinta y luego por edad', () {
      final motor = MotorDoyang.demo();
      _inscribirTodos(motor);
      final orden = motor.inscritosOrdenadosParaExamen(_conv).map((i) => i.alumnoId).toList();
      expect(orden, <String>['alumno-sofia', 'alumno-mateo', 'alumno-diego']);
    });

    test('numera por bloque (201, 202…) y bloquea los números al imprimir pegatinas', () {
      final motor = MotorDoyang.demo();
      final insc = _inscribirTodos(motor);
      motor.asignarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 2,
        inscripcionIdsEnOrden: <String>[insc['sofia']!.id, insc['mateo']!.id, insc['diego']!.id],
      );
      int numeroDe(String id) =>
          motor.inscripcionesExamen.firstWhere((i) => i.id == id).numeroOpcional!;
      expect(numeroDe(insc['sofia']!.id), 201);
      expect(numeroDe(insc['diego']!.id), 203);

      // Reordenar antes de imprimir sí se puede
      motor.asignarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 2,
        inscripcionIdsEnOrden: <String>[insc['diego']!.id, insc['sofia']!.id, insc['mateo']!.id],
      );
      expect(numeroDe(insc['diego']!.id), 201);

      motor.fijarNumerosExamen(_conv);
      expect(
        () => motor.asignarBloqueExamen(
          convocatoriaId: _conv,
          bloque: 1,
          inscripcionIdsEnOrden: <String>[insc['diego']!.id],
        ),
        throwsStateError,
      );
      expect(
        () => motor.asignarBloqueExamen(
          convocatoriaId: _conv,
          bloque: 7,
          inscripcionIdsEnOrden: <String>[],
        ),
        throwsA(anything),
      );
    });

    test('no deja imprimir pegatinas si falta acomodar a alguien', () {
      final motor = MotorDoyang.demo();
      final insc = _inscribirTodos(motor);
      motor.asignarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 1,
        inscripcionIdsEnOrden: <String>[insc['mateo']!.id],
      );
      expect(() => motor.fijarNumerosExamen(_conv), throwsStateError);
    });

    test('las filas son de 5 y se saltan los que faltaron', () {
      final lista = <InscripcionExamen>[
        for (var n = 1; n <= 12; n++)
          InscripcionExamen(
            id: 'i$n',
            convocatoriaId: _conv,
            alumnoId: 'a$n',
            gradoActualId: 'g',
            gradoAspiradoId: 'g2',
            cargoId: 'c$n',
            consentimientoTutorAceptado: true,
            bloqueOpcional: 2,
            numeroOpcional: 200 + n,
            presenteOpcional: n == 3 ? false : true,
          ),
      ];
      final filas = filasDeBloqueExamen(lista, 2);
      expect(filas.map((f) => f.length).toList(), <int>[5, 5, 1]);
      expect(filas.first.map((i) => i.numeroOpcional).toList(), <int>[201, 202, 204, 205, 206]);
      expect(filas.last.single.numeroOpcional, 212);
    });

    test('no se puede quitar un bloque que ya tiene alumnos', () {
      final motor = MotorDoyang.demo();
      final insc = _inscribirTodos(motor);
      motor.asignarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 2,
        inscripcionIdsEnOrden: <String>[insc['mateo']!.id],
      );
      expect(
        () => motor.organizarBloquesExamen(
          convocatoriaId: _conv,
          bloques: <BloqueExamen>[BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '11:00')],
        ),
        throwsStateError,
      );
    });
  });

  group('Calificar y firmar', () {
    test('calificar no sube de grado; firmar el bloque sí, y deja todo fijo', () {
      final motor = MotorDoyang.demo();
      final insc = _inscribirTodos(motor);
      motor.asignarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 1,
        inscripcionIdsEnOrden: <String>[insc['sofia']!.id, insc['mateo']!.id, insc['diego']!.id],
      );
      _pagarDerecho(motor, insc['mateo']!);
      _pagarDerecho(motor, insc['diego']!);

      _calificarTodo(motor, insc['mateo']!.id, 9);
      _calificarTodo(motor, insc['diego']!.id, 6);
      _calificarTodo(motor, insc['sofia']!.id, 8);
      expect(motor.obtenerAlumnoPorId('alumno-mateo').gradoActualId, 'grado-6-kup',
          reason: 'Nadie sube de grado antes de firmar.');

      final eventos = motor.colaOutbox.where((e) => e.tipoOperacion == 'EVALUAR_EXAMEN_GRADO');
      expect(eventos.first.payload['convocatoriaId'], _conv,
          reason: 'El servidor revisa que el sinodal califique solo su examen.');

      final resultado = motor.firmarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 1,
        firmadoPor: 'Sabonim Kim',
        firmadoEnIso: '2026-12-12T12:00:00Z',
      );
      expect(resultado.promovidos, <String>[insc['mateo']!.id]);
      expect(resultado.noAprobados, <String>[insc['diego']!.id]);
      expect(resultado.pendientesDePago, <String>[insc['sofia']!.id]);
      expect(motor.obtenerAlumnoPorId('alumno-mateo').gradoActualId, 'grado-5-kup');
      expect(motor.obtenerAlumnoPorId('alumno-sofia').gradoActualId, 'grado-8-kup');

      // Firmado: ya no se cambia
      expect(
        () => motor.calificarSeccionExamen(
          inscripcionExamenId: insc['diego']!.id,
          seccion: SeccionExamen.poomsae,
          calificacion: 10,
          evaluadoEnIso: _hora,
        ),
        throwsStateError,
      );
      expect(
        () => motor.firmarBloqueExamen(
          convocatoriaId: _conv,
          bloque: 1,
          firmadoPor: 'Otro',
          firmadoEnIso: _hora,
        ),
        throwsStateError,
      );

      // Sofía paga después y entonces sube sola de grado, una sola vez
      _pagarDerecho(motor, insc['sofia']!);
      expect(motor.obtenerAlumnoPorId('alumno-sofia').gradoActualId, isNot('grado-8-kup'));
      expect(
        () => motor.promoverPendienteDePagoExamen(
          inscripcionExamenId: insc['sofia']!.id,
          fechaIso: '2026-12-13',
        ),
        throwsStateError,
      );
    });

    test('el ausente no se califica y queda en la lista de ausentes', () {
      final motor = MotorDoyang.demo();
      final insc = _inscribirTodos(motor);
      motor.asignarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 1,
        inscripcionIdsEnOrden: <String>[insc['mateo']!.id],
      );
      motor.marcarPresenciaExamen(inscripcionExamenId: insc['mateo']!.id, presente: false);
      expect(
        () => motor.calificarSeccionExamen(
          inscripcionExamenId: insc['mateo']!.id,
          seccion: SeccionExamen.poomsae,
          calificacion: 9,
          evaluadoEnIso: _hora,
        ),
        throwsStateError,
      );
      final r = motor.firmarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 1,
        firmadoPor: 'Sabonim Kim',
        firmadoEnIso: _hora,
      );
      expect(r.ausentes, <String>[insc['mateo']!.id]);
    });

    test('bloques, números y firmas sobreviven a guardar y abrir el estado', () {
      final motor = MotorDoyang.demo();
      final insc = _inscribirTodos(motor);
      motor.asignarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 2,
        inscripcionIdsEnOrden: <String>[insc['mateo']!.id],
      );
      motor.calificarSeccionExamen(
        inscripcionExamenId: insc['mateo']!.id,
        seccion: SeccionExamen.kyokPa,
        calificacion: 10,
        nota: 'Rompió a la primera',
        evaluadoEnIso: _hora,
      );
      final copia = MotorDoyang.fromJson(
        jsonDecode(jsonEncode(motor.toJson())) as Map<String, dynamic>,
      );
      final c = copia.convocatoriasExamen.firstWhere((c) => c.id == _conv);
      expect(c.bloques.map((b) => b.numero).toList(), <int>[1, 2]);
      final i = copia.inscripcionesExamen.firstWhere((i) => i.id == insc['mateo']!.id);
      expect(i.numeroOpcional, 201);
      expect(i.evaluacionOpcional!.notasPorSeccion[SeccionExamen.kyokPa], 'Rompió a la primera');
    });
  });

  test('cambiarDatosExamen valida la fecha y respeta lo ya firmado', () {
    final m = MotorDoyang.demo();
    final id = m.convocatoriasExamen.first.id;
    void cambiar(String fecha) => m.cambiarDatosExamen(
          convocatoriaId: id,
          titulo: 'Examen de marzo',
          fechaIso: fecha,
          sinodal: 'Park',
        );
    for (final mala in <String>['', '20/03/27', '2027-02-31', '2027-3-2']) {
      expect(() => cambiar(mala), throwsArgumentError, reason: mala);
    }
    cambiar('2027-03-20');
    expect(m.convocatoriasExamen.first.fechaIso, '2027-03-20');
    expect(m.colaOutbox.last.tipoOperacion, 'CAMBIAR_DATOS_EXAMEN');
    final conv = m.convocatoriasExamen.first;
    m.convocatoriasExamen[0] = conv.copyWith(
      bloques: <BloqueExamen>[
        conv.bloques.first.copyWith(
          firmadoPorOpcional: 'Park',
          firmadoEnIsoOpcional: '2027-03-20T18:00:00Z',
        ),
      ],
    );
    expect(() => cambiar('2027-04-01'), throwsStateError);
  });

  group('Examen nuevo', () {
    MotorDoyang motor() => MotorDoyang.demo();

    test('valida nombre, sinodal y fecha que exista', () {
      for (final (t, f, s) in <(String, String, String)>[
        ('', '2027-03-20', 'Kim'),
        ('Examen', '2027-02-31', 'Kim'),
        ('Examen', '31/02/2027', 'Kim'),
        ('Examen', '3/20/2027', 'Kim'),
        ('Examen', '2027-03-20', ' '),
      ]) {
        final m = motor();
        expect(() => m.crearExamen(titulo: t, fechaIso: f, sinodal: s), throwsArgumentError);
        expect(m.convocatoriasExamen, hasLength(1));
      }
    });

    test('las fechas se pueden escribir como en México', () {
      expect(diaDeTexto(' 5/8/2016 '), '2016-08-05');
      expect(diaDeTexto('15-08-2016'), '2016-08-15');
      expect(diaDeTexto('2016-08-15'), '2016-08-15');
      expect(diaDeTexto('15/08/16'), isNull);
      expect(diaParaEscribir('2016-08-15'), '15/08/2016');
      expect(
        motor().crearExamen(titulo: 'E', fechaIso: '20/03/2027', sinodal: 'K').fechaIso,
        '2027-03-20',
      );
    });

    test('el que toca es el más próximo; si ya pasaron todos, el último', () {
      final m = motor();
      final marzo = m.crearExamen(titulo: 'Marzo', fechaIso: '2027-03-20', sinodal: 'Kim');
      final enero = m.crearExamen(titulo: 'Enero', fechaIso: '2027-01-15', sinodal: 'Kim');
      expect(m.examenVigente('2026-12-12')!.id, 'conv-invierno-2026');
      expect(m.examenVigente('2026-12-13')!.id, enero.id);
      expect(m.examenVigente('2027-01-16')!.id, marzo.id);
      expect(m.examenVigente('2028-01-01')!.id, marzo.id);
    });

    test('empezar sin datos de ejemplo conserva cintas, tarifas y numeración', () {
      final m = motor()..ligarAServidor('srv', desde: 7);
      final cintas = m.grados.length;
      final mensualidad = m.academia.mensualidadBaseCentavos;
      m.empezarSinDatosDeEjemplo(nombreAcademia: ' Doyang Real ');
      expect(m.academia.nombre, 'Doyang Real');
      expect(m.academia.rfcOpcional, isNull);
      expect(m.academia.mensualidadBaseCentavos, mensualidad);
      expect(m.grados, hasLength(cintas));
      expect(m.alumnos.length + m.tickets.length + m.cargos.length + m.torneos.length, 0);
      expect(m.ultimaSecuenciaCambiosRemotos, 7);
      expect(m.bitacoraAuditoria.single.accion, 'QUITAR_DATOS_DE_EJEMPLO');
      expect(MotorDoyang.fromJson(m.toJson()).tieneDatosDeEjemplo, isFalse);
      expect(() => m.empezarSinDatosDeEjemplo(nombreAcademia: 'X'), throwsStateError);
    });

    test('un folio de práctica no se vuelve a usar y el recibo lleva la hora local', () {
      final m = motor();
      TicketPago cobrar() {
        final cargo = m.cargos.firstWhere((c) => c.saldoCentavos > 0);
        return m.registrarCobro(
          tutorId: cargo.tutorId,
          abonosPorCargoId: <String, int>{cargo.id: cargo.saldoCentavos},
          metodoPago: MetodoPago.efectivo,
          emitidoEnIso: DateTime(2026, 12, 17, 18, 30).toUtc().toIso8601String(),
        );
      }

      final practica = cobrar();
      expect(practica.renderizarTicketTermico(), contains('Fecha: 17/12/2026 18:30'));
      final tutor = m.tutores.first;
      final alumno = m.alumnos.firstWhere((a) => a.tutorId == tutor.id);
      m.empezarSinDatosDeEjemplo(nombreAcademia: 'Real');
      final m2 = MotorDoyang.fromJson(m.toJson());
      m2.tutores.add(tutor);
      m2.alumnos.add(alumno);
      m2.generarMensualidadesFamilia(tutorId: tutor.id, periodo: '2026-12');
      final real = m2.registrarCobro(
        tutorId: tutor.id,
        abonosPorCargoId: <String, int>{
          m2.cargos.first.id: m2.cargos.first.saldoCentavos,
        },
        metodoPago: MetodoPago.efectivo,
        emitidoEnIso: '2026-12-17T20:00:00Z',
      );
      expect(real.folio, isNot(practica.folio));
      expect(real.folio.compareTo(practica.folio), greaterThan(0));
    });

    test('con nombre vacío no borra nada', () {
      final m = motor();
      expect(() => m.empezarSinDatosDeEjemplo(nombreAcademia: ' '), throwsArgumentError);
      expect(m.alumnos, hasLength(3));
    });
  });
}
