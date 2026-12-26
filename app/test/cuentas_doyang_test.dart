import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/servicios/cliente_red_doyang.dart';
import 'package:mi_doyang_app/servicios/servicio_tickets_y_sync.dart';
import 'package:mi_doyang_app/widgets/cuentas_doyang.dart';

class _Servidor extends ClienteRedDoyang {
  final lista = <CuentaAcademia>[
    const CuentaAcademia(id: 'd', nombre: 'Ana', correo: 'a@x.mx', rol: 'dueno', activo: true, propia: true),
  ];
  final cambios = <String>[];
  final enlazados = <AparatoEnlazado>[
    for (final (id, este) in const <(String, bool)>[('perdida', false), ('mio', true)])
      (
        id: id,
        rol: 'recepcion',
        titular: 'Tablet $id',
        nombre: 'Android',
        vinculadoEnIso: '2026-12-20T18:00:00.000Z',
        revocado: false,
        esEste: este,
      ),
  ];

  @override
  Future<List<AparatoEnlazado>> aparatos(ConfigBackendDoyang c, String t) async =>
      List<AparatoEnlazado>.of(enlazados);

  @override
  Future<void> desvincularAparato(ConfigBackendDoyang c, String t, String id) async =>
      enlazados.removeWhere((a) => a.id == id);

  @override
  Future<String> cambiarPasswordPropia(
    ConfigBackendDoyang c,
    String t, {
    required String actual,
    required String nueva,
  }) async {
    if (actual != 'actual') {
      throw const ErrorRedDoyang('La contraseña actual no es correcta.', estado: 400);
    }
    return 'token-propio';
  }

  @override
  Future<String> crearCodigoRecuperacion(
    ConfigBackendDoyang c,
    String t, {
    required String actual,
  }) async =>
      'ABCDE-ABCDE-ABCDE-ABCDE-ABCDE';

  @override
  Future<void> recuperarPassword(
    String apiUrl, {
    required String correo,
    required String codigo,
    required String nueva,
  }) async {
    cambios.add('recuperar/$correo/$codigo');
    if (codigo != 'BIEN') throw const ErrorRedDoyang('No coinciden.', estado: 400);
  }

  @override
  Future<List<CuentaAcademia>> cuentas(ConfigBackendDoyang c, String t) async =>
      List<CuentaAcademia>.of(lista);

  @override
  Future<void> crearCuenta(
    ConfigBackendDoyang c,
    String t, {
    required String nombre,
    required String correo,
    required String rol,
    required String password,
  }) async =>
      lista.add(
        CuentaAcademia(id: 'n', nombre: nombre, correo: correo, rol: rol, activo: true),
      );

  @override
  Future<String?> cambiarCuenta(
    ConfigBackendDoyang c,
    String t, {
    required String cuentaId,
    bool? activo,
    String? password,
  }) async {
    cambios.add('$cuentaId/$activo/${password != null}');
    return cuentaId == 'd' ? 'token-nuevo' : null;
  }
}

