import 'dart:convert';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

const _conv = 'conv-invierno-2026';
const _hora = '2026-12-12T10:00:00Z';
const _codigo = 'Q1w2E3r4T5y6U7i8O9p0-_abcdEFGH';

/// Lo mismo que hace el servidor con `vistaSinodal`: solo su examen y lo mínimo.
Map<String, dynamic> _vistaComoLaDaElServidor(MotorDoyang motor) {
  final completo = jsonDecode(jsonEncode(motor.toJson())) as Map<String, dynamic>;
  Map<String, dynamic> recortar(Map<String, dynamic> m, List<String> campos) =>
      <String, dynamic>{for (final c in campos) if (m.containsKey(c)) c: m[c]};
  final inscripciones = (completo['inscripcionesExamen'] as List)
      .cast<Map<String, dynamic>>()
      .where((i) => i['convocatoriaId'] == _conv)
      .map((i) => recortar(i, <String>[
            'id',
            'convocatoriaId',
            'alumnoId',
            'gradoActualId',
            'gradoAspiradoId',
            'bloque',
            'numero',
            'presente',
            'evaluacionOpcional',
          ]))
      .toList();
  final idsAlumnos = inscripciones.map((i) => i['alumnoId']).toSet();
  return <String, dynamic>{
    'academia': recortar(completo['academia'] as Map<String, dynamic>, <String>['id', 'nombre']),
    'grados': completo['grados'],
    'convocatoriasExamen': (completo['convocatoriasExamen'] as List)
        .cast<Map<String, dynamic>>()
        .where((c) => c['id'] == _conv)
        .toList(),
    'inscripcionesExamen': inscripciones,
    'alumnos': (completo['alumnos'] as List)
        .cast<Map<String, dynamic>>()
        .where((a) => idsAlumnos.contains(a['id']))
        .map((a) => recortar(a, <String>[
              'id',
              'nombre',
              'apellidos',
              'gradoActualId',
            ]))
        .toList(),
  };
}

/// Lo que guarda el servidor y luego entrega a la computadora, en orden.
List<CambioRemoto> _comoLosEntregaElServidor(List<EventoOutbox> eventos, {int desde = 0}) {
  var secuencia = desde;
  return eventos
      .map((e) => CambioRemoto.fromJson(<String, dynamic>{
            'secuencia': ++secuencia,
            'id': e.id,
            'tipoOperacion': e.tipoOperacion,
            'entidadId': e.entidadId,
            'payload': jsonDecode(jsonEncode(e.payload)),
            'rolOrigen': 'sinodal',
            'usuarioOrigen': 'sinodal:disp-tab-1',
            'creadoEnIso': e.creadoEnIso,
          }))
      .toList();
}

SesionDispositivo _sesionSinodal(MotorDoyang motor) => SesionDispositivo.desdeVinculacion(
      'http://192.168.1.50:8097',
      <String, dynamic>{
        'token': 'jwt-de-prueba',
        'dispositivoId': 'disp-tab-1',
        'expiraEnIso': '2026-12-13T06:59:59.000Z',
        'usuario': <String, dynamic>{
          'academiaId': motor.academia.id,
          'nombre': 'Mtro. Park',
          'rol': 'sinodal',
          'convocatoriaIdOpcional': _conv,
        },
      },
    );

({MotorDoyang motor, Map<String, InscripcionExamen> insc}) _computadoraLista() {
  final motor = MotorDoyang.demo();
  InscripcionExamen inscribir(String alumnoId, {bool excepcion = true}) =>
      motor.inscribirAlumnoExamen(
        convocatoriaId: _conv,
        alumnoId: alumnoId,
        consentimientoTutorAceptado: true,
        excepcionAutorizada: excepcion,
        motivoExcepcionOpcional: excepcion ? 'Prueba de sincronización' : null,
      );
  final insc = <String, InscripcionExamen>{
    'mateo': inscribir('alumno-mateo', excepcion: false),
    'sofia': inscribir('alumno-sofia'),
    'diego': inscribir('alumno-diego'),
  };
  motor.asignarBloqueExamen(
    convocatoriaId: _conv,
    bloque: 1,
    inscripcionIdsEnOrden: <String>[insc['sofia']!.id, insc['mateo']!.id, insc['diego']!.id],
  );
  final cargo = motor.cargos.firstWhere((c) => c.id == insc['mateo']!.cargoId);
  motor.registrarCobro(
    tutorId: cargo.tutorId,
    abonosPorCargoId: <String, int>{cargo.id: cargo.saldoCentavos},
    metodoPago: MetodoPago.efectivo,
  );
  return (motor: motor, insc: insc);
}

void _calificarTodo(ExamenSinodal examen, String inscripcionId, double calificacion) {
  for (final seccion in SeccionExamen.values) {
    examen.calificar(
      inscripcionId: inscripcionId,
      seccion: seccion,
      calificacion: calificacion,
      ahoraIso: _hora,
    );
  }
}

