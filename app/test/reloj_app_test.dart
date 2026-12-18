import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  tearDown(() => relojDoyang = DateTime.now);

  test(
    'registrarAsistenciaAlumno sin fechaDiaIso usa el día local de relojDoyang',
    () async {
      final nocheLocal = DateTime(2027, 6, 10, 21, 30);
      relojDoyang = () => nocheLocal;

      final container = ProviderContainer(
        overrides: [
          almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          puenteLocalProvider.overrideWithValue(null),
          sincronizacionAutomaticaProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(controladorDoyangProvider.notifier);
      await ctrl.cargado;

      final ok = ctrl.registrarAsistenciaAlumno(alumnoId: 'alumno-mateo');
      expect(ok, isTrue);

      final asistencia =
          container.read(controladorDoyangProvider).motor.asistencias.last;
      expect(asistencia.alumnoId, equals('alumno-mateo'));
      expect(asistencia.fechaDiaIso, equals('2027-06-10'));
      expect(
        asistencia.registradaEnIso,
        equals(nocheLocal.toUtc().toIso8601String()),
      );
    },
  );

  testWidgets(
    'VistaInstructorAndroid muestra y marca asistencia usando el día local de relojDoyang',
    (WidgetTester tester) async {
      final nocheLocal = DateTime(2027, 6, 10, 21, 30);
      relojDoyang = () => nocheLocal;

      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
            almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
            puenteLocalProvider.overrideWithValue(null),
            iniciarEnPantallaInicioProvider.overrideWithValue(false),
            sincronizacionAutomaticaProvider.overrideWithValue(false),
          ],
          child: const MiDoyangApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('selector-vista-instructor')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('JUE 10 DE JUNIO'),
        findsOneWidget,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MiDoyangApp)),
      );
      final ctrl = container.read(controladorDoyangProvider.notifier);
      expect(
        ctrl.guardarPaseDeLista(
          fechaDiaIso: '2027-06-10',
          estadosPorAlumnoId: const <String, EstadoAsistencia>{
            'alumno-mateo': EstadoAsistencia.presente,
          },
        ),
        isTrue,
      );
      final asistencia =
          container.read(controladorDoyangProvider).motor.asistencias.last;
      expect(asistencia.alumnoId, equals('alumno-mateo'));
      expect(asistencia.fechaDiaIso, equals('2027-06-10'));
    },
  );
}
