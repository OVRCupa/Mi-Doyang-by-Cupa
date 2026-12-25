import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  Future<ProviderContainer> montar(WidgetTester tester, int seccion) async {
    await tester.binding.setSurfaceSize(const Size(1366, 900));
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
    c.read(controladorDoyangProvider.notifier).abrirRecepcionSeccion(seccion);
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('Nómina: desactivar un puesto pregunta y no rompe la pantalla', (tester) async {
    final c = await montar(tester, 7);
    PuestoPersonal puesto() => c
        .read(controladorDoyangProvider)
        .motor
        .puestosPersonal
        .firstWhere((p) => p.id == 'puesto-instructor');
    final chip = find.byKey(const Key('puesto-puesto-instructor'));

    await tocar(tester, chip);
    expect(puesto().activo, isTrue, reason: 'un toque ya no lo desactiva');
    await tocar(tester, find.byKey(const Key('btn-alternar-puesto')));
    expect(puesto().activo, isFalse);
    expect(tester.takeException(), isNull);

    await tocar(tester, chip);
    await tester.enterText(find.byKey(const Key('input-editar-puesto')), 'Sabonim');
    await tocar(tester, find.byKey(const Key('btn-guardar-nombre-puesto')));
    expect(puesto().nombre, 'Sabonim');
    expect(puesto().activo, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nómina: con todos los puestos inactivos la pantalla sigue', (tester) async {
    final c = await montar(tester, 7);
    final ctrl = c.read(controladorDoyangProvider.notifier);
    for (final p in List<PuestoPersonal>.of(
      c.read(controladorDoyangProvider).motor.puestosPersonal,
    )) {
      ctrl.guardarPuestoPersonal(id: p.id, nombre: p.nombre, activo: false);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Nómina: dice qué dato falta', (tester) async {
    await montar(tester, 7);
    await tocar(tester, find.byKey(const Key('btn-crear-puesto')));
    expect(find.text('Escribe el nombre del puesto.'), findsOneWidget);
    await tocar(tester, find.byKey(const Key('btn-agregar-personal')));
    expect(find.text('Escribe el nombre.'), findsOneWidget);
    expect(find.text('Escribe un sueldo mayor a cero.'), findsOneWidget);
  });

  testWidgets('Formato de examen: guardar cierra sin error y conserva el texto', (tester) async {
    final c = await montar(tester, 5);
    await tocar(tester, find.text('Formato de examen y afiliación'));
    await tester.enterText(find.byKey(const Key('input-afiliacion-texto')), 'FMTKD');
    await tocar(tester, find.byKey(const Key('btn-guardar-formato-examen')));
    expect(tester.takeException(), isNull);
    expect(
      c.read(controladorDoyangProvider).motor.academia.afiliacionTextoOpcional,
      'FMTKD',
    );
  });
}
