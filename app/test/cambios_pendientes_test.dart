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

    // Abre en Por fila; el tablero se elige.
    expect(find.byKey(const Key('grid-tablero-examen')), findsNothing);
    addTearDown(() => CalificarPorFilaState.ultimaVistaTablero = false);
    await tester.tap(find.text('Tablero'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('grid-tablero-examen')), findsOneWidget);
    expect(CalificarPorFilaState.ultimaVistaTablero, isTrue);

    // Subir al segundo alumno al primer lugar
    await tester.tap(find.byKey(Key('tablero-subir-${ins[1].id}')));
    await tester.pumpAndSettle();
    expect(ultimoOrden, equals(<String>[ins[1].id, ins[0].id]));

    // Abrir ventana de calificación del primer alumno en el tablero
    await tester.tap(find.byKey(Key('tarjeta-tablero-${ins[1].id}')));
    await tester.pumpAndSettle();

    // 19 · Tocar 9 en Básicos apunta 9 y pasa solo a Pateo (sin cerrar).
    await tester.tap(find.byKey(const Key('modal-nota-9')));
    await tester.pumpAndSettle();
    // ½ y luego 9 en Pateo: 9.5.
    await tester.tap(find.byKey(const Key('modal-nota-medio')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('modal-nota-9')));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 de 5 rubros'), findsOneWidget);
    expect(find.text('9.3'), findsOneWidget); // promedio parcial (9 + 9.5) / 2
    // Nada se guarda hasta "Guardar y volver".
    expect(calificaciones[ins[1].id], isNull);

    await tester.tap(find.byKey(const Key('calificar-guardar-y-volver')));
    await tester.pumpAndSettle();
    expect(calificaciones[ins[1].id]?[SeccionExamen.soguiKisul], equals(9.0));
    expect(calificaciones[ins[1].id]?[SeccionExamen.balKisul], equals(9.5));
    // Regresa al tablero que se estaba usando.
    expect(find.byKey(const Key('calificar-guardar-y-volver')), findsNothing);
    expect(find.byKey(const Key('grid-tablero-examen')), findsOneWidget);
  });

  testWidgets('19 · cerrar con la X con cambios pregunta una vez si se guardan',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final motor = MotorDoyang.demo();
    final alumno = motor.alumnosActivos.first;
    final conv = motor.crearExamen(
      titulo: 'Examen Diciembre',
      fechaIso: '2099-12-20',
      sinodal: 'Sinodal',
    );
    motor.organizarBloquesExamen(
      convocatoriaId: conv.id,
      bloques: <BloqueExamen>[
        BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
      ],
    );
    final ins = motor.inscribirAlumnoExamen(
      convocatoriaId: conv.id,
      alumnoId: alumno.id,
      consentimientoTutorAceptado: true,
      excepcionAutorizada: true,
      motivoExcepcionOpcional: 'Prueba',
      rolActor: RolUsuario.dueno,
    );
    motor.asignarBloqueExamen(
      convocatoriaId: conv.id,
      bloque: 1,
      inscripcionIdsEnOrden: <String>[ins.id],
    );
    final guardadas = <SeccionExamen, double>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CalificarPorFila(
            convocatoria: motor.convocatoriasExamen.last,
            bloque: 1,
            inscripciones: motor.inscripcionesExamen
                .where((i) => i.convocatoriaId == conv.id)
                .toList(),
            datosDe: (i) => (
              nombre: motor.obtenerAlumnoPorId(i.alumnoId).nombreCompleto,
              grado: motor.obtenerGradoPorId(i.gradoActualId),
            ),
            alCalificar: (i, s, v) => guardadas[s] = v,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Por fila: tocar el nombre abre la misma ventana.
    await tester.tap(find.byKey(Key('abrir-ventana-${ins.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('modal-nota-8')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('calificar-cerrar')));
    await tester.pumpAndSettle();
    expect(find.text('¿Guardar los cambios de este alumno?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('calificar-guardar-al-cerrar')));
    await tester.pumpAndSettle();
    expect(guardadas[SeccionExamen.soguiKisul], 8.0);
    expect(find.byKey(const Key('calificar-cerrar')), findsNothing);
  });
}