void main() {
  testWidgets('El dueño crea una cuenta, la desactiva y cierra sesiones (360)', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final servidor = _Servidor();
    final c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        clienteRedDoyangProvider.overrideWithValue(servidor),
        configBackendDoyangProvider.overrideWithValue(
          const ConfigBackendDoyang(apiUrl: 'https://x.test', tokenJwt: 't'),
        ),
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => mostrarCuentas(ctx),
              child: const Text('abrir'),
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
    expect(find.text('Ana'), findsOneWidget);
    expect(find.byKey(const Key('btn-activo-cuenta-d')), findsNothing);

    await tocar(find.byKey(const Key('btn-nueva-cuenta')));
    await tocar(find.byKey(const Key('btn-crear-cuenta')));
    expect(find.text('Escribe un correo válido.'), findsOneWidget);
    expect(find.text('Usa al menos 12 caracteres.'), findsOneWidget);
    await tocar(find.byKey(const Key('cuenta-rol-instructor')));
    await tester.enterText(find.byKey(const Key('input-cuenta-nombre')), 'Luis');
    await tester.enterText(find.byKey(const Key('input-cuenta-correo')), 'l@x.mx');
    await tester.enterText(
      find.byKey(const Key('input-cuenta-password')),
      'una-clave-larga',
    );
    await tocar(find.byKey(const Key('btn-crear-cuenta')));
    expect(find.text('Luis'), findsOneWidget);
    expect(servidor.lista.last.rol, 'instructor');

    await tocar(find.byKey(const Key('btn-activo-cuenta-n')));
    await tocar(find.byKey(const Key('btn-confirmar-cuenta')));
    await tocar(find.byKey(const Key('btn-cerrar-sesiones-d')));
    await tocar(find.byKey(const Key('btn-confirmar-cuenta')));
    expect(servidor.cambios, <String>['n/false/false', 'd/null/false']);
    expect(c.read(conexionServidorProvider).tokenJwt, 'token-nuevo');

    // Una tablet perdida sale sola; este aparato no se puede quitar.
    expect(find.byKey(const Key('btn-desvincular-mio')), findsNothing);
    await tocar(find.byKey(const Key('btn-desvincular-perdida')));
    expect(servidor.enlazados, hasLength(2));
    await tocar(find.byKey(const Key('btn-confirmar-cuenta')));
    expect(find.byKey(const Key('aparato-perdida')), findsNothing);
    expect(find.byKey(const Key('aparato-mio')), findsOneWidget);

    await tocar(find.byKey(const Key('btn-password-propia')));
    await tocar(find.byKey(const Key('btn-guardar-password-propia')));
    expect(find.text('Escribe tu contraseña actual.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('input-password-actual')), 'mal');
    await tester.enterText(find.byKey(const Key('input-password-nueva')), 'nueva-muy-larga');
    await tocar(find.byKey(const Key('btn-guardar-password-propia')));
    expect(find.text('La contraseña actual no es correcta.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('input-password-actual')), 'actual');
    await tocar(find.byKey(const Key('btn-guardar-password-propia')));
    expect(c.read(conexionServidorProvider).tokenJwt, 'token-propio');

    await tocar(find.byKey(const Key('btn-codigo-recuperacion')));
    await tester.enterText(find.byKey(const Key('input-password-actual')), 'actual');
    await tocar(find.byKey(const Key('btn-pedir-codigo')));
    expect(find.text('ABCDE-ABCDE-ABCDE-ABCDE-ABCDE'), findsOneWidget);
    await tocar(find.byKey(const Key('btn-codigo-guardado')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Olvidé mi contraseña pide el código y dice qué falta (360)', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final servidor = _Servidor();
    final c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        clienteRedDoyangProvider.overrideWithValue(servidor),
      ],
    );
    addTearDown(c.dispose);
    ({String correo, String password})? r;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async => r = await mostrarRecuperarPassword(
                ctx,
                direccion: 'https://x.test',
                correo: 'a@x.mx',
              ),
              child: const Text('abrir'),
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
    await tocar(find.byKey(const Key('btn-recuperar')));
    expect(find.text('Escribe el código que guardaste.'), findsOneWidget);
    expect(servidor.cambios, isEmpty);
    await tester.enterText(find.byKey(const Key('recuperar-codigo')), 'MAL');
    await tester.enterText(find.byKey(const Key('recuperar-nueva')), 'nueva-muy-larga');
    await tocar(find.byKey(const Key('btn-recuperar')));
    expect(find.text('No coinciden.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('recuperar-codigo')), 'BIEN');
    await tocar(find.byKey(const Key('btn-recuperar')));
    expect(r, (correo: 'a@x.mx', password: 'nueva-muy-larga'));
    expect(tester.takeException(), isNull);
  });
}
