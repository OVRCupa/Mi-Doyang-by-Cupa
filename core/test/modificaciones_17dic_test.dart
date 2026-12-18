import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  group('MODIFICACIONES 17 dic · Precios de examen y excepción sin motivo', () {
    test('Precio único de examen aplica a cualquier grado sin borrar los precios del escalafón', () {
      final motor = MotorDoyang.demo();
      final gradoKup = motor.grados.first;
      final ultimoGrado = motor.grados.last;
      final precioOriginalKup = gradoKup.costoExamenCentavos;

      motor.actualizarAcademia(
        motor.academia.copyWith(precioUnicoExamenCentavosOpcional: 45000),
      );
      expect(motor.precioExamenParaGrado(gradoKup.id), equals(45000));
      expect(motor.precioExamenParaGrado(ultimoGrado.id), equals(45000));
      // Escalafón conserva su precio original
      expect(motor.obtenerGradoPorId(gradoKup.id).costoExamenCentavos, equals(precioOriginalKup));

      // Al volver a modo por grado, recupera el precio de cada cinta
      motor.actualizarAcademia(
        motor.academia.copyWith(limpiarPrecioUnicoExamen: true),
      );
      expect(motor.precioExamenParaGrado(gradoKup.id), equals(precioOriginalKup));
    });

    test('Aceptar con excepción sin motivo funciona en 1 clic (Dueño e Instructor) y se puede deshacer', () {
      final motor = MotorDoyang.demo();
      final conv = motor.convocatoriasExamen.first;
      final insc = motor.inscribirAlumnoExamen(
        convocatoriaId: conv.id,
        alumnoId: 'alumno-sofia',
        consentimientoTutorAceptado: true,
        excepcionAutorizada: true,
        rolActor: RolUsuario.instructor,
      );
      expect(insc.excepcionAutorizada, isTrue);
      expect(insc.motivoExcepcionOpcional, equals('Aceptado con excepción'));
      expect(
        motor.inscripcionesExamen.any((i) => i.id == insc.id),
        isTrue,
      );

      motor.deshacerInscripcionExamen(
        inscripcionId: insc.id,
        rolActor: RolUsuario.instructor,
      );
      expect(
        motor.inscripcionesExamen.any((i) => i.id == insc.id),
        isFalse,
      );
      expect(motor.cargos.any((c) => c.id == insc.cargoId), isFalse);
    });

    test('Punto 8, 9 y 10 · Destacado, comentario general, firma PNG, reabrir y descartar cambios', () {
      final motor = MotorDoyang.demo();
      final conv = motor.convocatoriasExamen.first;
      final insc = motor.inscribirAlumnoExamen(
        convocatoriaId: conv.id,
        alumnoId: 'alumno-sofia',
        consentimientoTutorAceptado: true,
        excepcionAutorizada: true,
      );
      motor.organizarBloquesExamen(
        convocatoriaId: conv.id,
        bloques: <BloqueExamen>[
          BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
        ],
      );
      motor.asignarBloqueExamen(
        convocatoriaId: conv.id,
        bloque: 1,
        inscripcionIdsEnOrden: <String>[insc.id],
      );
      for (final s in SeccionExamen.values) {
        motor.calificarSeccionExamen(
          inscripcionExamenId: insc.id,
          seccion: s,
          calificacion: 8.0,
          evaluadoEnIso: '2026-12-19T09:15:00',
        );
      }

      // Punto 9: Destacado (solo 1) y comentario general
      motor.marcarDestacadoBloque(
        convocatoriaId: conv.id,
        bloque: 1,
        inscripcionId: insc.id,
      );
      motor.guardarComentarioGeneralBloque(
        convocatoriaId: conv.id,
        bloque: 1,
        comentario: 'Buen nivel de pateo.',
      );
      var b1 = motor.convocatoriasExamen.first.bloque(1)!;
      expect(b1.destacadoInscripcionIdOpcional, equals(insc.id));
      expect(b1.comentarioGeneralOpcional, equals('Buen nivel de pateo.'));

      // Punto 10: Firma con imagen PNG
      motor.firmarBloqueExamen(
        convocatoriaId: conv.id,
        bloque: 1,
        firmadoPor: 'Prof. José',
        firmadoEnIso: '2026-12-19T10:00:00',
        firmaPngBase64Opcional: 'iVBORw0KGgo=',
        exigirPagoDerechoExamen: false,
      );
      b1 = motor.convocatoriasExamen.first.bloque(1)!;
      expect(b1.firmado, isTrue);
      expect(b1.firmaPngBase64Opcional, equals('iVBORw0KGgo='));

      // Punto 8: Reabrir, editar y descartar cambios regresa a la firma original
      motor.reabrirBloqueExamen(convocatoriaId: conv.id, bloque: 1);
      b1 = motor.convocatoriasExamen.first.bloque(1)!;
      expect(b1.firmado, isFalse);
      expect(b1.reabierto, isTrue);
      motor.calificarSeccionExamen(
        inscripcionExamenId: insc.id,
        seccion: SeccionExamen.poomsae,
        calificacion: 10.0,
        evaluadoEnIso: '2026-12-19T10:05:00',
      );
      expect(
        motor.inscripcionesExamen
            .firstWhere((i) => i.id == insc.id)
            .evaluacionOpcional!
            .calificaciones[SeccionExamen.poomsae],
        equals(10.0),
      );

      motor.descartarCambiosBloque(convocatoriaId: conv.id, bloque: 1);
      b1 = motor.convocatoriasExamen.first.bloque(1)!;
      expect(b1.firmado, isTrue);
      expect(b1.reabierto, isFalse);
      expect(
        motor.inscripcionesExamen
            .firstWhere((i) => i.id == insc.id)
            .evaluacionOpcional!
            .calificaciones[SeccionExamen.poomsae],
        equals(8.0),
      );
    });

    test(
        'MODIFICACIONES v4 (Puntos 11, 12 y 13) · Edición manual con historial, afiliación/plantilla y rubros dinámicos',
        () {
      final motor = MotorDoyang.demo();

      // Punto 11: editarAlumno registra "Ajuste manual" en historialGrados si cambia la cinta
      final al = motor.alumnos.firstWhere((a) => a.activo);
      final gradoNuevo = motor.grados.last.id;
      final historialAntes =
          motor.historialGrados.where((h) => h.alumnoId == al.id).length;
      final editado = motor.editarAlumno(
        alumnoId: al.id,
        nombre: 'Sofía Editada',
        gradoActualId: gradoNuevo,
        actorNombre: 'Itzel Woo',
        fechaIsoOpcional: '2026-12-18',
      );
      expect(editado.nombre, equals('Sofía Editada'));
      expect(editado.gradoActualId, equals(gradoNuevo));
      final historialDespues =
          motor.historialGrados.where((h) => h.alumnoId == al.id).toList();
      expect(historialDespues.length, equals(historialAntes + 1));
      expect(historialDespues.last.esAjusteManual, isTrue);
      expect(historialDespues.last.ajustadoPorOpcional, equals('Itzel Woo'));

      // Punto 12: AcademiaConfig conserva afiliación y plantilla en JSON
      final acadConFormato = motor.academia.copyWith(
        afiliacionTextoOpcional: 'Afiliada a FMTKD · Registro 123',
        afiliacionLogo1Base64Opcional: 'AAEC',
        plantillaFormatoBase64Opcional: 'BAUG',
        plantillaPosicionesOpcional: const <String, Map<String, double>>{
          'folio': <String, double>{'x': 420, 'y': 48},
        },
      );
      final acadRoundTrip = AcademiaConfig.fromJson(acadConFormato.toJson());
      expect(
        acadRoundTrip.afiliacionTextoOpcional,
        equals('Afiliada a FMTKD · Registro 123'),
      );
      expect(acadRoundTrip.afiliacionLogo1Base64Opcional, equals('AAEC'));
      expect(acadRoundTrip.plantillaFormatoBase64Opcional, equals('BAUG'));
      expect(acadRoundTrip.plantillaPosicionesOpcional?['folio'],
          equals(<String, double>{'x': 420, 'y': 48}));

      // Punto 13: rubrosActivos (no permite vacío, promedioPara excluye apagados, firma sin rompimiento)
      final conv = motor.crearExamen(
        titulo: 'Examen sin rompimiento',
        fechaIso: '2026-12-20',
        sinodal: 'GM Woo',
        calificacionMinima: 7.0,
        rubrosActivos: const <SeccionExamen>[
          SeccionExamen.soguiKisul,
          SeccionExamen.poomsae,
          SeccionExamen.balKisul,
          SeccionExamen.sonKisul,
        ],
      );
      expect(
        () => motor.actualizarRubrosExamen(
          convocatoriaId: conv.id,
          rubrosActivos: const <SeccionExamen>[],
        ),
        throwsArgumentError,
      );
      motor.organizarBloquesExamen(
        convocatoriaId: conv.id,
        bloques: <BloqueExamen>[
          BloqueExamen(numero: 1, horaInicio: '10:00', horaFin: '11:00'),
        ],
      );
      final al2 = motor.alumnos.where((a) => a.activo).skip(1).first;
      final insc = motor.inscribirAlumnoExamen(
        convocatoriaId: conv.id,
        alumnoId: al2.id,
        consentimientoTutorAceptado: true,
        excepcionAutorizada: true,
      );
      motor.asignarBloqueExamen(
        convocatoriaId: conv.id,
        bloque: 1,
        inscripcionIdsEnOrden: <String>[insc.id],
      );
      for (final s in conv.rubrosActivos) {
        motor.calificarSeccionExamen(
          inscripcionExamenId: insc.id,
          seccion: s,
          calificacion: 8.5,
          evaluadoEnIso: '2026-12-20T10:15:00',
        );
      }
      final eval = motor.inscripcionesExamen
          .firstWhere((i) => i.id == insc.id)
          .evaluacionOpcional!;
      expect(eval.promedioPara(conv.rubrosActivos), closeTo(8.5, 0.01));
      motor.firmarBloqueExamen(
        convocatoriaId: conv.id,
        bloque: 1,
        firmadoPor: 'GM Woo',
        firmadoEnIso: '2026-12-20T11:00:00',
        firmaPngBase64Opcional: 'iVBORw0KGgo=',
        exigirPagoDerechoExamen: false,
      );
      expect(motor.convocatoriasExamen.firstWhere((c) => c.id == conv.id).bloque(1)!.firmado, isTrue);
    });
  });
}
