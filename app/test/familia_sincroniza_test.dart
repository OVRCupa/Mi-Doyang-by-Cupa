import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/estado/vista_familia.dart';
import 'package:mi_doyang_app/servicios/cliente_red_doyang.dart';
import 'package:mi_doyang_app/servicios/servicio_tickets_y_sync.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

String _token(String rol) {
  String parte(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final sub = rol == 'tutor' ? 'tutor:tutor-laura' : 'u-1';
  return '${parte(<String, String>{'alg': 'HS256'})}.'
      '${parte(<String, String>{'sub': sub, 'rol': rol, 'academiaId': 'acad-leones-tkd'})}.f';
}

class _Servidor extends ClienteRedDoyang {
  String rol = 'tutor';
  int canjes = 0;
  final recibidos = <EventoOutbox>[];

  /// Lo que de verdad manda el servidor (`filtrarSnapshotPorRol`) a esa familia.
  final vista = jsonDecode(File('test/datos/vista_familia.json').readAsStringSync())
      as Map<String, dynamic>;

  @override
  Future<({String academiaId, String nombre, String rol, String token})>
      vincularDispositivoConQr(
    EnlaceEntrada enlace, {
    String nombreDispositivo = '',
  }) async {
    canjes++;
    return (
      academiaId: 'acad-leones-tkd',
      nombre: 'Laura',
      rol: rol,
      token: _token(rol),
    );
  }

  @override
  Future<Map<String, dynamic>> miVista(SesionDispositivo sesion) async => vista;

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

  @override
  Future<List<RechazoEnvio>> subirEstado(
    ConfigBackendDoyang config,
    String token,
    MotorDoyang motor, {
    bool conEstado = true,
  }) async =>
      fail('la app de la familia nunca sube el estado de la academia');
}

const _enlace = 'https://portal.test/#entrada=codigo_de_prueba_123456&servidor=https%3A%2F%2Fx.test';

void main() {
  late _Servidor servidor;

  ProviderContainer abrir({bool familia = true}) {
    servidor = _Servidor();
    final c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        clienteRedDoyangProvider.overrideWithValue(servidor),
        esAppFamiliaProvider.overrideWithValue(familia),
        iniciarEnPantallaInicioProvider.overrideWithValue(false),
        sincronizacionAutomaticaProvider.overrideWithValue(false),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  // Al entrar y al pedir algo ya arranca sola una sincronización: se espera a esa.
  Future<void> sincronizar(ProviderContainer c) async {
    while (c.read(controladorDoyangProvider).sincronizando) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await c.read(controladorDoyangProvider.notifier).sincronizarConServidorDoyang();
  }

  test('Entra con su QR, baja solo a sus hijos y sus solicitudes salen', () async {
    final c = abrir();
    final ctrl = c.read(controladorDoyangProvider.notifier);
    await ctrl.cargado;
    expect(await ctrl.conectarConQr(_enlace), isNull);
    await sincronizar(c);
    var e = c.read(controladorDoyangProvider);
    expect(e.avisoError, isNull);
    expect(e.rolDeSesion, RolUsuario.tutor);
    expect(esVistaFamilia(e.motor), isTrue);
    expect(e.motor.tutores.single.id, 'tutor-laura');
    expect(e.motor.alumnos.every((a) => a.tutorId == 'tutor-laura'), isTrue);

    final hijo = e.motor.alumnosActivos.last;
    ctrl.seleccionarHijo(hijo.id);
    final producto = e.motor.productosEquipo.firstWhere((p) => p.existencias > 0);
    final pedido = ctrl.solicitarEquipo(alumnoId: hijo.id, productoId: producto.id)!;
    expect(
      ctrl.solicitarInscripcion(
        nombre: 'Leo',
        apellidos: 'Paz',
        fechaNacimiento: '03/02/2017',
        rama: SexoRama.varonil,
        gradoId: e.motor.grados.first.id,
        patriaPotestad: true,
        aceptoAviso: true,
        consentimientoSalud: false,
        alergias: 'Nueces',
      ),
      isTrue,
    );
    await sincronizar(c);
    expect(
      servidor.recibidos.map((x) => x.tipoOperacion),
      containsAll(<String>['CREAR_PEDIDO_EQUIPO', 'SOLICITAR_INSCRIPCION']),
    );
    expect(jsonEncode(servidor.recibidos.last.payload), isNot(contains('Nueces')));
    // Recepción aún no los junta: la familia los sigue viendo.
    e = c.read(controladorDoyangProvider);
    expect(e.motor.pedidosEquipo.any((p) => p.id == pedido.id), isTrue);
    expect(e.motor.solicitudesInscripcion.single.nombre, 'Leo');
    expect(e.hijoSeleccionadoId, hijo.id);

    // Recepción recibe lo mismo y le queda por revisar.
    final recepcion = MotorDoyang.demo();
    final r = recepcion.aplicarCambiosRemotos(<CambioRemoto>[
      for (final (n, x) in servidor.recibidos.indexed)
        CambioRemoto(
          secuencia: n + 1,
          id: x.id,
          tipoOperacion: x.tipoOperacion,
          entidadId: x.entidadId,
          payload: x.payload,
          rolOrigen: 'tutor',
          usuarioOrigen: 'tutor:tutor-laura',
          creadoEnIso: x.creadoEnIso,
        ),
    ]);
    expect(r.omitidos, isEmpty);
    expect(r.avisos, hasLength(2));

    ctrl.cerrarSesion();
    expect(esVistaFamilia(c.read(controladorDoyangProvider).motor), isFalse);
  });

  test('Cada app rechaza el QR de la otra; el de familia no se gasta', () async {
    var c = abrir(familia: false);
    var ctrl = c.read(controladorDoyangProvider.notifier);
    await ctrl.cargado;
    expect(await ctrl.conectarConQr(_enlace), contains('Mi Doyang Familia'));
    expect(servidor.canjes, 0);

    c = abrir();
    servidor.rol = 'dueno';
    ctrl = c.read(controladorDoyangProvider.notifier);
    await ctrl.cargado;
    expect(await ctrl.conectarConQr(_enlace), contains('no es de una familia'));
    expect(c.read(controladorDoyangProvider).rolDeSesion, isNot(RolUsuario.dueno));
  });
}
