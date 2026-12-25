import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_app/widgets/cobranza_doyang.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  Future<ProviderContainer> montar(WidgetTester tester, {double ancho = 1366}) async {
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
    return c;
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  MotorDoyang motor(ProviderContainer c) => c.read(controladorDoyangProvider).motor;

  for (final ancho in <double>[360, 800, 1366]) {
    testWidgets('Cobranza se usa completa a $ancho', (tester) async {
      final c = await montar(tester, ancho: ancho);
      final ctrl = c.read(controladorDoyangProvider.notifier);
      motor(c).agregarCargo(
        tutorId: motor(c).tutores.first.id,
        concepto: 'Playera',
        montoCentavos: 20000,
        vencimientoIso: '2026-01-05',
      );
      ctrl.abrirRecepcionSeccion(0);
      await tester.pumpAndSettle();

      await tocar(tester, find.byKey(const Key('btn-mensualidades-todos')));
      final faltaban = motor(c).mensualidadesPorGenerar(periodoActual()).length;
      if (faltaban > 0) {
        await tocar(tester, find.byKey(const Key('btn-confirmar-cobranza')));
      } else {
        await tocar(tester, find.text('Cerrar'));
      }
      expect(motor(c).mensualidadesPorGenerar(periodoActual()), isEmpty);

      await tocar(tester, find.byKey(const Key('btn-aplicar-recargos')));
      await tocar(
        tester,
        find.byWidgetPredicate(
          (w) => w is Text && (w.data == 'Cancelar' || w.data == 'Cerrar'),
        ),
      );

      await tocar(tester, find.byKey(const Key('btn-quien-debe')));
      final tutor = motor(c).tutores.first;
      expect(find.byKey(Key('adeudo-${tutor.id}')), findsOneWidget);
      await tocar(tester, find.byKey(Key('btn-cobrar-familia-${tutor.id}')));
      expect(c.read(controladorDoyangProvider).tutorActual.id, tutor.id);

      await tocar(tester, find.byKey(const Key('btn-otro-cargo')));
      await tocar(tester, find.byKey(const Key('btn-guardar-cargo')));
      expect(find.text('Escribe qué se cobra.'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('cargo-tipo-inscripcion')));
      await tocar(tester, find.byKey(const Key('btn-guardar-cargo')));
      final cargo = motor(c).cargos.lastWhere((x) => x.tipo == TipoCargo.inscripcion);
      expect(cargo.totalCentavos, motor(c).academia.inscripcionCentavos);

      await tocar(tester, find.byKey(Key('btn-anular-cargo-${cargo.id}')));
      await tocar(tester, find.byKey(const Key('btn-confirmar-motivo')));
      expect(find.text('Escribe el motivo.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('input-motivo')), 'Error');
      await tocar(tester, find.byKey(const Key('btn-confirmar-motivo')));
      expect(
        motor(c).cargos.firstWhere((x) => x.id == cargo.id).estado,
        EstadoCargo.cancelado,
      );

      await tocar(tester, find.byKey(const Key('btn-cerrar-caja')));
      await tester.enterText(find.byKey(const Key('input-cierre-contado')), '999');
      await tocar(tester, find.byKey(const Key('btn-guardar-cierre')));
      expect(find.textContaining('No cuadra'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('input-cierre-nota')), 'Cambio');
      await tocar(tester, find.byKey(const Key('btn-guardar-cierre')));
      expect(motor(c).cierresCaja, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Dar de baja pide motivo y se reactiva desde Inactivos', (tester) async {
    final c = await montar(tester);
    c.read(controladorDoyangProvider.notifier).abrirRecepcionSeccion(1);
    await tester.pumpAndSettle();
    final alumno = motor(c).obtenerAlumnoPorId('alumno-mateo');
    final boton = find.byKey(Key('btn-cambiar-activo-${alumno.id}'));

    await tocar(tester, find.textContaining(alumno.nombre).first);
    await tocar(tester, boton);
    await tester.enterText(find.byKey(const Key('input-motivo')), 'Se mudó');
    await tocar(tester, find.byKey(const Key('btn-confirmar-motivo')));
    expect(motor(c).obtenerAlumnoPorId(alumno.id).activo, isFalse);

    await tocar(tester, find.byKey(const Key('chip-filtro-inactivos')));
    await tocar(tester, find.textContaining(alumno.nombre).last);
    expect(find.textContaining('Motivo: Se mudó'), findsOneWidget);
    await tocar(tester, boton);
    expect(motor(c).obtenerAlumnoPorId(alumno.id).activo, isTrue);
    expect(tester.takeException(), isNull);
  });

  test('El recordatorio dice cuánto debe y de qué', () {
    final m = MotorDoyang.demo()..cargos.clear();
    m.agregarCargo(
      tutorId: m.tutores.first.id,
      concepto: 'Playera',
      montoCentavos: 20000,
      vencimientoIso: '2026-01-05',
    );
    final t = mensajeRecordatorio(m.adeudosPorFamilia().single, 'Leones');
    expect(t, contains('Playera: ${formatearMxn(20000)}'));
    expect(t, contains('Leones'));
  });
}
