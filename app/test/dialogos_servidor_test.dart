import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/servicios/cliente_red_doyang.dart';
import 'package:mi_doyang_app/servicios/puente_local.dart';
import 'package:mi_doyang_app/servicios/servicio_tickets_y_sync.dart';
import 'package:mi_doyang_app/theme/tema_doyang.dart';
import 'package:mi_doyang_app/widgets/dialogos_servidor.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

class _Control extends ControladorDoyang {
  final errores = <Object>[];
  String servidor = 'http://127.0.0.1:8097';
  bool? eleccion;

  @override
  Future<QrSinodal> generarQrSinodal({
    required String convocatoriaId,
    required String nombreSinodal,
  }) async {
    if (errores.isNotEmpty) throw errores.removeAt(0);
    return (
      enlace: EnlaceEntrada(
        servidor: servidor,
        codigo: 'Q1w2E3r4T5y6U7i8O9p0-_abcdEFGH',
      ),
      expiraEnIso: '2099-01-01T00:00:00Z',
      direcciones: const <String>[],
    );
  }

  @override
  Future<List<String>> permitirTablets() async {
    servidor = 'http://192.168.1.20:8097';
    return <String>[servidor];
  }

  @override
  Future<String?> conectarConServidor({
    required String direccion,
    required String correo,
    required String password,
  }) async =>
      direccion.isEmpty ? 'Escribe la dirección del servidor.' : null;

  @override
  Future<void> resolverChoque({required bool usarLosDelServidor}) async =>
      eleccion = usarLosDelServidor;
}

class _Puente implements PuenteLocal {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  late _Control control;

  Future<void> abrir(
    WidgetTester tester,
    void Function(BuildContext) alTocar, {
    bool conPuente = false,
  }) async {
    control = _Control();
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          configBackendDoyangProvider
              .overrideWithValue(const ConfigBackendDoyang(apiUrl: '')),
          puenteLocalProvider.overrideWithValue(conPuente ? _Puente() : null),
          controladorDoyangProvider.overrideWith(() => control),
        ],
        child: MaterialApp(
          theme: construirTemaDoyang(colorPrimarioHex: '#1644AD'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Consumer(
            builder: (context, ref, _) {
              ref.watch(controladorDoyangProvider);
              return TextButton(
                onPressed: () => alTocar(context),
                child: const Text('abrir'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) async {
    await tester.ensureVisible(find.byKey(Key(llave)));
    await tester.tap(find.byKey(Key(llave)));
    await tester.pumpAndSettle();
  }

  void qr(BuildContext c) =>
      mostrarQrSinodal(c, MotorDoyang.demo().convocatoriasExamen.first);

  testWidgets('QR: si falla se puede reintentar sin cerrar', (tester) async {
    await abrir(tester, qr);
    control
      ..servidor = 'http://192.168.1.20:8097'
      ..errores.add(const ErrorRedDoyang('No hay conexión.'));
    await tocar(tester, 'qr-sinodal-generar');
    expect(find.text('No hay conexión.'), findsOneWidget);
    await tocar(tester, 'qr-sinodal-generar');
    expect(find.byKey(const Key('qr-sinodal-codigo')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QR: nunca muestra uno que la tablet no pueda abrir', (tester) async {
    await abrir(tester, qr, conPuente: true);
    await tocar(tester, 'qr-sinodal-generar');
    expect(find.byKey(const Key('qr-sinodal-codigo')), findsNothing);
    expect(find.textContaining('127.0.0.1'), findsNothing);
    await tocar(tester, 'qr-sinodal-permitir');
    expect(find.byKey(const Key('qr-sinodal-codigo')), findsOneWidget);
    expect(find.textContaining('192.168.1.20'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('conexión: el error se queda a la vista y al conectar se cierra', (tester) async {
    await abrir(tester, mostrarDialogoConexion);
    await tocar(tester, 'btn-cambiar-servidor-login');
    await tester.enterText(
      find.byKey(const Key('conexion-direccion')),
      '',
    );
    await tocar(tester, 'conexion-conectar');
    expect(find.text('Escribe la dirección del servidor.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('conexion-direccion')),
      '192.168.1.20:8097',
    );
    await tocar(tester, 'conexion-conectar');
    expect(find.byType(DialogoConexion), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('datos distintos: la elección llega al controlador', (tester) async {
    await abrir(
      tester,
      (c) => mostrarDialogoChoque(
        c,
        control,
        const ChoqueDeDatos(
          identidadServidor: 'srv-1',
          estadoServidor: <String, dynamic>{},
          alumnosAqui: 1,
          alumnosServidor: 40,
        ),
      ),
    );
    expect(find.textContaining('tiene 40 alumnos'), findsOneWidget);
    await tocar(tester, 'choque-servidor');
    expect(control.eleccion, isTrue);
    expect(tester.takeException(), isNull);
  });
}
