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
              'fechaNacimientoIso',
              'sexoRama',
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
      // Solo viaja la evaluación, no cobros ni datos del alumno
      final payload = examen.porEnviar.first.payload;
      expect(payload.keys.toSet(), <String>{'convocatoriaId', 'inscripcionId', 'evaluacionOpcional'});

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
}
