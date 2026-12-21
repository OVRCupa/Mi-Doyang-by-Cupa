import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/pantallas/vista_instructor_android.dart';
import 'package:mi_doyang_app/widgets/calificar_por_fila.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  testWidgets(
    'MODIFICACIONES v2 (Puntos 8, 9 y 10) · Destacado, comentario general, firma con trazo, reconocimientos y reapertura',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final motor = MotorDoyang.demo();
      final conv = motor.convocatoriasExamen.first;
      final insc = motor.inscripcionesExamen
          .where((i) => i.convocatoriaId == conv.id)
          .firstOrNull ??
          motor.inscribirAlumnoExamen(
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
          calificacion: 9.0,
          evaluadoEnIso: '2026-12-19T09:15:00',
        );
      }

      final almacen = AlmacenMemoriaDoyang();
      await almacen.guardar(motor.toJson());
      final container = ProviderContainer(
        overrides: [
          almacenDoyangProvider.overrideWithValue(almacen),
          sincronizacionAutomaticaProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: VistaInstructorAndroid()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir Tatami › Exámenes › "Evaluar examen"
      await tester.tap(find.byKey(const Key('nav-tatami-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Evaluar examen'));
      await tester.pumpAndSettle();

      addTearDown(() => CalificarPorFilaState.ultimaVistaTablero = false);
      await tester.tap(find.text('Tablero'));
      await tester.pumpAndSettle();

      // Punto 9 · Marcar destacado con estrella y editar comentario general
      await tester.tap(find.byKey(Key('tablero-estrella-${insc.id}')));
      await tester.pumpAndSettle();
      expect(
        container
            .read(controladorDoyangProvider)
            .motor
            .convocatoriasExamen
            .first
            .bloque(1)!
            .destacadoInscripcionIdOpcional,
        equals(insc.id),
      );

      await tester.tap(find.byKey(const Key('btn-editar-comentario-bloque')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('input-comentario-general-bloque')),
        'Excelente disciplina del grupo.',
      );
      await tester.tap(find.byKey(const Key('btn-guardar-comentario-general-bloque')));
      await tester.pumpAndSettle();
      expect(find.text('"Excelente disciplina del grupo."'), findsOneWidget);

      // Punto 10 · Firmar bloque requiere trazo; al firmar abre Reconocimientos
      await tester.ensureVisible(find.byKey(const Key('sinodal-firmar')));
      await tester.tap(find.byKey(const Key('sinodal-firmar')));
      await tester.pumpAndSettle();

      final btnConfirmar = tester.widget<FilledButton>(
        find.byKey(const Key('sinodal-confirmar-firma')),
      );
      expect(btnConfirmar.onPressed, isNull);

      await tester.drag(find.byKey(const Key('firma-canvas')), const Offset(90, 25));
      await tester.pumpAndSettle();

      final btnConfirmarActivo = tester.widget<FilledButton>(
        find.byKey(const Key('sinodal-confirmar-firma')),
      );
      expect(btnConfirmarActivo.onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('sinodal-confirmar-firma')));
      await tester.pumpAndSettle();

      expect(find.text('Reconocimientos del examen'), findsOneWidget);
      expect(find.byKey(const Key('btn-compartir-reconocimientos')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Punto 8 · Bloque firmado muestra Reabrir bloque -> confirma -> Descartar cambios
      expect(find.byKey(const Key('aviso-bloque-firmado-1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tatami-reabrir-bloque-1')));
      await tester.pumpAndSettle();
      expect(find.text('¿Reabrir el bloque 1?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirmar-reabrir-bloque-1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('aviso-bloque-reabierto-1')), findsOneWidget);
      expect(find.byKey(const Key('tatami-descartar-bloque-1')), findsOneWidget);
      expect(find.byKey(const Key('tatami-refirmar-bloque-1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('tatami-descartar-bloque-1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('aviso-bloque-firmado-1')), findsOneWidget);
    },
  );
}