void main() {
  setUp(() => relojDoyang = () => DateTime.utc(2026, 11, 23, 18));
  tearDown(() => relojDoyang = DateTime.now);

  group('QR para entrar desde la tablet', () {
    test('lleva la dirección del servidor y el código, y se lee igual', () {
      final enlace = EnlaceEntrada(servidor: 'http://192.168.1.50:8097/', codigo: _codigo);
      final leido = EnlaceEntrada.leer(enlace.aTexto());
      expect(leido, isNotNull);
      expect(leido!.servidor, 'http://192.168.1.50:8097');
      expect(leido.codigo, _codigo);
      expect(leido.soloFuncionaEnEstaComputadora, isFalse);
    });

    test('rechaza QR que no son de Mi Doyang o vienen mal', () {
      expect(EnlaceEntrada.leer('https://ejemplo.com/?codigo=$_codigo'), isNull);
      expect(EnlaceEntrada.leer('midoyang://entrar?servidor=ftp://x&codigo=$_codigo'), isNull);
      expect(
        EnlaceEntrada.leer('midoyang://entrar?servidor=http://user:pw@192.168.1.5&codigo=$_codigo'),
        isNull,
      );
      expect(EnlaceEntrada.leer('midoyang://entrar?servidor=http://192.168.1.5&codigo=corto'), isNull);
      expect(EnlaceEntrada.leer('texto cualquiera'), isNull);
    });

    test('avisa si la dirección solo sirve en la misma computadora', () {
      final local = EnlaceEntrada(servidor: 'http://127.0.0.1:8097', codigo: _codigo);
      expect(local.soloFuncionaEnEstaComputadora, isTrue);
    });
  });

  group('Tablet del sinodal y computadora comparten el examen', () {
    test('la tablet arma el examen solo con lo que le manda el servidor', () {
      final (:motor, :insc) = _computadoraLista();
      final examen = ExamenSinodal.desdeVista(
        sesion: _sesionSinodal(motor),
        snapshot: _vistaComoLaDaElServidor(motor),
      );
      expect(examen.convocatoria.id, _conv);
      expect(examen.inscripciones.map((i) => i.id), containsAll(insc.values.map((i) => i.id)));
      expect(examen.bloquesConAlumnos, <int>[1]);
      expect(examen.nombreDe('alumno-mateo'), isNot('Alumno'));
      expect(examen.gradoDe(insc['mateo']!.gradoActualId).id, insc['mateo']!.gradoActualId);
    });

    test('lo que califica y firma el sinodal llega a la computadora y sube de grado a quien pagó', () {
      final (:motor, :insc) = _computadoraLista();
      final examen = ExamenSinodal.desdeVista(
        sesion: _sesionSinodal(motor),
        snapshot: _vistaComoLaDaElServidor(motor),
      );

      _calificarTodo(examen, insc['mateo']!.id, 9);
      _calificarTodo(examen, insc['diego']!.id, 6);
      examen.firmarBloque(bloque: 1, ahoraIso: '2026-12-12T12:00:00Z');

      // Cada cambio lleva el id de la tablet para no chocar con los de la computadora
      expect(examen.porEnviar.map((e) => e.id).toSet().length, examen.porEnviar.length);
      expect(examen.porEnviar.every((e) => e.id.startsWith('sin-disp-tab-1-')), isTrue);
      // Solo viaja lo que cambió, no cobros ni datos del alumno
      final payload = examen.porEnviar.first.payload;
      expect(payload.keys.toSet(), <String>{'convocatoriaId', 'inscripcionId', 'alumnoId', 'cambio'});

      // Firmado en la tablet: ya no se cambia
      expect(
        () => examen.calificar(
          inscripcionId: insc['diego']!.id,
          seccion: SeccionExamen.kyokPa,
          calificacion: 10,
          ahoraIso: _hora,
        ),
        throwsStateError,
      );

      final cambios = _comoLosEntregaElServidor(examen.porEnviar);
      final resultado = motor.aplicarCambiosRemotos(cambios);
      expect(resultado.omitidos, isEmpty);
      expect(resultado.aplicados, cambios.length);
      expect(resultado.firmas.single.promovidos, <String>[insc['mateo']!.id]);
      expect(resultado.firmas.single.noAprobados, <String>[insc['diego']!.id]);
      expect(resultado.firmas.single.sinCalificar, <String>[insc['sofia']!.id]);
      expect(resultado.promovidos, 1);
      expect(resultado.resumen, contains('1 alumno subió de grado'));
      expect(motor.obtenerAlumnoPorId('alumno-mateo').gradoActualId, 'grado-5-kup');
      expect(motor.ultimaSecuenciaCambiosRemotos, cambios.length);
      final mateo = motor.inscripcionesExamen.firstWhere((i) => i.id == insc['mateo']!.id);
      expect(mateo.evaluacionOpcional!.promedio, 9);

      // Si llega otra vez lo mismo (por ejemplo, reintento sin señal), no se repite
      final otraVez = motor.aplicarCambiosRemotos(cambios);
      expect(otraVez.aplicados, 0);
      expect(otraVez.resumen, isNull);
      expect(motor.obtenerAlumnoPorId('alumno-mateo').gradoActualId, 'grado-5-kup');

      // La computadora recuerda hasta dónde trajo cambios
      final reabierto = MotorDoyang.fromJson(
        jsonDecode(jsonEncode(motor.toJson())) as Map<String, dynamic>,
      );
      expect(reabierto.ultimaSecuenciaCambiosRemotos, cambios.length);
    });

    test('un cambio que no cumple las reglas se omite con su motivo y no detiene los demás', () {
      final (:motor, :insc) = _computadoraLista();
      final examen = ExamenSinodal.desdeVista(
        sesion: _sesionSinodal(motor),
        snapshot: _vistaComoLaDaElServidor(motor),
      );
      examen.calificar(
        inscripcionId: insc['diego']!.id,
        seccion: SeccionExamen.poomsae,
        calificacion: 8,
        ahoraIso: _hora,
      );
      examen.calificar(
        inscripcionId: insc['mateo']!.id,
        seccion: SeccionExamen.poomsae,
        calificacion: 9,
        ahoraIso: _hora,
      );
      // Mientras tanto, en la computadora pasaron lista y Diego faltó
      motor.marcarPresenciaExamen(inscripcionExamenId: insc['diego']!.id, presente: false);

      final cambios = <CambioRemoto>[
        ..._comoLosEntregaElServidor(examen.porEnviar),
        CambioRemoto.fromJson(<String, dynamic>{
          'secuencia': 3,
          'id': 'tutor-1',
          'tipoOperacion': 'CREAR_PEDIDO_EQUIPO',
          'entidadId': 'ped-1',
          'payload': <String, dynamic>{},
        }),
      ];
      final resultado = motor.aplicarCambiosRemotos(cambios);
      expect(resultado.aplicados, 1);
      expect(resultado.omitidos.map((o) => o.tipoOperacion), <String>[
        'EVALUAR_EXAMEN_GRADO',
        'CREAR_PEDIDO_EQUIPO',
      ]);
      expect(resultado.omitidos.first.motivo, contains('ausente'));
      expect(resultado.ultimaSecuencia, 3);
      final mateo = motor.inscripcionesExamen.firstWhere((i) => i.id == insc['mateo']!.id);
      expect(mateo.evaluacionOpcional!.calificaciones[SeccionExamen.poomsae], 9);
    });

    test('la tablet guarda lo pendiente aunque se apague, y olvida lo ya enviado', () {
      final (:motor, :insc) = _computadoraLista();
      final examen = ExamenSinodal.desdeVista(
        sesion: _sesionSinodal(motor),
        snapshot: _vistaComoLaDaElServidor(motor),
      );
      examen.calificar(
        inscripcionId: insc['mateo']!.id,
        seccion: SeccionExamen.balKisul,
        calificacion: 8.5,
        ahoraIso: _hora,
      );
      examen.comentar(inscripcionId: insc['mateo']!.id, observaciones: 'Buena guardia', ahoraIso: _hora);

      final reabierto = ExamenSinodal.fromJson(
        jsonDecode(jsonEncode(examen.toJson())) as Map<String, dynamic>,
      );
      expect(reabierto.pendientesDeEnviar, 2);
      final mateo = reabierto.inscripciones.firstWhere((i) => i.id == insc['mateo']!.id);
      expect(mateo.evaluacionOpcional!.calificaciones[SeccionExamen.balKisul], 8.5);
      expect(mateo.evaluacionOpcional!.observaciones, 'Buena guardia');

      // El siguiente cambio no repite un id ya usado
      reabierto.calificar(
        inscripcionId: insc['mateo']!.id,
        seccion: SeccionExamen.poomsae,
        calificacion: 9,
        ahoraIso: _hora,
      );
      expect(reabierto.porEnviar.map((e) => e.id).toSet().length, 3);

      reabierto.marcarEnviados(reabierto.porEnviar.take(2).map((e) => e.id).toSet());
      expect(reabierto.pendientesDeEnviar, 1);
    });

    test('la sesión del sinodal vence al terminar el día del examen', () {
      final (:motor, insc: _) = _computadoraLista();
      final sesion = _sesionSinodal(motor);
      expect(sesion.vencida(DateTime.utc(2026, 12, 13, 6)), isFalse);
      expect(sesion.vencida(DateTime.utc(2026, 12, 13, 7)), isTrue);
    });
  });

  group('Arreglos de la revisión del 14 de diciembre', () {
    ExamenSinodal abrir(MotorDoyang motor, String tablet, {ExamenSinodal? anterior}) {
      final base = _sesionSinodal(motor).toJson()..['dispositivoId'] = tablet;
      return ExamenSinodal.desdeVista(
        sesion: SesionDispositivo.fromJson(base),
        snapshot: _vistaComoLaDaElServidor(motor),
        anterior: anterior,
      );
    }

    InscripcionExamen de(MotorDoyang motor, String id) =>
        motor.inscripcionesExamen.firstWhere((i) => i.id == id);

    void calificarEnPc(MotorDoyang motor, String id, double valor) {
      for (final s in SeccionExamen.values) {
        motor.calificarSeccionExamen(
          inscripcionExamenId: id,
          seccion: s,
          calificacion: valor,
          evaluadoEnIso: _hora,
        );
      }
    }

    ResultadoFirmaBloque firmar(MotorDoyang motor, {String en = _hora}) =>
        motor.firmarBloqueExamen(
          convocatoriaId: _conv,
          bloque: 1,
          firmadoPor: 'Mtro. Park',
          firmadoEnIso: en,
        );

    void pagar(MotorDoyang motor, InscripcionExamen insc) {
      final cargo = motor.cargos.firstWhere((c) => c.id == insc.cargoId);
      motor.registrarCobro(
        tutorId: cargo.tutorId,
        abonosPorCargoId: <String, int>{cargo.id: cargo.saldoCentavos},
        metodoPago: MetodoPago.efectivo,
      );
    }

    test('dos tablets y la computadora no se borran lo calificado', () {
      final (:motor, :insc) = _computadoraLista();
      final id = insc['mateo']!.id;
      final a = abrir(motor, 'A');
      final b = abrir(motor, 'B');
      motor.comentarExamen(
        inscripcionExamenId: id,
        observaciones: 'Nota de recepción',
        evaluadoEnIso: _hora,
      );
      a.calificar(inscripcionId: id, seccion: SeccionExamen.soguiKisul, calificacion: 9, ahoraIso: _hora);
      b.calificar(inscripcionId: id, seccion: SeccionExamen.poomsae, calificacion: 8, ahoraIso: _hora);
      b.comentar(inscripcionId: id, seccion: SeccionExamen.kyokPa, observaciones: 'Le falta cadera', ahoraIso: _hora);
      motor.aplicarCambiosRemotos(
        _comoLosEntregaElServidor(<EventoOutbox>[...a.porEnviar, ...b.porEnviar]),
      );
      final ev = de(motor, id).evaluacionOpcional!;
      expect(ev.calificaciones, <SeccionExamen, double>{
        SeccionExamen.soguiKisul: 9,
        SeccionExamen.poomsae: 8,
      });
      expect(ev.notasPorSeccion[SeccionExamen.kyokPa], 'Le falta cadera');
      expect(ev.observaciones, 'Nota de recepción');
    });

    test('al volver a entrar, lo pendiente se conserva encima de lo que llegó', () {
      final (:motor, :insc) = _computadoraLista();
      final id = insc['mateo']!.id;
      final a = abrir(motor, 'A');
      a.calificar(inscripcionId: id, seccion: SeccionExamen.poomsae, calificacion: 8, ahoraIso: _hora);
      a.firmarBloque(bloque: 1, ahoraIso: _hora);
      motor.calificarSeccionExamen(
        inscripcionExamenId: id,
        seccion: SeccionExamen.balKisul,
        calificacion: 7,
        evaluadoEnIso: _hora,
      );
      final nueva = abrir(motor, 'B', anterior: a);
      expect(nueva.porEnviar.map((e) => e.id), a.porEnviar.map((e) => e.id));
      final ev = nueva.inscripciones.firstWhere((i) => i.id == id).evaluacionOpcional!;
      expect(ev.calificaciones.length, 2);
      expect(nueva.convocatoria.bloque(1)!.firmado, isTrue);
    });

    test('un cambio rechazado se aparta con su motivo y sobrevive a cerrar la app', () {
      final (:motor, :insc) = _computadoraLista();
      final a = abrir(motor, 'A');
      a.calificar(inscripcionId: insc['mateo']!.id, seccion: SeccionExamen.poomsae, calificacion: 8, ahoraIso: _hora);
      a.apartarRechazado(a.porEnviar.single.id, 'Ese alumno no está inscrito.');
      final b = ExamenSinodal.fromJson(jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>);
      expect(b.pendientesDeEnviar, 0);
      expect(b.rechazados.single.motivo, 'Ese alumno no está inscrito.');
      b.marcarAvisosLeidos();
      expect(b.rechazados, isEmpty);
    });

    test('lo que la computadora no aplica queda guardado para avisar a la tablet', () {
      final (:motor, :insc) = _computadoraLista();
      final a = abrir(motor, 'A');
      a.calificar(inscripcionId: insc['mateo']!.id, seccion: SeccionExamen.poomsae, calificacion: 8, ahoraIso: _hora);
      motor.marcarPresenciaExamen(inscripcionExamenId: insc['mateo']!.id, presente: false);
      motor.aplicarCambiosRemotos(_comoLosEntregaElServidor(a.porEnviar));
      final reabierto = MotorDoyang.fromJson(jsonDecode(jsonEncode(motor.toJson())) as Map<String, dynamic>);
      final vista = _vistaComoLaDaElServidor(reabierto)
        ..['avisos'] = reabierto.cambiosOmitidos.map((c) => c.toJson()).toList();
      a.marcarEnviados(a.porEnviar.map((e) => e.id).toSet());
      final nueva = ExamenSinodal.desdeVista(sesion: a.sesion, snapshot: vista, anterior: a);
      expect(nueva.rechazados.single.motivo, contains('ausente'));
      nueva.marcarAvisosLeidos();
      expect(
        ExamenSinodal.desdeVista(sesion: a.sesion, snapshot: vista, anterior: nueva).rechazados,
        isEmpty,
        reason: 'Un aviso ya leído no vuelve a salir.',
      );
    });

    test('un comentario con número de tarjeta se rechaza antes de guardarse', () {
      final (:motor, :insc) = _computadoraLista();
      final a = abrir(motor, 'A');
      expect(
        () => a.comentar(inscripcionId: insc['mateo']!.id, observaciones: '4111 1111 1111 1111', ahoraIso: _hora),
        throwsA(isA<ViolacionPrivacidadException>()),
      );
      expect(a.pendientesDeEnviar, 0);
    });

    test('la mínima que vale es la de la convocatoria, aunque cambie después', () {
      final (:motor, :insc) = _computadoraLista();
      final id = insc['mateo']!.id;
      motor.comentarExamen(inscripcionExamenId: id, observaciones: 'ok', evaluadoEnIso: _hora);
      calificarEnPc(motor, id, 7.5);
      motor.organizarBloquesExamen(
        convocatoriaId: _conv,
        bloques: motor.convocatoriasExamen.first.bloques,
        calificacionMinima: 8,
      );
      expect(firmar(motor).noAprobados, <String>[id]);
      // Ya con una firma, bajarla cambiaría el resultado de quien falte.
      expect(
        () => motor.organizarBloquesExamen(
          convocatoriaId: _conv,
          bloques: motor.convocatoriasExamen.first.bloques,
          calificacionMinima: 7,
        ),
        throwsStateError,
      );
      expect(
        () => motor.organizarBloquesExamen(convocatoriaId: _conv, bloques: const <BloqueExamen>[], calificacionMinima: 70),
        throwsArgumentError,
      );
    });

    test('quitar a un alumno del bloque le quita también el número', () {
      final (:motor, :insc) = _computadoraLista();
      motor.asignarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 1,
        inscripcionIdsEnOrden: <String>[insc['mateo']!.id, insc['diego']!.id],
      );
      expect(de(motor, insc['sofia']!.id).bloqueOpcional, isNull);
      expect(de(motor, insc['sofia']!.id).numeroOpcional, isNull);
      expect(() => motor.fijarNumerosExamen(_conv), throwsStateError);
    });

    test('con pegatinas impresas solo se suman alumnos nuevos al final', () {
      final (:motor, :insc) = _computadoraLista();
      final orden = <String>[insc['mateo']!.id, insc['diego']!.id];
      motor.asignarBloqueExamen(convocatoriaId: _conv, bloque: 1, inscripcionIdsEnOrden: orden);
      final idx = motor.convocatoriasExamen.indexWhere((c) => c.id == _conv);
      motor.convocatoriasExamen[idx] = motor.convocatoriasExamen[idx].copyWith(numerosFijos: true);
      expect(
        () => motor.asignarBloqueExamen(
          convocatoriaId: _conv,
          bloque: 1,
          inscripcionIdsEnOrden: orden.reversed.toList(),
        ),
        throwsStateError,
      );
      motor.asignarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 1,
        inscripcionIdsEnOrden: <String>[...orden, insc['sofia']!.id],
      );
      expect(de(motor, insc['mateo']!.id).numeroOpcional, 101);
      expect(de(motor, insc['sofia']!.id).numeroOpcional, 103);
    });

    test('nadie sale de un bloque firmado ni cambia ahí su asistencia', () {
      final (:motor, :insc) = _computadoraLista();
      firmar(motor);
      motor.organizarBloquesExamen(
        convocatoriaId: _conv,
        bloques: <BloqueExamen>[
          motor.convocatoriasExamen.first.bloque(1)!.copyWith(horaInicio: '01:00'),
          BloqueExamen(numero: 2, horaInicio: '12:00', horaFin: '13:00'),
        ],
      );
      expect(motor.convocatoriasExamen.first.bloque(1)!.firmadoPorOpcional, 'Mtro. Park');
      expect(
        () => motor.asignarBloqueExamen(
          convocatoriaId: _conv,
          bloque: 2,
          inscripcionIdsEnOrden: <String>[insc['mateo']!.id],
        ),
        throwsStateError,
      );
      expect(
        () => motor.marcarPresenciaExamen(inscripcionExamenId: insc['mateo']!.id, presente: false),
        throwsStateError,
      );
    });

    test('nadie sube dos veces con el mismo examen', () {
      final (:motor, :insc) = _computadoraLista();
      final id = insc['mateo']!.id;
      final aprobada = EvaluacionExamen(dictamenManualOpcional: true, evaluadoEnIso: _hora);
      motor.registrarEvaluacionExamen(inscripcionExamenId: id, evaluacion: aprobada);
      expect(
        () => motor.registrarEvaluacionExamen(inscripcionExamenId: id, evaluacion: aprobada),
        throwsStateError,
      );
      expect(firmar(motor).sinCambioDeGrado, <String>[id]);
      expect(
        motor.historialGrados.where((h) => h.alumnoId == 'alumno-mateo' && h.convocatoriaIdOpcional == _conv),
        hasLength(1),
      );
    });

    test('un bloque firmado no acepta evaluar desde recepción', () {
      final (:motor, :insc) = _computadoraLista();
      firmar(motor);
      expect(
        () => motor.registrarEvaluacionExamen(
          inscripcionExamenId: insc['mateo']!.id,
          evaluacion: EvaluacionExamen(dictamenManualOpcional: true, evaluadoEnIso: _hora),
        ),
        throwsStateError,
      );
    });

    test('las calificaciones que llegan después de la firma completan a quien no tenía resultado', () {
      final (:motor, :insc) = _computadoraLista();
      final a = abrir(motor, 'A');
      final b = abrir(motor, 'B');
      _calificarTodo(a, insc['mateo']!.id, 9);
      b.firmarBloque(bloque: 1, ahoraIso: _hora);
      final r = motor.aplicarCambiosRemotos(
        _comoLosEntregaElServidor(<EventoOutbox>[...b.porEnviar, ...a.porEnviar]),
      );
      expect(r.omitidos, isEmpty);
      expect(motor.obtenerAlumnoPorId('alumno-mateo').gradoActualId, 'grado-5-kup');
      expect(motor.tomarPromocionesRecientes().single.id, insc['mateo']!.id);
      expect(motor.tomarPromocionesRecientes(), isEmpty);
    });

    test('quien debía su examen sube solo al pagarlo, y el aviso lo menciona', () {
      final (:motor, :insc) = _computadoraLista();
      final a = abrir(motor, 'A');
      _calificarTodo(a, insc['sofia']!.id, 9);
      a.calificar(inscripcionId: insc['mateo']!.id, seccion: SeccionExamen.poomsae, calificacion: 9, ahoraIso: _hora);
      expect(a.faltantesDelBloque(1).map((f) => f.inscripcion.id), <String>[insc['mateo']!.id, insc['diego']!.id]);
      expect(a.faltantesDelBloque(1).first.seccionesFaltantes, hasLength(4));
      a.firmarBloque(bloque: 1, ahoraIso: _hora);
      final r = motor.aplicarCambiosRemotos(_comoLosEntregaElServidor(a.porEnviar));
      expect(r.necesitaAtencion, isTrue);
      expect(r.resumen, contains('espera el pago'));
      expect(r.resumen, contains('2 quedaron sin calificar completo'));
      expect(motor.pendientesDePagoExamen(_conv).map((i) => i.id), <String>[insc['sofia']!.id]);
      pagar(motor, insc['sofia']!);
      expect(motor.pendientesDePagoExamen(_conv), isEmpty);
      expect(motor.tomarPromocionesRecientes().single.id, insc['sofia']!.id);
    });

    test('un examen sin costo no espera ningún pago: al firmar, sube', () {
      final motor = MotorDoyang.demo();
      final antes = motor.obtenerAlumnoPorId('alumno-mateo').gradoActualId;
      motor.guardarGradoCinta(
        motor.obtenerSiguienteGrado(antes)!.copyWith(costoExamenCentavos: 0),
      );
      final i = motor.inscribirAlumnoExamen(
        convocatoriaId: _conv,
        alumnoId: 'alumno-mateo',
        consentimientoTutorAceptado: true,
        excepcionAutorizada: true,
        motivoExcepcionOpcional: 'Beca',
      );
      motor.asignarBloqueExamen(
        convocatoriaId: _conv,
        bloque: 1,
        inscripcionIdsEnOrden: <String>[i.id],
      );
      calificarEnPc(motor, i.id, 9);
      firmar(motor);
      expect(motor.pendientesDePagoExamen(_conv), isEmpty);
      expect(motor.obtenerAlumnoPorId('alumno-mateo').gradoActualId, i.gradoAspiradoId);
      expect(motor.yaSubioConExamen(i), isTrue);
    });

    test('la calificación de otro alumno con el mismo id no se aplica', () {
      final (:motor, :insc) = _computadoraLista();
      final a = abrir(motor, 'A');
      _calificarTodo(a, insc['mateo']!.id, 9);
      final idx = motor.inscripcionesExamen.indexWhere((i) => i.id == insc['mateo']!.id);
      final json = motor.inscripcionesExamen[idx].toJson()..['alumnoId'] = 'alumno-sofia';
      motor.inscripcionesExamen[idx] = InscripcionExamen.fromJson(json);
      final r = motor.aplicarCambiosRemotos(_comoLosEntregaElServidor(a.porEnviar));
      expect(r.omitidos, isNotEmpty);
      expect(r.omitidos.first.motivo, contains('otro alumno'));
      expect(motor.inscripcionesExamen[idx].evaluacionOpcional, isNull);
    });

    test('la firma de una tablet con otros alumnos no firma el bloque', () {
      final (:motor, :insc) = _computadoraLista();
      final a = abrir(motor, 'A');
      a.firmarBloque(bloque: 1, ahoraIso: '2026-12-12T18:00:00Z');
      expect(a.porEnviar.last.payload['alumnos'], containsPair(insc['mateo']!.id, 'alumno-mateo'));
      final idx = motor.inscripcionesExamen.indexWhere((i) => i.id == insc['mateo']!.id);
      motor.inscripcionesExamen[idx] = InscripcionExamen.fromJson(
        motor.inscripcionesExamen[idx].toJson()..['alumnoId'] = 'alumno-otro',
      );
      final r = motor.aplicarCambiosRemotos(_comoLosEntregaElServidor(a.porEnviar));
      expect(r.omitidos.single.motivo, contains('otros alumnos'));
      expect(motor.convocatoriasExamen.firstWhere((c) => c.id == _conv).bloque(1)!.firmado, isFalse);
    });

    test('la firma no cubre a quien entró al bloque después', () {
      final (:motor, :insc) = _computadoraLista();
      final a = abrir(motor, 'A');
      a.firmarBloque(bloque: 1, ahoraIso: '2026-12-12T18:00:00Z');
      final alumnos = a.porEnviar.last.payload['alumnos'] as Map;
      alumnos.remove(insc['mateo']!.id);
      final r = motor.aplicarCambiosRemotos(_comoLosEntregaElServidor(a.porEnviar));
      expect(r.omitidos.single.motivo, contains('firmarlo otra vez'));
      // Si ya no está en el examen (faltó), la firma sí entra.
      motor.marcarPresenciaExamen(inscripcionExamenId: insc['mateo']!.id, presente: false);
      motor.idsCambiosRemotos.clear();
      motor.volverASecuencia(0);
      final r2 = motor.aplicarCambiosRemotos(_comoLosEntregaElServidor(a.porEnviar));
      expect(r2.omitidos, isEmpty);
    });

    test('un cambio ya recibido no se repite aunque se vuelva a pedir', () {
      final (:motor, :insc) = _computadoraLista();
      final a = abrir(motor, 'A');
      _calificarTodo(a, insc['mateo']!.id, 5);
      final cambios = _comoLosEntregaElServidor(a.porEnviar);
      motor.aplicarCambiosRemotos(cambios);
      expect(motor.ultimoCambioRemotoIdOpcional, cambios.last.id);
      motor.calificarSeccionExamen(
        inscripcionExamenId: insc['mateo']!.id,
        seccion: SeccionExamen.poomsae,
        calificacion: 9,
        evaluadoEnIso: '2026-12-12T19:00:00Z',
      );
      final abierto = MotorDoyang.fromJson(
        jsonDecode(jsonEncode(motor.toJson())) as Map<String, dynamic>,
      )..volverASecuencia(0);
      expect(abierto.ultimoCambioRemotoIdOpcional, isNull);
      expect(abierto.aplicarCambiosRemotos(cambios).aplicados, 0);
      expect(abierto.ultimaSecuenciaCambiosRemotos, cambios.length);
      expect(
        abierto.inscripcionesExamen
            .firstWhere((i) => i.id == insc['mateo']!.id)
            .evaluacionOpcional!
            .calificaciones[SeccionExamen.poomsae],
        9,
      );
    });

    test('un examen sin costo guardado antes como pendiente se abre pagado', () {
      final motor = MotorDoyang.demo();
      final i = motor.inscribirAlumnoExamen(
        convocatoriaId: _conv,
        alumnoId: 'alumno-mateo',
        consentimientoTutorAceptado: true,
        excepcionAutorizada: true,
        motivoExcepcionOpcional: 'x',
      );
      final json = jsonDecode(jsonEncode(motor.toJson())) as Map<String, dynamic>;
      final cargo = (json['cargos'] as List).firstWhere((c) => c['id'] == i.cargoId) as Map;
      cargo.addAll(<String, dynamic>{'subtotalCentavos': 0, 'totalCentavos': 0, 'saldoCentavos': 0, 'estado': 'pendiente'});
      final abierto = MotorDoyang.fromJson(json);
      expect(abierto.cargos.firstWhere((c) => c.id == i.cargoId).estado, EstadoCargo.pagado);
    });

    test('quien se dio de baja antes de la firma no sube', () {
      final (:motor, :insc) = _computadoraLista();
      calificarEnPc(motor, insc['mateo']!.id, 9);
      final i = motor.alumnos.indexWhere((x) => x.id == 'alumno-mateo');
      motor.alumnos[i] = motor.alumnos[i].copyWith(activo: false, bloqueadoArco: true);
      expect(firmar(motor).promovidos, isEmpty);
      expect(motor.alumnos[i].gradoActualId, 'grado-6-kup');
    });

    test('un examen cerrado ya no acepta calificaciones ni firmas', () {
      final (:motor, :insc) = _computadoraLista();
      final a = abrir(motor, 'A');
      a.calificar(inscripcionId: insc['mateo']!.id, seccion: SeccionExamen.poomsae, calificacion: 9, ahoraIso: _hora);
      motor.convocatoriasExamen[0] = motor.convocatoriasExamen[0].copyWith(cerrada: true);
      final r = motor.aplicarCambiosRemotos(_comoLosEntregaElServidor(a.porEnviar));
      expect(r.omitidos.single.motivo, contains('cerrado'));
      expect(() => firmar(motor), throwsStateError);
    });

    test('el grado lleva la fecha local del examen, no la de UTC', () {
      final (:motor, :insc) = _computadoraLista();
      calificarEnPc(motor, insc['mateo']!.id, 9);
      final tarde = DateTime(2026, 12, 12, 18, 30);
      firmar(motor, en: tarde.toUtc().toIso8601String());
      expect(motor.historialGrados.last.obtenidoEnIso, '2026-12-12');
    });

    test('un QR mal formado no truena', () {
      for (final texto in <String>[
        'midoyang://entrar?servidor=%FF&codigo=$_codigo',
        'midoyang://entrar?servidor=%ZZ&codigo=$_codigo',
        'midoyang://entrar?servidor=http%3A%2F%2Fa%3A99999&codigo=$_codigo',
      ]) {
        expect(EnlaceEntrada.leer(texto), isNull, reason: texto);
      }
      expect(EnlaceEntrada.servidorSoloLocal('http://0.0.0.0:8097'), isTrue);
      expect(EnlaceEntrada.servidorSoloLocal('http://127.0.0.2:8097'), isTrue);
    });

    test('ligar a otro servidor empieza su numeración desde cero', () {
      final motor = MotorDoyang.demo();
      expect(motor.sincronizadoAlgunaVez, isFalse);
      motor.ligarAServidor('srv-1');
      motor.ultimaSecuenciaCambiosRemotos = 50;
      motor.ligarAServidor('srv-1');
      expect(motor.ultimaSecuenciaCambiosRemotos, 50);
      motor.ligarAServidor('srv-2');
      expect(motor.ultimaSecuenciaCambiosRemotos, 0);
      final reabierto = MotorDoyang.fromJson(jsonDecode(jsonEncode(motor.toJson())) as Map<String, dynamic>);
      expect(reabierto.identidadServidorOpcional, 'srv-2');
      expect(reabierto.sincronizadoAlgunaVez, isTrue);

      // Datos de una versión anterior: traen secuencia, pero no de qué servidor.
      final viejo = MotorDoyang.demo()..ultimaSecuenciaCambiosRemotos = 50;
      viejo.ligarAServidor('srv-nuevo');
      expect(viejo.ultimaSecuenciaCambiosRemotos, 0);
    });

    test('lo ya confirmado no infla cada subida y lo rechazado no atora la cola', () {
      final (:motor, :insc) = _computadoraLista();
      calificarEnPc(motor, insc['mateo']!.id, 9);
      final pendientes = motor.colaOutbox.map((e) => e.id).toList();
      expect(motor.aEstadoParaServidor()['colaOutbox'], isEmpty);
      motor.renombrarEventoOutbox(pendientes.first);
      expect(motor.colaOutbox.first.id, startsWith('${pendientes.first}-'));
      motor.apartarEventoRechazado(pendientes[1], 'No se puede');
      expect(motor.colaOutbox[1].sincronizado, isTrue);
      expect(motor.bitacoraAuditoria.last.accion, 'ENVIO_RECHAZADO');
      motor.marcarOutboxSincronizado();
      motor.limpiarOutboxConfirmado(conservar: 3);
      expect(motor.colaOutbox, hasLength(3));
      expect(motor.colaOutbox.last.id, pendientes.last);
    });
  });
}
