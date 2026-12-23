// 20 dic · Buscador de alumnos, alta de equipo y de torneos, y avance al
// evaluar un examen.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_app/widgets/buscador_alumno.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  late ProviderContainer c;

  setUp(() {
    c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        sincronizacionAutomaticaProvider.overrideWithValue(false),
        iniciarEnPantallaInicioProvider.overrideWithValue(false),
      ],
    );
  });
  tearDown(() => c.dispose());

  ControladorDoyang ctrl() => c.read(controladorDoyangProvider.notifier);
  MotorDoyang motor() => c.read(controladorDoyangProvider).motor;
  Finder k(String llave) => find.byKey(Key(llave));

  Future<void> montar(WidgetTester t, Size tamano, {double letra = 1}) async {
    await t.binding.setSurfaceSize(tamano);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MediaQuery(
          data: MediaQueryData(size: tamano, textScaler: TextScaler.linear(letra)),
          child: const MiDoyangApp(),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  test('busca sin acentos, por palabras sueltas y por familia', () {
    expect(coincideBusqueda('jose nunez', <String>['José Núñez']), isTrue);
    expect(coincideBusqueda('nunez laura', <String>['José Núñez', 'Laura']), isTrue);
    expect(coincideBusqueda('pedro', <String>['José Núñez']), isFalse);
  });

  for (final tamano in <Size>[const Size(360, 740), const Size(1366, 800)]) {
    testWidgets('alta de artículo y venta con confirmación a ${tamano.width}', (t) async {
      await montar(t, tamano, letra: tamano.width < 600 ? 1.3 : 1);
      ctrl().abrirRecepcionSeccion(3);
      await t.pumpAndSettle();
      await tocar(t, k('equipo-agregar'));
      await t.enterText(k('producto-nombre'), 'Careta');
      await tocar(t, k('producto-guardar'));
      expect(find.textContaining('Escribe el precio'), findsOneWidget);
      await t.enterText(k('producto-precio'), '850.50');
      await t.enterText(k('producto-existencias'), '2');
      final guardar = t.getCenter(k('producto-guardar'));
      await t.tapAt(guardar);
      await t.tapAt(guardar);
      await t.pumpAndSettle();
      final nuevo = motor().productosEquipo.where((p) => p.nombre == 'Careta').single;
      expect(nuevo.precioCentavos, 85050);
      expect(nuevo.talla, 'Única');
      expect(t.takeException(), isNull);

      await t.enterText(k('buscador-equipo'), 'zzz');
      await t.pumpAndSettle();
      expect(find.textContaining('Nadie coincide'), findsOneWidget);
      await t.enterText(k('buscador-equipo'), 'sofia');
      await t.pumpAndSettle();
      await tocar(t, k('opcion-equipo-alumno-sofia'));
      final antes = motor().pedidosEquipo.length;
      await tocar(t, k('btn-pedir-recepcion-${nuevo.id}'));
      final ok = t.getCenter(k('confirmar-venta-equipo'));
      await t.tapAt(ok);
      await t.tapAt(ok);
      await t.pumpAndSettle();
      expect(motor().pedidosEquipo.length, antes + 1);
      expect(k('equipo-agregar'), findsOneWidget);
      expect(
        motor().productosEquipo.firstWhere((p) => p.id == nuevo.id).existencias,
        1,
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('alta de torneo y competidor con buscador a ${tamano.width}', (t) async {
      await montar(t, tamano);
      await tocar(t, k('selector-vista-instructor'));
      await tocar(t, k('nav-tatami-4'));
      await tocar(t, k('torneo-nuevo'));
      await t.enterText(k('torneo-nombre'), 'Copa Norte');
      await t.enterText(k('torneo-sede'), 'Hermosillo');
      await t.enterText(k('torneo-fecha'), '10/05/2099');
      await t.enterText(k('torneo-limite'), '11/05/2099');
      await t.enterText(k('torneo-cuota'), '750');
      await tocar(t, k('torneo-guardar'));
      expect(find.textContaining('no puede ser después'), findsOneWidget);
      await t.enterText(k('torneo-limite'), '01/05/2099');
      await tocar(t, k('torneo-guardar'));
      final torneo = motor().torneos.where((x) => x.nombre == 'Copa Norte').single;
      expect(torneo.fechaEventoIso, '2099-05-10');
      expect(find.textContaining('Copa Norte · Hermosillo'), findsOneWidget);
      await t.enterText(k('buscador-torneo'), 'mateo');
      await t.pumpAndSettle();
      await tocar(t, k('opcion-torneo-alumno-mateo'));
      await tocar(t, find.text('Inscribir competidor'));
      expect(motor().inscripcionesTorneo.where((i) => i.torneoId == torneo.id), isEmpty);
      await tocar(t, k('confirmar-autorizacion-tutor'));
      expect(
        motor().inscripcionesTorneo.where((i) => i.torneoId == torneo.id).single.alumnoId,
        'alumno-mateo',
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('un instructor con sesión no agrega torneos', (t) async {
    await montar(t, const Size(1366, 800));
    ctrl().entrarConRolDeSesion(RolUsuario.instructor);
    await t.pumpAndSettle();
    await tocar(t, k('nav-tatami-4'));
    expect(k('torneo-nuevo'), findsNothing);
    expect(k('torneo-editar'), findsNothing);
  });

  testWidgets('Caja: sin botón por familia; se escribe y se elige', (t) async {
    await montar(t, const Size(1366, 800));
    ctrl().abrirRecepcionSeccion(0);
    await t.pumpAndSettle();
    final familia = motor().tutores.last;
    expect(find.widgetWithText(OutlinedButton, familia.nombreCompleto), findsNothing);
    await t.enterText(k('input-busqueda-recepcion'), textoParaBuscar(familia.nombreCompleto));
    await t.pumpAndSettle();
    await tocar(t, find.widgetWithText(OutlinedButton, familia.nombreCompleto));
    final e = c.read(controladorDoyangProvider);
    expect(e.tutorSeleccionadoId, familia.id);
    expect(e.filtroBusqueda, isEmpty);
  });

  for (final tamano in <Size>[
    const Size(360, 740),
    const Size(800, 1280),
    const Size(1280, 800),
  ]) {
    testWidgets('evaluar: avance, ir al que falta y firmar a la vista a $tamano', (t) async {
      await ctrl().cargado;
      final ex = ctrl().crearExamen(titulo: 'Hoy', fechaIso: hoyIso(), sinodal: 'S').id!;
      ctrl().organizarBloquesExamen(convocatoriaId: ex, bloques: <BloqueExamen>[
        BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
      ]);
      final ids = <String>[
        for (final a in motor().alumnosActivos.take(2))
          ctrl()
              .inscribirAExamen(
                convocatoriaId: ex,
                alumnoId: a.id,
                consentimientoTutorAceptado: true,
                excepcionAutorizada: true,
              )!
              .id,
      ];
      ctrl().asignarBloqueExamen(
          convocatoriaId: ex, bloque: 1, inscripcionIdsEnOrden: ids);
      final rubros = SeccionExamen.values;
      void nota(String id, SeccionExamen s) => ctrl().calificarSeccionExamen(
          inscripcionExamenId: id, seccion: s, calificacion: 9);
      nota(ids[0], rubros.first);
      ctrl().cambiarRolActivo(RolUsuario.instructor);
      await montar(t, tamano);
      await tocar(t, k('nav-tatami-2'));
      expect(t.takeException(), isNull);
      expect(find.text('1 de 2 calificados en ${rubros.first.descripcion}'), findsOneWidget);
      expect(k('sinodal-firmar').hitTestable(), findsOneWidget);

      // Terminado el rubro, lleva al siguiente rubro.
      nota(ids[1], rubros.first);
      await t.pumpAndSettle();
      await tocar(t, k('examen-ir-al-que-falta'));
      expect(find.text('0 de 2 calificados en ${rubros[1].descripcion}'), findsOneWidget);

      // Pantalla completa conserva el examen.
      t.state<ScrollableState>(find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      ).first).position.jumpTo(0);
      await t.pumpAndSettle();
      await tocar(t, k('examen-pantalla-completa'));
      expect(find.text('Hoy'), findsOneWidget);
      expect(k('sinodal-firmar').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);

      // Firmar con faltantes avisa y "Seguir calificando" lleva al que falta.
      nota(ids[0], rubros.first);
      await tocar(t, k('sinodal-firmar'));
      expect(k('firma-faltantes'), findsOneWidget);
      await tocar(t, find.text('Seguir calificando'));
      expect(find.textContaining('en ${rubros[1].descripcion}'), findsWidgets);
      expect(t.takeException(), isNull);
    });
  }
}
