import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/widgets/reconocimientos_examen_doyang.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  for (final tamano in <Size>[const Size(360, 800), const Size(1280, 800)]) {
    testWidgets('al terminar el examen se ve y se puede compartir el resumen a ${tamano.width}',
        (tester) async {
      await tester.binding.setSurfaceSize(tamano);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final motor = MotorDoyang.demo();
      final conv = motor.convocatoriasExamen.first;
      for (final a in <String>['alumno-mateo', 'alumno-sofia']) {
        motor.inscribirAlumnoExamen(
          convocatoriaId: conv.id,
          alumnoId: a,
          consentimientoTutorAceptado: true,
          excepcionAutorizada: true,
          motivoExcepcionOpcional: 'Prueba',
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: PantallaReconocimientosExamen(
            academia: motor.academia,
            convocatoria: conv,
            inscripciones: motor.inscripcionesExamen
                .where((i) => i.convocatoriaId == conv.id)
                .toList(),
            alumnoDe: motor.obtenerAlumnoPorId,
            gradoDe: motor.obtenerGradoPorId,
            resumen: motor.resumenDeExamen(conv.id),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('resumen-presentaron')), findsOneWidget);
      expect(find.text('presentaron examen'), findsOneWidget);
      expect(find.byKey(const Key('resumen-primera-vez')), findsOneWidget);
      expect(find.byKey(const Key('resumen-grado-mas-alto')), findsOneWidget);
      expect(find.byKey(const Key('btn-compartir-resumen-examen')), findsOneWidget);
    });
  }
}
