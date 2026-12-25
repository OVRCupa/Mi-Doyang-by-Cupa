import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/widgets/familias_recepcion.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  testWidgets('Recepción inscribe una solicitud ya llena y descarta otra (360)', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        iniciarEnPantallaInicioProvider.overrideWithValue(false),
        sincronizacionAutomaticaProvider.overrideWithValue(false),
      ],
    );
    addTearDown(c.dispose);
    final motor = c.read(controladorDoyangProvider).motor;
    for (final (id, tutorId) in const <(String, String?)>[
      ('sol-1', 'tutor-laura'),
      ('sol-2', null),
    ]) {
      motor.solicitudesInscripcion.add(
        SolicitudInscripcion(
          id: id,
          creadaEnIso: '2026-12-24T10:00:00.000',
          tutorIdOpcional: tutorId,
          nombreTutor: 'Eva',
          whatsappTutor: '6621234567',
          nombre: id,
          apellidos: 'Paz',
          fechaNacimientoIso: '2017-02-03',
          rama: SexoRama.femenil,
          declaracionPatriaPotestad: true,
          aceptoAviso: true,
        ),
      );
    }
    final tutores = motor.tutores.length;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => mostrarSolicitudesInscripcion(ctx),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> tocar(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tocar(find.text('abrir'));
    await tocar(find.byKey(const Key('btn-inscribir-sol-1')));
    expect(find.text('Se agrega a su familia, que ya está registrada.'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tocar(find.textContaining('Siguiente'));
    }
    await tocar(find.textContaining('Inscribir alumno'));
    final m = c.read(controladorDoyangProvider).motor;
    final nuevo = m.alumnosActivos.last;
    expect(nuevo.nombre, 'sol-1');
    expect(nuevo.tutorId, 'tutor-laura');
    expect(nuevo.sexoRama, SexoRama.femenil);
    expect(m.tutores, hasLength(tutores));
    expect(m.solicitudesInscripcion.single.id, 'sol-2');

    await tocar(find.byKey(const Key('btn-descartar-sol-2')));
    await tocar(find.byKey(const Key('btn-confirmar-descartar')));
    expect(find.text('No hay solicitudes por revisar.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
