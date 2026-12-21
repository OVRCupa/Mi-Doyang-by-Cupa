import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/pantallas/vista_instructor_android.dart';
import 'package:mi_doyang_app/widgets/historial_examenes_doyang.dart';

void main() {
  for (final tamano in <Size>[const Size(360, 800), const Size(1280, 800)]) {
    testWidgets('Tatami › Exámenes › Historial abre un examen y su resumen a ${tamano.width}',
        (tester) async {
      await tester.binding.setSurfaceSize(tamano);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ctrl = container.read(controladorDoyangProvider.notifier);
      final motor = container.read(controladorDoyangProvider).motor;
      final conv = motor.convocatoriasExamen.first;
      ctrl.inscribirAExamen(
        convocatoriaId: conv.id,
        alumnoId: 'alumno-mateo',
        consentimientoTutorAceptado: true,
        excepcionAutorizada: true,
        motivoExcepcionOpcional: 'Prueba',
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: VistaInstructorAndroid())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav-tatami-2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('btn-organizar-examen-tatami')), findsOneWidget);
      expect(find.byKey(const Key('btn-abrir-sinodal-tatami')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('btn-historial-examenes-tatami')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn-historial-examenes-tatami')));
      await tester.pumpAndSettle();
      expect(find.byType(HistorialExamenesDoyang), findsOneWidget);
      await tester.tap(find.byKey(Key('historial-examen-${conv.id}')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(PantallaDetalleExamen), findsOneWidget);
      expect(find.byKey(const Key('btn-compartir-resumen-examen')), findsOneWidget);
      expect(find.byKey(const Key('resumen-presentaron')), findsOneWidget);
      expect(find.textContaining('Mateo'), findsWidgets);
      expect(find.byKey(const Key('firma-hecho-con-mi-doyang')), findsOneWidget);
    });
  }
}
