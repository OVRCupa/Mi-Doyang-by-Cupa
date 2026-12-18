import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_app/widgets/calificar_por_fila.dart';
import 'package:mi_doyang_app/widgets/dialogos_servidor.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  testWidgets('DialogoConexion permite mostrar y ocultar la contraseña con el ojito', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: DialogoConexion()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final campo = tester.widget<TextField>(find.byKey(const Key('conexion-password')));
    expect(campo.obscureText, isTrue);

    await tester.tap(find.byKey(const Key('conexion-password-toggle')));
    await tester.pumpAndSettle();

    final campoVisible =
        tester.widget<TextField>(find.byKey(const Key('conexion-password')));
    expect(campoVisible.obscureText, isFalse);
  });

  testWidgets('Nómina y Mi academia solo son visibles para dueño y se ocultan en recepción', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const ProviderScope(child: MiDoyangApp()));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MiDoyangApp)),
    );
    final ctrl = container.read(controladorDoyangProvider.notifier);

    // En General como dueño, abrir Nómina (7)
    ctrl.abrirRecepcionSeccion(7);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav-recepcion-7')), findsOneWidget);

    // Cambiar a recepción desde General (6): Nómina (7) desaparece
    ctrl.abrirRecepcionSeccion(6);
    ctrl.cambiarRolActivo(RolUsuario.recepcion);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav-recepcion-7')), findsNothing);
    expect(find.byKey(const Key('nav-recepcion-6')), findsOneWidget);
  });

  testWidgets('Tablero de examen de kups reordena, califica con auto-avance y cambia de alumno', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final motor = MotorDoyang.demo();
    final conv = ConvocatoriaExamen(
      id: 'conv-tablero-1',
      academiaId: motor.academia.id,
      titulo: 'Examen Tablero',
      fechaIso: '2026-12-20',
      sinodal: 'Sabonim Test',
      bloques: <BloqueExamen>[
        BloqueExamen(numero: 1, horaInicio: '10:00', horaFin: '11:00'),
      ],
    );
    motor.crearConvocatoriaExamen(conv);
    final alumnos = motor.alumnosActivos.take(2).toList();
    final ins = <InscripcionExamen>[];
    for (final a in alumnos) {
      ins.add(
        motor.inscribirAlumnoExamen(
          convocatoriaId: conv.id,
          alumnoId: a.id,
          consentimientoTutorAceptado: true,
          excepcionAutorizada: true,
          motivoExcepcionOpcional: 'Prueba de tablero',
          rolActor: RolUsuario.dueno,
        ),
      );
    }
    motor.asignarBloqueExamen(
      convocatoriaId: conv.id,
      bloque: 1,
      inscripcionIdsEnOrden: ins.map((i) => i.id).toList(),
    );

    List<String>? ultimoOrden;
    final calificaciones = <String, Map<SeccionExamen, double>>{};

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return CalificarPorFila(
                convocatoria: motor.convocatoriasExamen.last,
                bloque: 1,
                inscripciones: motor.inscripcionesExamen
                    .where((i) => i.convocatoriaId == conv.id)
                    .toList(),
                datosDe: (i) => (
                  nombre: motor.obtenerAlumnoPorId(i.alumnoId).nombreCompleto,
                  grado: motor.obtenerGradoPorId(i.gradoActualId),
                ),
                alCalificar: (i, s, v) {
                  setState(() {
                    motor.calificarSeccionExamen(
                      inscripcionExamenId: i.id,
                      seccion: s,
                      calificacion: v,
                      evaluadoEnIso: '2026-12-20T10:00:00',
                    );
                    calificaciones.putIfAbsent(i.id, () => <SeccionExamen, double>{})[s] = v;
                  });
                },
                alReordenar: (ids) {
                  setState(() {
                    ultimoOrden = ids;
                    motor.asignarBloqueExamen(
                      convocatoriaId: conv.id,
                      bloque: 1,
                      inscripcionIdsEnOrden: ids,
                    );
                  });
                },
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('grid-tablero-examen')), findsOneWidget);

    // Subir al segundo alumno al primer lugar
    await tester.tap(find.byKey(Key('tablero-subir-${ins[1].id}')));
    await tester.pumpAndSettle();
    expect(ultimoOrden, equals(<String>[ins[1].id, ins[0].id]));

    // Abrir ventana de calificación del primer alumno en el tablero
    await tester.tap(find.byKey(Key('tarjeta-tablero-${ins[1].id}')));
    await tester.pumpAndSettle();

    // Tocar nota 9 en Básicos -> debe guardar 9 y avanzar a Pateo
    await tester.tap(find.byKey(const Key('modal-nota-9')));
    await tester.pumpAndSettle();
    expect(calificaciones[ins[1].id]?[SeccionExamen.soguiKisul], equals(9.0));

    // Tocar nota 10 -> debe guardarse en Pateo automáticamente
    await tester.tap(find.byKey(const Key('modal-nota-10')));
    await tester.pumpAndSettle();
    expect(calificaciones[ins[1].id]?[SeccionExamen.balKisul], equals(10.0));

    // Pasar al siguiente alumno sin cerrar
    await tester.tap(find.byKey(const Key('modal-alumno-siguiente')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(motor.obtenerAlumnoPorId(ins[0].alumnoId).nombreCompleto),
      findsWidgets,
    );
  });
}
