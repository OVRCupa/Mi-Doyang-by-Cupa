import 'dart:convert';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  MotorDoyang copia(MotorDoyang m) =>
      MotorDoyang.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>);

  CambioRemoto cambio(EventoOutbox e, String rol) => CambioRemoto(
        secuencia: 1,
        id: 'otro-${e.id}',
        tipoOperacion: e.tipoOperacion,
        entidadId: e.entidadId,
        payload: jsonDecode(jsonEncode(e.payload)) as Map<String, dynamic>,
        rolOrigen: rol,
        usuarioOrigen: 'u-kim',
        creadoEnIso: e.creadoEnIso,
      );

  (MotorDoyang, String) conInscrito() {
    final m = MotorDoyang.demo();
    final i = m.inscribirAlumnoExamen(
      convocatoriaId: 'conv-invierno-2026',
      alumnoId: 'alumno-mateo',
      consentimientoTutorAceptado: true,
    );
    return (m, i.id);
  }

  EventoOutbox hoja(MotorDoyang m, String id, EvaluacionExamen e) => EventoOutbox(
        id: 'outbox-INS1-1',
        academiaId: m.academia.id,
        tipoOperacion: 'EVALUAR_EXAMEN_GRADO',
        entidadId: id,
        creadoEnIso: '2026-12-21T18:00:00Z',
        payload: m.inscripcionesExamen
            .firstWhere((i) => i.id == id)
            .copyWith(evaluacionOpcional: e)
            .toJson(),
      );

  test('La hoja que califica un instructor llega a recepción y se suma a lo que había', () {
    final (instructor, id) = conInscrito();
    final recepcion = copia(instructor);
    final r = recepcion.aplicarCambiosRemotos(<CambioRemoto>[
      cambio(
        hoja(
          instructor,
          id,
          EvaluacionExamen(
            calificaciones: <SeccionExamen, double>{SeccionExamen.values.first: 9},
            evaluadoEnIso: '2026-12-21T18:00:00Z',
          ),
        ),
        'instructor',
      ),
    ]);
    expect(r.omitidos, isEmpty);
    final e = recepcion.inscripcionesExamen.firstWhere((i) => i.id == id).evaluacionOpcional!;
    expect(e.calificaciones[SeccionExamen.values.first], 9);
  });

  test('Un instructor no puede aprobar sin calificar desde su aparato', () {
    final (instructor, id) = conInscrito();
    final recepcion = copia(instructor);
    recepcion.aplicarCambiosRemotos(<CambioRemoto>[
      cambio(
        hoja(
          instructor,
          id,
          EvaluacionExamen(
            dictamenManualOpcional: true,
            evaluadoEnIso: '2026-12-21T18:00:00Z',
          ),
        ),
        'instructor',
      ),
    ]);
    final i = recepcion.inscripcionesExamen.firstWhere((i) => i.id == id);
    expect(i.evaluacionOpcional?.dictamenManualOpcional, isNull);
    expect(recepcion.obtenerAlumnoPorId('alumno-mateo').gradoActualId, 'grado-6-kup');
  });
}
