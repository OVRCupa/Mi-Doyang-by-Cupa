import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/estado/vista_instructor.dart';
import 'package:mi_doyang_app/servicios/cliente_red_doyang.dart';
import 'package:mi_doyang_app/servicios/servicio_tickets_y_sync.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

String _token(String rol, {String academiaId = 'acad-leones-tkd'}) {
  String parte(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${parte(<String, String>{'alg': 'HS256'})}.'
      '${parte(<String, String>{'sub': 'u-$rol', 'rol': rol, 'academiaId': academiaId})}.firma';
}

/// Lo que manda el servidor al instructor: sin dinero ni consentimientos.
Map<String, dynamic> _vista(MotorDoyang m) {
  final j = jsonDecode(jsonEncode(m.aEstadoParaServidor())) as Map<String, dynamic>;
  List<dynamic> sin(String campo, List<String> quitar) => <dynamic>[
        for (final f in j[campo] as List<dynamic>)
          Map<String, dynamic>.from(f as Map)..removeWhere((k, _) => quitar.contains(k)),
      ];
  final a = j['academia'] as Map<String, dynamic>;
  return <String, dynamic>{
    'academia': <String, dynamic>{
      for (final k in <String>['id', 'nombre', 'lema', 'telefono', 'direccion', 'colorPrimarioHex'])
        k: a[k],
    },
    'grados': sin('grados', <String>['costoExamenCentavos']),
    'tutores': sin('tutores', <String>['academiaId', 'correo', 'consentimiento']),
    'alumnos': j['alumnos'],
    'asistencias': sin('asistencias', <String>['registradaPorUsuarioId']),
    'convocatoriasExamen': j['convocatoriasExamen'],
    'inscripcionesExamen': sin('inscripcionesExamen', <String>['cargoId']),
    'historialGrados': j['historialGrados'],
    'torneos': sin('torneos', <String>['cuotaCentavos']),
    'gruposAcademia': j['gruposAcademia'],
    'cargos': <dynamic>[],
    'tickets': <dynamic>[],
  };
}

class _Servidor extends ClienteRedDoyang {
  final MotorDoyang academia;
  String rol = 'instructor';
  int subidasDeEstado = 0;
  bool rechazar = false;
  Future<void> Function()? alPedirVista;
  final List<EventoOutbox> recibidos = <EventoOutbox>[];

  _Servidor(this.academia);

  @override
  Future<String> iniciarSesionComputadora(ConfigBackendDoyang config) async => _token(rol);

  @override
  Future<Map<String, dynamic>> miVista(SesionDispositivo sesion) async {
    expect(sesion.academiaId, 'acad-leones-tkd');
    final v = _vista(academia);
    await alPedirVista?.call();
    return v;
  }

  @override
  Future<ResultadoEnvio> enviarEventos(
    SesionDispositivo sesion,
    List<EventoOutbox> eventos,
  ) async {
    if (rechazar) {
      return (
        aceptados: <String>{},
        rechazados: <RechazoEnvio>[
          for (final e in eventos) (id: e.id, codigo: 'X', motivo: 'sin permiso'),
        ],
      );
    }
    recibidos.addAll(eventos);
    return (aceptados: eventos.map((e) => e.id).toSet(), rechazados: const <RechazoEnvio>[]);
  }

  @override
  Future<PaqueteCambios> traerCambios(
    ConfigBackendDoyang config,
    String token, {
    required int desde,
    bool recepcion = true,
  }) async {
    if (rol == 'instructor') throw const ErrorRedDoyang('Acceso denegado', estado: 403);
    return (
      cambios: const <CambioRemoto>[],
      ultimaSecuencia: desde,
      hayMas: false,
      identidadServidor: 'srv-1',
      secuenciaActual: 0,
      idEnDesde: null,
    );
  }

  @override
  Future<Map<String, dynamic>?> traerEstado(
    ConfigBackendDoyang config,
    String token,
    String academiaId,
  ) async {
    if (rol == 'instructor') throw const ErrorRedDoyang('Acceso denegado', estado: 403);
    return jsonDecode(jsonEncode(academia.aEstadoParaServidor())) as Map<String, dynamic>;
  }

  @override
  Future<({String prefijo, bool apartado})> pedirPrefijoAparato(
    ConfigBackendDoyang config,
    String token, {
    required String sugerido,
    required bool yaLoUsaba,
  }) async =>
      (prefijo: sugerido, apartado: false);

  Map<String, dynamic>? estadoSubido;

  @override
  Future<List<RechazoEnvio>> subirEstado(
    ConfigBackendDoyang config,
    String token,
    MotorDoyang motor, {
    bool conEstado = true,
  }) async {
    if (conEstado) {
      subidasDeEstado++;
      estadoSubido = motor.aEstadoParaServidor();
    }
    recibidos.addAll(motor.colaOutbox.where((e) => !e.sincronizado));
    motor.marcarOutboxSincronizado();
    return const <RechazoEnvio>[];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MotorDoyang academiaReal() {
    final m = MotorDoyang.demo()
      ..actualizarAcademia(MotorDoyang.demo().academia.copyWith(nombre: 'Academia Real'))
      ..guardarGrupoAcademia(
        nombre: 'Infantil',
        diasTexto: 'L-M-V',
        horaInicio: '17:00',
        horaFin: '18:00',
        instructorId: 'personal-1',
        alumnosIds: <String>['alumno-mateo'],
      );
    m.inscribirAlumnoExamen(
      convocatoriaId: 'conv-invierno-2026',
      alumnoId: 'alumno-mateo',
      consentimientoTutorAceptado: true,
    );
    return m;
  }

  /// Conectar ya empezó una vuelta: se espera antes de pedir otra.
  Future<void> sincronizar(ProviderContainer c) async {
    while (c.read(controladorDoyangProvider).sincronizando) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    await c.read(controladorDoyangProvider.notifier).sincronizarConServidorDoyang();
  }

  Future<(ProviderContainer, _Servidor)> entrar({String rol = 'instructor'}) async {
    final servidor = _Servidor(academiaReal())..rol = rol;
    final c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        clienteRedDoyangProvider.overrideWithValue(servidor),
      ],
    );
    addTearDown(c.dispose);
    final ctrl = c.read(controladorDoyangProvider.notifier);
    final falla = await ctrl.conectarConServidor(
      direccion: 'http://192.168.1.50:8097',
      correo: 'kim@w.tkd',
      password: 'de-prueba',
    );
    expect(falla, isNull);
    await sincronizar(c);
    return (c, servidor);
  }

  EstadoAppDoyang estado(ProviderContainer c) => c.read(controladorDoyangProvider);

  void pasarLista(ProviderContainer c, EstadoAsistencia e) =>
      estado(c).motor.guardarPaseDeLista(
        fechaDiaIso: '2026-12-21',
        estadosPorAlumnoId: <String, EstadoAsistencia>{'alumno-mateo': e},
        registradaPorUsuarioId: 'inst-1',
      );

  test('Entra con correo como instructor y baja los datos reales, sin dinero', () async {
    final (c, servidor) = await entrar();
    expect(estado(c).rolDeSesion, RolUsuario.instructor);
    expect(estado(c).avisoError, isNull);
    expect(estado(c).motor.academia.nombre, 'Academia Real');
    expect(estado(c).motor.gruposAcademia.single.nombre, 'Infantil');
    expect(estado(c).motor.cargos, isEmpty);
    expect(servidor.subidasDeEstado, 0);
    // Se guarda y se vuelve a abrir.
    expect(
      () => MotorDoyang.fromJson(
        jsonDecode(jsonEncode(estado(c).motor.toJson())) as Map<String, dynamic>,
      ),
      returnsNormally,
    );
  });

  test('Su pase de lista se envía una vez y no desaparece mientras recepción lo junta', () async {
    final (c, servidor) = await entrar();
    pasarLista(c, EstadoAsistencia.falta);
    await sincronizar(c);
    await sincronizar(c);

    expect(servidor.recibidos.map((e) => e.tipoOperacion), <String>['REGISTRAR_ASISTENCIA']);
    expect(servidor.subidasDeEstado, 0);
    expect(estado(c).avisoError, isNull);
    final a = estado(c).motor.asistencias.where((a) => a.fechaDiaIso == '2026-12-21');
    expect(a.single.estado, EstadoAsistencia.falta);

    // Otra lista después de refrescar no repite el id del cambio.
    pasarLista(c, EstadoAsistencia.presente);
    await sincronizar(c);
    expect(servidor.recibidos.map((e) => e.id).toSet(), hasLength(2));
  });

  test('Lo marcado mientras llegan los datos no se pierde', () async {
    final (c, servidor) = await entrar();
    servidor.alPedirVista = () async {
      servidor.alPedirVista = null;
      pasarLista(c, EstadoAsistencia.falta);
    };
    await sincronizar(c);
    expect(estado(c).motor.colaOutbox.where((e) => !e.sincronizado), hasLength(1));
    await sincronizar(c);
    expect(servidor.recibidos, hasLength(1));
  });

  test('Si el servidor no acepta algo, lo dice', () async {
    final (c, servidor) = await entrar();
    servidor.rechazar = true;
    pasarLista(c, EstadoAsistencia.falta);
    await sincronizar(c);
    expect(estado(c).avisoError, contains('sin permiso'));
  });

  test('Al volver a entrar recepción, la copia recortada nunca reemplaza al servidor', () async {
    final (c, servidor) = await entrar();
    pasarLista(c, EstadoAsistencia.falta);
    final ctrl = c.read(controladorDoyangProvider.notifier)..cerrarSesion();
    servidor.rol = 'recepcion';
    expect(
      await ctrl.conectarConServidor(
        direccion: 'http://192.168.1.50:8097',
        correo: 'caja@w.tkd',
        password: 'de-prueba',
      ),
      isNull,
    );
    await sincronizar(c);
    expect(estado(c).rolDeSesion, RolUsuario.recepcion);
    expect(esVistaInstructor(estado(c).motor), isFalse);
    expect(estado(c).motor.cargos, isNotEmpty);
    expect(servidor.recibidos.map((e) => e.tipoOperacion), contains('REGISTRAR_ASISTENCIA'));
    expect(servidor.estadoSubido!['cargos'] as List<dynamic>, isNotEmpty);
    expect(servidor.estadoSubido!['tickets'] as List<dynamic>, isNotEmpty);
  });

  test('Con datos de otra cuenta sin enviar no los borra', () async {
    final servidor = _Servidor(academiaReal());
    final c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        clienteRedDoyangProvider.overrideWithValue(servidor),
      ],
    );
    addTearDown(c.dispose);
    final ctrl = c.read(controladorDoyangProvider.notifier);
    ctrl.guardarPuestoPersonal(nombre: 'Limpieza');
    await ctrl.conectarConServidor(
      direccion: 'http://192.168.1.50:8097',
      correo: 'kim@w.tkd',
      password: 'de-prueba',
    );
    await sincronizar(c);
    expect(estado(c).avisoError, contains('otra cuenta sin enviar'));
    expect(estado(c).motor.puestosPersonal.map((p) => p.nombre), contains('Limpieza'));
  });

  test('Una cuenta de familia no abre la app de la academia', () async {
    final servidor = _Servidor(academiaReal())..rol = 'tutor';
    final c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        clienteRedDoyangProvider.overrideWithValue(servidor),
      ],
    );
    addTearDown(c.dispose);
    final falla = await c.read(controladorDoyangProvider.notifier).conectarConServidor(
          direccion: 'http://192.168.1.50:8097',
          correo: 'laura@w.tkd',
          password: 'de-prueba',
        );
    expect(falla, contains('Mi Doyang Familia'));
    expect(c.read(conexionServidorProvider).tokenJwt ?? '', isEmpty);
  });
}
