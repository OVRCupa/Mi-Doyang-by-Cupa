import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

/// Paso 2 del rediseño 2027: con sesión, el rol lo decide el servidor y no
/// hay botones para cambiar de rol. Solo "Cambiar de usuario", que cierra la
/// sesión.
void main() {
  Future<ProviderContainer> montar(WidgetTester tester, Size tamano) async {
    await tester.binding.setSurfaceSize(tamano);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        iniciarEnPantallaInicioProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const MiDoyangApp()),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('Papá con sesión: no ve botones de recepción ni de tatami', (tester) async {
    final container = await montar(tester, const Size(360, 800));
    container
        .read(controladorDoyangProvider.notifier)
        .entrarConRolDeSesion(RolUsuario.tutor, tutorId: 'tutor-laura');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('selector-vista-recepcion')), findsNothing);
    expect(find.byKey(const Key('selector-vista-instructor')), findsNothing);
    expect(find.byKey(const Key('selector-vista-padre')), findsNothing);
    expect(find.byKey(const Key('selector-vista-ajustes')), findsNothing);
    expect(find.byKey(const Key('selector-cerrar-sesion')), findsOneWidget);

    // Aunque algo pida otro rol, la sesión de papá no cambia
    container.read(controladorDoyangProvider.notifier)
      ..cambiarRolActivo(RolUsuario.instructor)
      ..abrirRecepcionSeccion(0)
      ..irAInicio();
    await tester.pumpAndSettle();
    expect(container.read(controladorDoyangProvider).rolActivo, RolUsuario.tutor);
    expect(container.read(controladorDoyangProvider).mostrarInicio, isFalse);
  });

  testWidgets('Instructor con sesión: "Cambiar de usuario" cierra la sesión', (tester) async {
    final container = await montar(tester, const Size(360, 800));
    final ctrl = container.read(controladorDoyangProvider.notifier);
    ctrl.entrarConRolDeSesion(RolUsuario.instructor);
    await tester.pumpAndSettle();
    expect(find.textContaining('PASE DE LISTA EN TATAMI'), findsOneWidget);

    await tester.tap(find.byKey(const Key('selector-cerrar-sesion')));
    await tester.pumpAndSettle();
    final estado = container.read(controladorDoyangProvider);
    expect(estado.rolDeSesion, isNull);
    expect(estado.mostrarInicio, isTrue);
  });

  testWidgets('Recepción con sesión: ve su caja pero no el portal de papás', (tester) async {
    final container = await montar(tester, const Size(1366, 768));
    container
        .read(controladorDoyangProvider.notifier)
        .entrarConRolDeSesion(RolUsuario.recepcion);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('selector-vista-recepcion')), findsOneWidget);
    expect(find.byKey(const Key('selector-vista-padre')), findsNothing);
    // Desde el 20 dic entra a Tatami: ahí se crean y organizan los exámenes.
    expect(find.byKey(const Key('selector-vista-instructor')), findsOneWidget);
    expect(find.byKey(const Key('selector-cerrar-sesion')), findsOneWidget);
    // Tocar el menú no la vuelve dueña: sin Nómina.
    await tester.tap(find.byKey(const Key('selector-vista-recepcion')));
    await tester.pumpAndSettle();
    expect(container.read(controladorDoyangProvider).rolActivo, RolUsuario.recepcion);
    expect(find.byKey(const Key('nav-recepcion-0')), findsOneWidget);
    expect(find.byKey(const Key('nav-recepcion-7')), findsNothing);
  });

  testWidgets('Exámenes: recepción organiza, no aprueba sin calificar; instructor no organiza',
      (tester) async {
    final container = await montar(tester, const Size(1366, 900));
    final ctrl = container.read(controladorDoyangProvider.notifier);
    final motor = container.read(controladorDoyangProvider).motor;
    final insc = ctrl.inscribirAExamen(
      convocatoriaId: 'conv-invierno-2026',
      alumnoId: 'alumno-mateo',
      consentimientoTutorAceptado: true,
    );
    ctrl.cobrarCargos(
      tutorId: 'tutor-laura',
      abonosPorCargoId: <String, int>{
        insc!.cargoId: motor.cargos.firstWhere((c) => c.id == insc.cargoId).saldoCentavos,
      },
      metodoPago: MetodoPago.efectivo,
    );
    final aprobar = find.byKey(const Key('btn-aprobar-examen-alumno-mateo'));

    ctrl.abrirOrganizarExamen();
    await tester.pumpAndSettle();
    expect(aprobar, findsOneWidget, reason: 'el dueño sí puede');
    // Sin bloque también pregunta antes de subirlo de cinta.
    await tester.ensureVisible(aprobar);
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 180)));
    await tester.tap(aprobar);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirmar-aprobar-sin-calificar')), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    ctrl.entrarConRolDeSesion(RolUsuario.recepcion);
    ctrl.abrirOrganizarExamen();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('examen-nuevo')), findsOneWidget);
    expect(aprobar, findsNothing);
    expect(ctrl.evaluarAlumnoEnExamen(inscripcionExamenId: insc.id, dictamen: true), isFalse);
    expect(
      container.read(controladorDoyangProvider).motor.obtenerAlumnoPorId('alumno-mateo').gradoActualId,
      'grado-6-kup',
    );

    ctrl.entrarConRolDeSesion(RolUsuario.instructor);
    ctrl.abrirOrganizarExamen();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('examen-nuevo')), findsNothing);
    expect(find.byKey(const Key('btn-organizar-examen-tatami')), findsNothing);
    expect(
      ctrl.crearExamen(titulo: 'X', fechaIso: '2099-01-01', sinodal: 'S').error,
      contains('dueño'),
    );
  });
}
