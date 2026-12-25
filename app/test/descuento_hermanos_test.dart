import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/widgets/ajustes_doyang.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  for (final ancho in <double>[360, 1366]) {
    testWidgets('Descuento de hermanos en cantidad fija a $ancho', (tester) async {
      await tester.binding.setSurfaceSize(Size(ancho, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = ProviderContainer(
        overrides: [
          almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (_, ref, _) => SingleChildScrollView(
                  child: SeccionAjustesDoyang(
                    estado: ref.watch(controladorDoyangProvider),
                    ctrl: ref.read(controladorDoyangProvider.notifier),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      AcademiaConfig acad() => c.read(controladorDoyangProvider).motor.academia;
      Future<void> tocar(String llave) async {
        final f = find.byKey(Key(llave));
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tocar('fila-ajuste-mensualidad');
      expect(find.byKey(const Key('input-desc-hermano-2')), findsNothing);
      await tocar('desc-hermanos-cantidad');
      await tester.enterText(find.byKey(const Key('input-desc-hermano-2')), '99999');
      await tocar('btn-guardar-mensualidad-academia');
      expect(find.textContaining('no pueden ser más'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('input-desc-hermano-2')), '100');
      await tester.enterText(find.byKey(const Key('input-desc-hermano-3')), '0');
      await tocar('btn-guardar-mensualidad-academia');
      expect(acad().descuentoSegundoHermanoCentavosOpcional, 10000);
      expect(acad().descuentoTercerHermanoCentavosOpcional, 0);
      expect(find.textContaining(r'hermanos $100.00 y $0.00'), findsOneWidget);

      await tocar('fila-ajuste-mensualidad');
      await tocar('desc-hermanos-porcentaje');
      await tocar('btn-guardar-mensualidad-academia');
      expect(acad().descuentoSegundoHermanoCentavosOpcional, isNull);
      expect(acad().descuentoSegundoHermanoPct, 10);
      expect(tester.takeException(), isNull);
    });
  }
}
