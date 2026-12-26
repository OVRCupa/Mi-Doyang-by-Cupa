import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/servicios/cliente_red_doyang.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:mi_doyang_familia/main.dart';

String _b64(Object o) =>
    base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');

class _Servidor extends ClienteRedDoyang {
  bool sinRed = true;
  final recibidos = <EventoOutbox>[];
  final vista = jsonDecode(
    File('../app/test/datos/vista_familia.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  @override
  Future<({String academiaId, String nombre, String rol, String token})>
      vincularDispositivoConQr(
    EnlaceEntrada enlace, {
    String nombreDispositivo = '',
  }) async =>
      (
        academiaId: 'acad-leones-tkd',
        nombre: 'Laura',
        token: 'x.${_b64(<String, String>{
              'sub': 'tutor:tutor-laura',
              'rol': 'tutor',
              'academiaId': 'acad-leones-tkd',
            })}.y',
        rol: 'tutor',
      );

  @override
  Future<Map<String, dynamic>> miVista(SesionDispositivo sesion) async {
    if (sinRed) throw const ErrorRedDoyang('Sin red');
    return vista;
  }

  @override
  Future<ResultadoEnvio> enviarEventos(
    SesionDispositivo sesion,
    List<EventoOutbox> eventos,
  ) async {
    recibidos.addAll(eventos);
    return (
      aceptados: eventos.map((e) => e.id).toSet(),
      rechazados: const <RechazoEnvio>[],
    );
  }
}

void main() {
  testWidgets('La familia entra con su enlace, ve sus datos y manda la salud', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final servidor = _Servidor();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          clienteRedDoyangProvider.overrideWithValue(servidor),
          esAppFamiliaProvider.overrideWithValue(true),
          sincronizacionAutomaticaProvider.overrideWithValue(false),
        ],
        child: const MiDoyangFamiliaApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('MI DOYANG FAMILIA'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('familia-enlace-input')),
      'https://p.test/#entrada=codigo_de_prueba_123456&servidor=https%3A%2F%2Fx.test',
    );
    await tester.tap(find.byKey(const Key('familia-entrar')));
    await tester.pumpAndSettle();

    // Sin red no se enseñan los datos de ejemplo.
    expect(find.byKey(const Key('nav-padre-inicio')), findsNothing);
    servidor.sinRed = false;
    await tester.tap(find.text('Intentar otra vez'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav-padre-inicio')), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav-padre-inscripcion')));
    await tester.pumpAndSettle();
    expect(find.text('Mandar solicitud'), findsOneWidget);

    await tester.tap(find.byKey(const Key('familia-btn-salud')));
    await tester.pumpAndSettle();
    final casilla = find.byKey(const Key('familia-autoriza-salud'));
    await tester.ensureVisible(casilla);
    await tester.pumpAndSettle();
    if (!tester.widget<CheckboxListTile>(casilla).value!) {
      await tester.tap(casilla);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('familia-guardar-salud')));
    await tester.pumpAndSettle();
    expect(servidor.recibidos.single.tipoOperacion, 'ACTUALIZAR_SALUD_ALUMNO');
    expect(find.byKey(const Key('familia-aviso')), findsOneWidget);

    await tester.tap(find.byKey(const Key('familia-btn-salud')));
    await tester.pumpAndSettle();
    final retirar = find.byKey(const Key('familia-retirar-permiso'));
    await tester.ensureVisible(retirar);
    await tester.pumpAndSettle();
    await tester.tap(retirar);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn-confirmar-retirar-permiso')));
    await tester.pumpAndSettle();
    expect(servidor.recibidos.last.tipoOperacion, 'REVOCAR_CONSENTIMIENTO_SALUD');
    expect(servidor.recibidos.last.entidadId, 'tutor-laura');
    await tester.tap(find.byKey(const Key('familia-btn-salud')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('familia-retirar-permiso')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
