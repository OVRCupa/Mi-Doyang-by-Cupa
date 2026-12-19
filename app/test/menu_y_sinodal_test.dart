// Cambio del 19 dic: Recepción solo con Caja, Nómina y Exámenes; Integrantes
// con Familias y Grupos; Sinodal con un solo encabezado, cámara bajo botón y
// "Evaluar en este aparato" solo para el dueño.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_sinodal.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_app/pantallas/pantalla_sinodal.dart';
import 'package:mi_doyang_app/widgets/encabezado_movil_doyang.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  late ProviderContainer c;

  setUp(() {
    c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        sincronizacionAutomaticaProvider.overrideWithValue(false),
        iniciarEnPantallaInicioProvider.overrideWithValue(false),
      ],
    );
  });
  tearDown(() => c.dispose());

  Future<void> montar(WidgetTester tester, Size tamano) async {
    await tester.binding.setSurfaceSize(tamano);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MediaQuery(
          data: MediaQueryData(size: tamano),
          child: const MiDoyangApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder k(String llave) => find.byKey(Key(llave));

  for (final (nombre, tamano) in <(String, Size)>[
    ('celular', const Size(360, 800)),
    ('tablet', const Size(800, 1280)),
    ('PC', const Size(1366, 800)),
  ]) {
    testWidgets('Recepción solo trae Caja, Nómina y Exámenes en $nombre', (tester) async {
      await montar(tester, tamano);
      await tocar(tester, k('selector-vista-recepcion'));
      // Una sola fila: Caja, Equipo y Tienda, Nómina, Exámenes y Precios.
      for (final i in <int>[0, 3, 7, 2, 8]) {
        expect(k('nav-recepcion-$i'), findsOneWidget, reason: 'falta $i');
      }
      for (final i in <int>[1, 4, 5, 6]) {
        expect(k('nav-recepcion-$i'), findsNothing, reason: 'sobra $i');
      }
      if (tamano.width < 720) {
        // Mismo estilo que Tatami.
        expect(find.descendant(of: k('nav-recepcion-0'), matching: find.byType(ChoiceChip)),
            findsNothing);
        expect(tester.widget(k('nav-recepcion-0')), isA<ChoiceChip>());
      }
      await tocar(tester, k('nav-recepcion-3'));
      expect(c.read(controladorDoyangProvider).seccionRecepcionIndex, 3);
      await tocar(tester, k('nav-recepcion-8'));
      expect(c.read(controladorDoyangProvider).seccionRecepcionIndex, 8);
      expect(tester.takeException(), isNull);

      await tocar(tester, k('selector-vista-integrantes'));
      expect(k('nav-recepcion-1'), findsOneWidget);
      expect(k('nav-recepcion-6'), findsOneWidget);
      expect(k('nav-recepcion-0'), findsNothing);
      expect(k('nav-recepcion-2'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Sinodal: la cámara espera al botón y el dueño evalúa aquí en $nombre',
        (tester) async {
      await montar(tester, tamano);
      c.read(controladorSinodalProvider.notifier).abrir();
      await tester.pumpAndSettle();
      expect(k('sinodal-camara'), findsNothing);
      expect(k('sinodal-evaluar-aqui'), findsOneWidget);
      // Un solo encabezado, el de la app, sin rol.
      expect(find.byType(EncabezadoComunMovilDoyang), tamano.width < 600 ? findsOneWidget : findsNothing);
      expect(k('sinodal-regresar'), findsNothing);
      expect(find.text('Dueño'), findsNothing);
      expect(find.textContaining('Instructor'), findsNothing);
      await tocar(tester, k('sinodal-evaluar-aqui'));
      expect(find.text('Evaluar en este aparato'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tocar(tester, k('sinodal-volver-opciones'));
      expect(k('sinodal-evaluar-aqui'), findsOneWidget);
    });
  }

  testWidgets('Sinodal: recepción e instructor no ven "Evaluar en este aparato"',
      (tester) async {
    for (final rol in <RolUsuario>[RolUsuario.recepcion, RolUsuario.instructor]) {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const MaterialApp(home: PantallaEntrarSinodal(usarCamara: false)),
        ),
      );
      c.read(controladorDoyangProvider.notifier).entrarConRolDeSesion(rol);
      await tester.pumpAndSettle();
      expect(k('sinodal-evaluar-aqui'), findsNothing, reason: rol.name);
      expect(k('sinodal-entrar'), findsOneWidget);
    }
  });
}
