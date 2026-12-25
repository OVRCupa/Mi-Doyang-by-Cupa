import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  Future<void> tocar(WidgetTester tester, String llave) async {
    final f = find.byKey(Key(llave));
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  for (final ancho in <double>[360, 1366]) {
    testWidgets('Becar desde Cobranza y cambiar desde la ficha a $ancho', (tester) async {
      await tester.binding.setSurfaceSize(Size(ancho, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = ProviderContainer(
        overrides: [
          almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          iniciarEnPantallaInicioProvider.overrideWithValue(false),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const MiDoyangApp()),
      );
      await tester.pumpAndSettle();
      MotorDoyang motor() => c.read(controladorDoyangProvider).motor;
      Alumno mateo() => motor().obtenerAlumnoPorId('alumno-mateo');

      motor().cargos.removeWhere((x) => x.alumnoId == mateo().id);
      motor().generarMensualidadesAcademia('2027-03');
      c.read(controladorDoyangProvider.notifier).abrirRecepcionSeccion(0);
      await tester.pumpAndSettle();
      await tocar(tester, 'btn-becas');
      expect(find.text('Todos los alumnos pagan lo normal.'), findsOneWidget);
      final buscador = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(buscador, mateo().nombreCompleto);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(InkWell, mateo().nombreCompleto),
        ).first,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('beca-ajustar')), findsNothing);
      await tocar(tester, 'beca-mensualidad-becado');
      await tocar(tester, 'beca-ajustar');
      await tocar(tester, 'beca-examen-otro');
      await tocar(tester, 'btn-guardar-beca');
      expect(find.text('Escribe cuánto paga, por ejemplo 350.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('beca-examen-monto')), '350');
      await tester.pumpAndSettle();
      await tocar(tester, 'btn-guardar-beca');

      expect(mateo().cuotaMensualCentavosOpcional, 0);
      expect(mateo().cuotaExamenCentavosOpcional, 35000);
      expect(mateo().cuotaTorneoCentavosOpcional, isNull);
      expect(motor().cargosPendientesTutor(mateo().tutorId)
          .any((x) => x.alumnoId == mateo().id), isFalse);
      expect(find.byKey(Key('beca-${mateo().id}')), findsOneWidget);
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();

      c.read(controladorDoyangProvider.notifier).abrirRecepcionSeccion(1);
      await tester.pumpAndSettle();
      final fila = find.textContaining(mateo().nombre).first;
      await tester.ensureVisible(fila);
      await tester.pumpAndSettle();
      await tester.tap(fila);
      await tester.pumpAndSettle();
      expect(
        find.text('Mensualidad: becado · Examen: ${formatearMxn(35000)}'),
        findsOneWidget,
      );
      await tocar(tester, 'btn-beca-${mateo().id}');
      await tocar(tester, 'beca-mensualidad-normal');
      await tocar(tester, 'beca-examen-normal');
      await tocar(tester, 'btn-guardar-beca');
      expect(mateo().tieneCuotaEspecial, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
}
