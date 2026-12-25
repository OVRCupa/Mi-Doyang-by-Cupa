import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/almacen_doyang_io.dart' as disco;
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/pantallas/pantalla_principal.dart';
import 'package:mi_doyang_app/servicios/cliente_red_doyang.dart';
import 'package:mi_doyang_app/servicios/servicio_tickets_y_sync.dart';
import 'package:mi_doyang_app/theme/tema_doyang.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

const _config = ConfigBackendDoyang(
  apiUrl: 'http://192.168.1.50:8097',
  correo: 'a@b.mx',
  password: 'de-prueba',
);

/// Servidor sin red: guarda un estado y entrega cambios de tablets.
class _Servidor extends ClienteRedDoyang {
  String identidad = 'srv-1';

  /// Como un servidor de antes: no dice cuándo se quitaron los de ejemplo.
  bool sinComienzo = false;
  Map<String, dynamic>? estado;
  List<CambioRemoto> cambios = <CambioRemoto>[];
  /// Veces que se subió el estado completo.
  int subidas = 0;

  /// Envíos de cualquier tipo (con o sin estado).
  int envios = 0;
  int entradas = 0;
  int? fallarEnSubida;
  ErrorRedDoyang? rechazarEntrada;

  @override
  Future<String> iniciarSesionComputadora(ConfigBackendDoyang config) async {
    entradas++;
    final e = rechazarEntrada;
    if (e != null) throw e;
    return 'token';
  }

  @override
  Future<Map<String, dynamic>?> traerEstado(
    ConfigBackendDoyang config,
    String token,
    String academiaId,
  ) async {
    await alTraerEstado?.call();
    return estado;
  }

  Future<void> Function()? alTraerEstado;

  @override
  Future<PaqueteCambios> traerCambios(
    ConfigBackendDoyang config,
    String token, {
    required int desde,
    bool recepcion = true,
  }) async {
    final lista = cambios.where((c) => c.secuencia > desde).toList();
    return (
      cambios: lista,
      ultimaSecuencia: lista.isEmpty ? desde : lista.last.secuencia,
      hayMas: false,
      identidadServidor: sinComienzo || estado?['empezadoEnIsoOpcional'] == null
          ? identidad
          : '$identidad#${estado!['empezadoEnIsoOpcional']}',
      secuenciaActual: cambios.isEmpty ? 0 : cambios.last.secuencia,
      idEnDesde: cambios.where((c) => c.secuencia == desde).firstOrNull?.id,
    );
  }

  @override
  Future<List<RechazoEnvio>> subirEstado(
    ConfigBackendDoyang config,
    String token,
    MotorDoyang motor, {
    bool conEstado = true,
  }) async {
    envios++;
    if (envios == fallarEnSubida) throw const ErrorRedDoyang('Sin red');
    if (conEstado) {
      subidas++;
      estado = jsonDecode(jsonEncode(motor.aEstadoParaServidor()))
          as Map<String, dynamic>;
    }
    motor.marcarOutboxSincronizado();
    return const <RechazoEnvio>[];
  }

  /// Prefijos ya repartidos, como el servidor.
  final Set<String> prefijos = <String>{};
  final List<({String sugerido, bool yaLoUsaba})> pedidosPrefijo =
      <({String sugerido, bool yaLoUsaba})>[];

  @override
  Future<({String prefijo, bool apartado})> pedirPrefijoAparato(
    ConfigBackendDoyang config,
    String token, {
    required String sugerido,
    required bool yaLoUsaba,
  }) async {
    pedidosPrefijo.add((sugerido: sugerido, yaLoUsaba: yaLoUsaba));
    final base = sugerido.replaceAll(RegExp(r'\d+$'), '');
    var p = sugerido;
    for (var n = 2; prefijos.contains(p); n++) {
      p = '$base$n';
    }
    prefijos.add(p);
    return (prefijo: p, apartado: false);
  }
}

/// Un servidor 1.1.0: no reparte prefijos.
class _ServidorSinPrefijos extends _Servidor {
  @override
  Future<({String prefijo, bool apartado})> pedirPrefijoAparato(
    ConfigBackendDoyang config,
    String token, {
    required String sugerido,
    required bool yaLoUsaba,
  }) async =>
      throw const ErrorRedDoyang('Ruta no encontrada.', estado: 404);
}

class _AlmacenQueNoGuarda extends AlmacenMemoriaDoyang {
  bool lleno = false;

  @override
  Future<void> guardar(Map<String, dynamic> datos) async {
    if (lleno) throw const FileSystemException('disco lleno');
    await super.guardar(datos);
  }
}

/// El sistema no deja abrir el archivo las primeras [fallas] veces.
class _AlmacenOcupado extends AlmacenMemoriaDoyang {
  int fallas;
  _AlmacenOcupado(this.fallas);

  @override
  Future<Map<String, dynamic>?> leer() async {
    if (fallas-- > 0) throw const FileSystemException('EBUSY');
    return super.leer();
  }
}

class _AlmacenSinCopia extends AlmacenMemoriaDoyang {
  @override
  Future<void> apartarCopia() async => throw const FileSystemException('EPERM');
}

class _AlmacenSinEspacio extends AlmacenMemoriaDoyang {
  int fallas;
  _AlmacenSinEspacio(this.fallas);

  @override
  Future<void> guardar(Map<String, dynamic> d) async {
    if (fallas-- > 0) throw const FileSystemException('ENOSPC');
    await super.guardar(d);
  }
}

class _AlmacenDanado extends AlmacenMemoriaDoyang {
  @override
  Future<Map<String, dynamic>?> leer() async =>
      throw const ArchivoDanadoException();
}

MotorDoyang _conGasto(String concepto) => MotorDoyang.demo()
  ..registrarGasto(
    concepto: concepto,
    categoria: CategoriaGasto.values.first,
    montoCentavos: 1000,
    fechaIso: '2026-12-01',
  );

Map<String, dynamic> _json(MotorDoyang m) =>
    jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>;

void main() {
  late _Servidor servidor;

  ProviderContainer abrir({
    AlmacenMemoriaDoyang? almacen,
    ConfigBackendDoyang config = _config,
    String Function(MotorDoyang)? prefijoSugerido,
  }) {
    final c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(almacen ?? AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        puenteLocalProvider.overrideWithValue(null),
        configBackendDoyangProvider.overrideWithValue(config),
        clienteRedDoyangProvider.overrideWithValue(servidor),
        // Las pruebas corren como Android: por defecto, como la computadora.
        prefijoSugeridoProvider.overrideWithValue(
          prefijoSugerido ?? (m) => m.academia.prefijoCaja,
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  ControladorDoyang ctrl(ProviderContainer c) =>
      c.read(controladorDoyangProvider.notifier);
  EstadoAppDoyang estado(ProviderContainer c) => c.read(controladorDoyangProvider);

  setUp(() => servidor = _Servidor());

  group('Varios aparatos de recepción', () {
    CambioRemoto comoCambio(EventoOutbox e, int secuencia) =>
        CambioRemoto.fromJson(<String, dynamic>{
          'secuencia': secuencia,
          'id': e.id,
          'tipoOperacion': e.tipoOperacion,
          'entidadId': e.entidadId,
          'payload': jsonDecode(jsonEncode(e.payload)),
          'rolOrigen': 'recepcion',
          'usuarioOrigen': 'recepcion-1',
          'creadoEnIso': e.creadoEnIso,
        });

    test(
      'la computadora de siempre conserva su prefijo y lo pide una sola vez',
      () async {
        final local = MotorDoyang.demo()..ligarAServidor('srv-1');
        local.registrarCobro(
          tutorId: 'tutor-laura',
          abonosPorCargoId: <String, int>{'cargo-mens-sofia-2026-11': 10000},
          metodoPago: MetodoPago.efectivo,
          emitidoEnIso: '2026-12-15T17:30:00Z',
        );
        final caja = local.prefijoAparato;
        final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(local));
        await ctrl(c).sincronizarConServidorDoyang();
        await ctrl(c).sincronizarConServidorDoyang();
        expect(servidor.pedidosPrefijo, hasLength(1));
        expect(servidor.pedidosPrefijo.single.sugerido, caja);
        expect(servidor.pedidosPrefijo.single.yaLoUsaba, isTrue);
        expect(estado(c).motor.prefijoAparatoOpcional, caja);
      },
    );

    test(
      'una tablet nueva trae los datos y recibe su propio prefijo',
      () async {
        servidor
          ..estado = _conGasto('Gasto real').aEstadoParaServidor()
          ..prefijos.add('CAJA1');
        final c = abrir(prefijoSugerido: (_) => 'TAB1');
        await ctrl(c).sincronizarConServidorDoyang();
        expect(estado(c).motor.gastos.last.concepto, 'Gasto real');
        expect(estado(c).motor.prefijoAparato, 'TAB1');
        expect(servidor.pedidosPrefijo.single.yaLoUsaba, isFalse);
        final ticket = ctrl(c).state.motor.registrarCobro(
          tutorId: 'tutor-laura',
          abonosPorCargoId: <String, int>{'cargo-mens-sofia-2026-11': 10000},
          metodoPago: MetodoPago.efectivo,
          emitidoEnIso: '2026-12-15T17:30:00Z',
        );
        expect(ticket.folio, startsWith('TAB1-'));
      },
    );

    test(
      'lo cobrado en otra caja llega y, si se pagó de más, se avisa',
      () async {
        const cargo = 'cargo-mens-sofia-2026-11';
        final otra = MotorDoyang.fromJson(
          jsonDecode(jsonEncode(MotorDoyang.demo().aEstadoParaServidor()))
              as Map<String, dynamic>,
        )..asignarPrefijoAparato('TAB1');
        final saldo = otra.cargos
            .firstWhere((x) => x.id == cargo)
            .saldoCentavos;
        otra.registrarCobro(
          tutorId: 'tutor-laura',
          abonosPorCargoId: <String, int>{cargo: saldo},
          metodoPago: MetodoPago.efectivo,
          emitidoEnIso: '2026-12-15T17:00:00Z',
        );
        servidor.cambios = <CambioRemoto>[
          for (final (i, e) in otra.colaOutbox.indexed) comoCambio(e, i + 1),
        ];
        final local = MotorDoyang.demo()..ligarAServidor('srv-1');
        local.registrarCobro(
          tutorId: 'tutor-laura',
          abonosPorCargoId: <String, int>{cargo: saldo},
          metodoPago: MetodoPago.efectivo,
          emitidoEnIso: '2026-12-15T17:30:00Z',
        );
        final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(local));
        await ctrl(c).sincronizarConServidorDoyang(silencioso: true);
        final motor = estado(c).motor;
        expect(
          motor.tickets.where((t) => t.folio.startsWith('TAB1-')),
          hasLength(1),
        );
        expect(estado(c).avisoError, contains('de más'));
        // El estado que queda en el servidor ya trae los dos cobros.
        final folios = (servidor.estado!['tickets'] as List).map(
          (t) => t['folio'],
        );
        expect(folios.where((f) => '$f'.startsWith('TAB1-')), hasLength(1));
      },
    );

    test(
      'con un servidor de antes (sin prefijos) sigue sincronizando',
      () async {
        final viejo = _ServidorSinPrefijos();
        servidor = viejo;
        final local = MotorDoyang.demo()..ligarAServidor('srv-1');
        local.registrarGasto(
          concepto: 'Agua',
          categoria: CategoriaGasto.values.first,
          montoCentavos: 1000,
          fechaIso: '2026-12-01',
        );
        final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(local));
        await ctrl(c).sincronizarConServidorDoyang();
        expect(estado(c).avisoError, isNull);
        expect(viejo.subidas, 1);
        expect(estado(c).motor.prefijoAparatoOpcional, isNull);
      },
    );
  });

  group('Empezar sin datos de ejemplo con servidor', () {
    test('lo de ejemplo no regresa, y otro aparato tiene que elegir', () async {
      final pc = abrir();
      final tablet = abrir(prefijoSugerido: (_) => 'TAB1');
      ctrl(pc).generarMensualidadesFamiliaSeleccionada(periodo: '2026-12');
      await ctrl(pc).sincronizarConServidorDoyang();
      await ctrl(tablet).sincronizarConServidorDoyang();
      final alumno = estado(tablet).motor.alumnos.first;
      servidor.cambios = <CambioRemoto>[
        CambioRemoto(
          secuencia: 1,
          id: 'outbox-TAB1-900',
          tipoOperacion: 'REGISTRAR_ALUMNO',
          entidadId: alumno.id,
          payload: alumno.toJson(),
          rolOrigen: 'dueno',
          usuarioOrigen: 'x',
          creadoEnIso: DateTime.now()
              .toUtc()
              .subtract(const Duration(minutes: 1))
              .toIso8601String(),
        ),
      ];
      expect(await ctrl(pc).empezarSinDatosDeEjemplo('Real'), isNull);
      for (var i = 0; i < 3; i++) {
        await ctrl(pc).sincronizarConServidorDoyang();
        expect(estado(pc).choqueDeDatos, isNull);
        expect(estado(pc).motor.alumnos, isEmpty);
      }
      expect(servidor.estado!['alumnos'], isEmpty);
      // La tablet ya no sube los de ejemplo: pregunta.
      final subidas = servidor.subidas;
      await ctrl(tablet).sincronizarConServidorDoyang(silencioso: true);
      expect(estado(tablet).choqueDeDatos, isNotNull);
      expect(servidor.subidas, subidas);
    });

    CambioRemoto alta(Alumno a, int n) => CambioRemoto(
          secuencia: n,
          id: 'outbox-TAB1-9$n',
          tipoOperacion: 'REGISTRAR_ALUMNO',
          entidadId: a.id,
          payload: a.toJson(),
          rolOrigen: 'dueno',
          usuarioOrigen: 'x',
          creadoEnIso: '2026-12-15T10:00:00Z',
        );

    test('un servidor sin actualizar no hace perder lo que llega después', () async {
      servidor.sinComienzo = true;
      final pc = abrir();
      ctrl(pc).generarMensualidadesFamiliaSeleccionada(periodo: '2026-12');
      await ctrl(pc).sincronizarConServidorDoyang();
      final alumno = estado(pc).motor.alumnos.first;
      servidor.cambios = <CambioRemoto>[alta(alumno, 1)];
      await ctrl(pc).empezarSinDatosDeEjemplo('Real');
      await ctrl(pc).sincronizarConServidorDoyang();
      expect(estado(pc).motor.alumnos, isEmpty);
      servidor.cambios = <CambioRemoto>[...servidor.cambios, alta(alumno, 2)];
      await ctrl(pc).sincronizarConServidorDoyang();
      expect(estado(pc).motor.alumnos, hasLength(1));
    });

    test('generar el QR justo después de empezar no regresa lo de ejemplo', () async {
      final pc = abrir();
      ctrl(pc).generarMensualidadesFamiliaSeleccionada(periodo: '2026-12');
      await ctrl(pc).sincronizarConServidorDoyang();
      servidor.cambios = <CambioRemoto>[alta(estado(pc).motor.alumnos.first, 1)];
      await ctrl(pc).empezarSinDatosDeEjemplo('Real');
      final examen = ctrl(pc)
          .crearExamen(titulo: 'Examen', fechaIso: hoyIso(), sinodal: 'Park')
          .id!;
      try {
        await ctrl(pc).generarQrSinodal(convocatoriaId: examen, nombreSinodal: 'Park');
      } on Object {
        // El servidor de mentira no da QR; importa lo que subió antes.
      }
      expect(servidor.estado!['alumnos'], isEmpty);
      await ctrl(pc).sincronizarConServidorDoyang();
      expect(estado(pc).motor.alumnos, isEmpty);
    });

    test('si falla el disco no dice que quedó listo', () async {
      final almacen = _AlmacenQueNoGuarda();
      final c = abrir(almacen: almacen);
      await ctrl(c).cargado;
      almacen.lleno = true;
      await ctrl(c).empezarSinDatosDeEjemplo('Real');
      expect(estado(c).avisoError, contains('No se pudo guardar'));
      expect(estado(c).avisoExito, isNull);
      almacen.lleno = false;
      c.dispose();
    });
  });

  group('Sincronizar sin perder datos', () {
    test('una computadora recién instalada trae los datos, no los borra', () async {
      servidor.estado = _conGasto('Gasto real').aEstadoParaServidor();
      final c = abrir();
      await ctrl(c).sincronizarConServidorDoyang();
      expect(estado(c).motor.gastos.last.concepto, 'Gasto real');
      expect(
        (servidor.estado!['gastos'] as List).last['concepto'],
        'Gasto real',
      );
      expect(estado(c).motor.identidadServidorOpcional, 'srv-1');
    });

    test('abre lo guardado antes de subir: nunca sube los datos de ejemplo', () async {
      final almacen = AlmacenMemoriaDoyang()..datos = _json(_conGasto('Guardado'));
      final c = abrir(almacen: almacen);
      await ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      expect((servidor.estado!['gastos'] as List).last['concepto'], 'Guardado');
    });

    test('con datos distintos en los dos lados no sube nada hasta elegir', () async {
      servidor.estado = _conGasto('Del servidor').aEstadoParaServidor();
      final almacen = AlmacenMemoriaDoyang()
        ..datos = _json(MotorDoyang.demo()
          ..registrarAsistencia(
            alumnoId: 'alumno-mateo',
            fechaDiaIso: '2026-12-10',
            metodo: MetodoAsistencia.qr,
          ));
      final c = abrir(almacen: almacen);
      await ctrl(c).sincronizarConServidorDoyang();
      expect(servidor.subidas, 0);
      expect(estado(c).choqueDeDatos, isNotNull);

      await ctrl(c).resolverChoque(usarLosDelServidor: true);
      expect(estado(c).choqueDeDatos, isNull);
      expect(estado(c).motor.gastos.last.concepto, 'Del servidor');
      expect(almacen.copias, hasLength(1), reason: 'Lo de aquí queda en una copia.');
    });

    test('mismos ids con contenido distinto no cuentan como los mismos datos', () async {
      // Los ids son consecutivos: dos computadoras distintas usan los mismos.
      for (final campo in <String>['gastos', 'academia']) {
        servidor = _Servidor()..estado = _conGasto('Del servidor').aEstadoParaServidor();
        final local = _json(_conGasto('De aquí'));
        if (campo == 'academia') {
          local['gastos'] = servidor.estado!['gastos'];
          (local['academia'] as Map)['nombre'] = 'Otra academia';
        }
        expect(
          (local['gastos'] as List).last['id'],
          (servidor.estado!['gastos'] as List).last['id'],
        );
        final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = local);
        await ctrl(c).sincronizarConServidorDoyang();
        expect(estado(c).choqueDeDatos, isNotNull, reason: campo);
        expect(servidor.subidas, 0, reason: campo);
      }
    });

    test('si aquí está todo lo del servidor y algo más, sube sin preguntar', () async {
      final motor = _conGasto('Igual');
      servidor.estado = jsonDecode(jsonEncode(motor.aEstadoParaServidor())) as Map<String, dynamic>;
      motor.registrarAsistencia(
        alumnoId: 'alumno-mateo',
        fechaDiaIso: '2026-12-10',
        metodo: MetodoAsistencia.qr,
      );
      // La asistencia suma una clase al alumno; eso ya es un dato distinto.
      servidor.estado!['alumnos'] = _json(motor)['alumnos'];
      final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(motor));
      await ctrl(c).sincronizarConServidorDoyang();
      expect(estado(c).choqueDeDatos, isNull);
      expect(servidor.subidas, 1);
    });

    test('al quedarse con los de aquí no se aplican cambios viejos del servidor', () async {
      servidor
        ..estado = _conGasto('Del servidor').aEstadoParaServidor()
        ..cambios = <CambioRemoto>[
          CambioRemoto.fromJson(<String, dynamic>{
            'secuencia': 7,
            'id': 'asis-vieja',
            'tipoOperacion': 'REGISTRAR_ASISTENCIA',
            'entidadId': 'alumno-mateo',
            'payload': <String, dynamic>{
              'alumnoId': 'alumno-mateo',
              'fechaDiaIso': '2026-12-11',
              'metodo': 'qr',
            },
          }),
        ];
      final local = _conGasto('De aquí');
      final antes = local.asistencias.length;
      final almacen = AlmacenMemoriaDoyang()..datos = _json(local);
      final c = abrir(almacen: almacen);
      await ctrl(c).sincronizarConServidorDoyang();
      await ctrl(c).resolverChoque(usarLosDelServidor: false);
      expect(estado(c).motor.asistencias, hasLength(antes));
      expect(estado(c).motor.ultimaSecuenciaCambiosRemotos, 7);
      expect((servidor.estado!['gastos'] as List).last['concepto'], 'De aquí');
      expect((almacen.copias.single['gastos'] as List).last['concepto'], 'Del servidor');
    });

    test('si el archivo está ocupado un momento, lo vuelve a intentar', () async {
      final c = abrir(almacen: _AlmacenOcupado(2)..datos = _json(_conGasto('Guardado')));
      await ctrl(c).cargado;
      expect(estado(c).motor.gastos.last.concepto, 'Guardado');
    });

    test('lo registrado antes de terminar de abrir no pisa lo guardado', () async {
      final almacen = _AlmacenOcupado(1)..datos = _json(_conGasto('Guardado'));
      final c = abrir(almacen: almacen);
      ctrl(c).registrarNuevoGasto(
        concepto: 'Muy pronto',
        categoria: CategoriaGasto.values.first,
        montoCentavos: 100,
      );
      await ctrl(c).cargado;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((almacen.datos!['gastos'] as List).last['concepto'], 'Guardado');
      expect(estado(c).motor.gastos.last.concepto, 'Guardado');
      expect(estado(c).avisoError, contains('vuelve a registrarlo'));
    });

    test('mientras se elige, el servidor puede cambiar: se usa lo último', () async {
      servidor.estado = _conGasto('S').aEstadoParaServidor();
      final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(_conGasto('A')));
      await ctrl(c).sincronizarConServidorDoyang();
      expect(estado(c).choqueDeDatos, isNotNull);
      servidor.estado = _conGasto('S, lo último').aEstadoParaServidor();
      await ctrl(c).resolverChoque(usarLosDelServidor: true);
      expect(estado(c).motor.gastos.last.concepto, 'S, lo último');

      // Si no se pudo, la pregunta se puede volver a hacer.
      final d = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(_conGasto('D')));
      await ctrl(d).sincronizarConServidorDoyang();
      servidor.rechazarEntrada = const ErrorRedDoyang('Sin red');
      await ctrl(d).resolverChoque(usarLosDelServidor: false);
      expect(estado(d).choqueDeDatos, isNull);
      expect(estado(d).avisoError, contains('Elegir datos'));
      servidor.rechazarEntrada = null;
      await ctrl(d).sincronizarConServidorDoyang();
      expect(estado(d).choqueDeDatos, isNotNull);
    });

    test('si el servidor volvió de un respaldo, lo nuevo de las tablets llega', () async {
      final motor = _conGasto('x')..ligarAServidor('srv-1', desde: 50);
      servidor
        ..estado = (_conGasto('x')..ligarAServidor('srv-1', desde: 20)).aEstadoParaServidor()
        ..cambios = <CambioRemoto>[
          CambioRemoto.fromJson(<String, dynamic>{
            'secuencia': 21,
            'id': 'asis-nueva',
            'tipoOperacion': 'REGISTRAR_ASISTENCIA',
            'entidadId': 'alumno-mateo',
            'payload': <String, dynamic>{
              'alumnoId': 'alumno-mateo',
              'fechaDiaIso': '2026-12-11',
              'metodo': 'qr',
            },
          }),
        ];
      final antes = motor.asistencias.length;
      final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(motor));
      await ctrl(c).sincronizarConServidorDoyang();
      expect(estado(c).motor.asistencias, hasLength(antes + 1));
      expect(estado(c).motor.ultimaSecuenciaCambiosRemotos, 21);
    });

    test('si el servidor restaurado ya rebasó la cuenta, tampoco se pierde nada', () async {
      CambioRemoto asistencia(int n, String dia) => CambioRemoto.fromJson(<String, dynamic>{
            'secuencia': n,
            'id': 'a-$dia',
            'tipoOperacion': 'REGISTRAR_ASISTENCIA',
            'entidadId': 'alumno-mateo',
            'payload': <String, dynamic>{
              'alumnoId': 'alumno-mateo',
              'fechaDiaIso': dia,
              'metodo': 'qr',
            },
          });
      final motor = _conGasto('x')
        ..ligarAServidor('srv-1', desde: 1)
        ..aplicarCambiosRemotos(<CambioRemoto>[
          asistencia(2, '2026-12-02'),
          asistencia(3, '2026-12-03'),
        ]);
      servidor
        ..estado = (_conGasto('x')..ligarAServidor('srv-1', desde: 1)).aEstadoParaServidor()
        ..cambios = <CambioRemoto>[
          asistencia(2, '2026-12-02'),
          asistencia(3, '2026-12-08'),
          asistencia(4, '2026-12-09'),
        ];
      final antes = motor.asistencias.length;
      final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(motor));
      await ctrl(c).sincronizarConServidorDoyang();
      expect(estado(c).motor.asistencias, hasLength(antes + 2));
      expect(estado(c).avisoExito, contains('2 cambios'));
      expect(estado(c).motor.ultimaSecuenciaCambiosRemotos, 4);
    });

    test('contestar con otra vuelta en curso no deja la sincronización detenida', () async {
      servidor.estado = _conGasto('S').aEstadoParaServidor();
      final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(_conGasto('A')));
      await ctrl(c).cargado;
      servidor.alTraerEstado = () => Future<void>.delayed(const Duration(milliseconds: 20));
      final automatica = ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      final manual = ctrl(c).sincronizarConServidorDoyang();
      while (estado(c).choqueDeDatos == null) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await ctrl(c).resolverChoque(usarLosDelServidor: true);
      await Future.wait(<Future<void>>[automatica, manual]);
      expect(estado(c).choqueDeDatos, isNull);
      expect(estado(c).sincronizando, isFalse);
      expect(estado(c).motor.gastos.last.concepto, 'S');
    });

    test('lo registrado mientras la respuesta espera su turno no se descarta', () async {
      servidor.estado = _conGasto('S').aEstadoParaServidor();
      final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(_conGasto('A')));
      await ctrl(c).cargado;
      servidor.alTraerEstado = () => Future<void>.delayed(const Duration(milliseconds: 20));
      final automatica = ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      final manual = ctrl(c).sincronizarConServidorDoyang();
      while (estado(c).choqueDeDatos == null) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      final respuesta = ctrl(c).resolverChoque(usarLosDelServidor: true);
      ctrl(c).registrarNuevoGasto(
        concepto: 'En la espera',
        categoria: CategoriaGasto.values.first,
        montoCentavos: 100,
      );
      await Future.wait(<Future<void>>[respuesta, automatica, manual]);
      expect(estado(c).motor.gastos.last.concepto, 'En la espera');
      expect(estado(c).avisoError, contains('Se registró algo'));
      expect(estado(c).faltaElegirDatos, isTrue);
    });

    test('con los de aquí no entra lo ajeno aunque las dos cuentas coincidan', () async {
      servidor
        ..estado = _conGasto('S').aEstadoParaServidor()
        ..cambios = <CambioRemoto>[
          CambioRemoto.fromJson(<String, dynamic>{
            'secuencia': 1,
            'id': 'ajeno',
            'tipoOperacion': 'REGISTRAR_ASISTENCIA',
            'entidadId': 'alumno-mateo',
            'payload': <String, dynamic>{
              'alumnoId': 'alumno-mateo',
              'fechaDiaIso': '2026-12-11',
              'metodo': 'qr',
            },
          }),
        ];
      final motor = _conGasto('A')..ligarAServidor('srv-viejo', desde: 1);
      motor.ultimoCambioRemotoIdOpcional = 'del-viejo';
      final antes = motor.asistencias.length;
      final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(motor));
      await ctrl(c).sincronizarConServidorDoyang();
      await ctrl(c).resolverChoque(usarLosDelServidor: false);
      await ctrl(c).sincronizarConServidorDoyang();
      expect(estado(c).motor.asistencias, hasLength(antes));
    });

    test('lo registrado mientras llegan los datos del servidor no se descarta', () async {
      servidor.estado = _conGasto('S').aEstadoParaServidor();
      final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(_conGasto('A')));
      await ctrl(c).sincronizarConServidorDoyang();
      servidor.alTraerEstado = () async => ctrl(c).registrarNuevoGasto(
            concepto: 'Mientras tanto',
            categoria: CategoriaGasto.values.first,
            montoCentavos: 100,
          );
      await ctrl(c).resolverChoque(usarLosDelServidor: true);
      expect(estado(c).motor.gastos.last.concepto, 'Mientras tanto');
      expect(estado(c).avisoError, contains('Se registró algo'));
      expect(estado(c).faltaElegirDatos, isTrue);
      expect(estado(c).sincronizando, isFalse);
      // La siguiente vez sí.
      servidor.alTraerEstado = null;
      await ctrl(c).sincronizarConServidorDoyang();
      await ctrl(c).resolverChoque(usarLosDelServidor: true);
      expect(estado(c).motor.gastos.last.concepto, 'S');
      expect(estado(c).faltaElegirDatos, isFalse);
    });

    test('si la sincronización recupera la lectura, no pide repetir nada', () async {
      final almacen = _AlmacenOcupado(3)..datos = _json(_conGasto('Guardado'));
      final c = abrir(almacen: almacen);
      await ctrl(c).cargado;
      expect(estado(c).avisoError, contains('No se pudo abrir'));
      await ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      expect(estado(c).motor.gastos.last.concepto, 'Guardado');
      expect(estado(c).avisoError, isNull);
    });

    test('lo guardado que no es una academia no se pisa si no se pudo apartar', () async {
      final almacen = _AlmacenSinCopia()..datos = <String, dynamic>{'otra': 'cosa'};
      final c = abrir(almacen: almacen);
      await ctrl(c).cargado;
      ctrl(c).registrarNuevoGasto(
        concepto: 'N',
        categoria: CategoriaGasto.values.first,
        montoCentavos: 100,
      );
      await ctrl(c).sincronizarConServidorDoyang();
      expect(almacen.datos, <String, dynamic>{'otra': 'cosa'});
      expect(servidor.subidas, 0);
      expect(estado(c).avisoError, contains('No se pudo abrir'));
    });

    testWidgets('el aviso de que no se pudo guardar se quita al guardar', (tester) async {
      final almacen = _AlmacenSinEspacio(1);
      final c = abrir(almacen: almacen);
      await tester.pump();
      ctrl(c).registrarNuevoGasto(
        concepto: 'N',
        categoria: CategoriaGasto.values.first,
        montoCentavos: 100,
      );
      await tester.pump(const Duration(milliseconds: 10));
      expect(estado(c).avisoError, contains('No se pudo guardar'));
      await tester.pump(const Duration(seconds: 11));
      expect((almacen.datos!['gastos'] as List).last['concepto'], 'N');
      expect(estado(c).avisoError, isNull);
    });

    testWidgets('la pregunta de datos distintos sale también en Inicio', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1366, 840));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      servidor.estado = _conGasto('S').aEstadoParaServidor();
      final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(_conGasto('A')));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: construirTemaDoyang(colorPrimarioHex: '#1644AD'),
            home: const PantallaPrincipalDoyang(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(estado(c).mostrarInicio, isTrue);
      await ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('choque-servidor')), findsOneWidget);
    });

    test('si no se puede leer lo guardado, no lo pisa ni sube los de ejemplo', () async {
      final almacen = _AlmacenOcupado(1 << 30)..datos = _json(_conGasto('Guardado'));
      final c = abrir(almacen: almacen);
      await ctrl(c).cargado;
      expect(estado(c).avisoError, contains('vuelve a abrirla'));
      void gasto() => ctrl(c).registrarNuevoGasto(
            concepto: 'Encima',
            categoria: CategoriaGasto.values.first,
            montoCentavos: 100,
          );
      gasto();
      await ctrl(c).sincronizarConServidorDoyang();
      expect((almacen.datos!['gastos'] as List).last['concepto'], 'Guardado');
      expect(servidor.subidas, 0);

      // En cuanto se deja leer, regresan los datos de verdad.
      almacen.fallas = 0;
      gasto();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(estado(c).motor.gastos.last.concepto, 'Guardado');
      expect(estado(c).avisoError, contains('vuelve a registrarlo'));
      expect((almacen.datos!['gastos'] as List).last['concepto'], 'Guardado');
    });

    test('cancelar el cobro de un examen avisa que la cinta se conserva', () async {
      final c = abrir();
      await ctrl(c).cargado;
      final motor = estado(c).motor;
      final conv = motor.convocatoriasExamen.first.id;
      final i = motor.inscribirAlumnoExamen(
        convocatoriaId: conv,
        alumnoId: 'alumno-mateo',
        consentimientoTutorAceptado: true,
        excepcionAutorizada: true,
        motivoExcepcionOpcional: 'x',
      );
      motor.asignarBloqueExamen(convocatoriaId: conv, bloque: 1, inscripcionIdsEnOrden: <String>[i.id]);
      for (final s in SeccionExamen.values) {
        motor.calificarSeccionExamen(
          inscripcionExamenId: i.id,
          seccion: s,
          calificacion: 9,
          evaluadoEnIso: '2026-12-14T18:00:00Z',
        );
      }
      final cargo = motor.cargos.firstWhere((x) => x.id == i.cargoId);
      final ticket = motor.registrarCobro(
        tutorId: cargo.tutorId,
        abonosPorCargoId: <String, int>{cargo.id: cargo.saldoCentavos},
        metodoPago: MetodoPago.efectivo,
      );
      motor.firmarBloqueExamen(
        convocatoriaId: conv,
        bloque: 1,
        firmadoPor: 'Park',
        firmadoEnIso: '2026-12-14T18:00:00Z',
      );
      expect(ctrl(c).cancelarTicketConReverso(ticketId: ticket.id, motivo: 'error'), isTrue);
      expect(estado(c).avisoExito, contains('conserva su cinta'));
    });

    test('un examen no se puede mover a una fecha que ya pasó', () async {
      final c = abrir();
      await ctrl(c).cargado;
      final conv = estado(c).motor.convocatoriasExamen.first;
      expect(
        ctrl(c).cambiarDatosExamen(
          convocatoriaId: conv.id,
          titulo: conv.titulo,
          fechaIso: '2020-01-01',
          sinodal: conv.sinodal,
        ),
        contains('ya pasó'),
      );
      // Al día siguiente todavía se puede corregir el nombre.
      final ayer = DateTime.now()
          .subtract(const Duration(days: 1))
          .toIso8601String()
          .substring(0, 10);
      estado(c).motor.convocatoriasExamen[0] = conv.copyWith(fechaIso: ayer);
      expect(
        ctrl(c).cambiarDatosExamen(
          convocatoriaId: conv.id,
          titulo: conv.titulo,
          fechaIso: ayer,
          sinodal: 'Mtra. Kim',
        ),
        isNull,
      );
    });

    test('al decidir después, la vuelta automática no insiste', () async {
      servidor.estado = _conGasto('Del servidor').aEstadoParaServidor();
      final c = abrir(
        almacen: AlmacenMemoriaDoyang()..datos = _json(_conGasto('De aquí')
          ..registrarAsistencia(
            alumnoId: 'alumno-mateo',
            fechaDiaIso: '2026-12-10',
            metodo: MetodoAsistencia.qr,
          )),
      );
      // Mismo id de gasto en los dos lados no basta: aquí hay algo más.
      servidor.estado!['gastos'] = <Map<String, dynamic>>[
        <String, dynamic>{
          ...(servidor.estado!['gastos'] as List).last as Map<String, dynamic>,
          'id': 'gasto-solo-del-servidor',
        },
      ];
      await ctrl(c).sincronizarConServidorDoyang();
      ctrl(c).posponerChoque();
      await ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      expect(estado(c).choqueDeDatos, isNull);
      expect(servidor.subidas, 0);
    });

    test('si ya es el servidor de siempre, sube sin preguntar', () async {
      servidor.estado = _conGasto('Viejo').aEstadoParaServidor();
      final local = MotorDoyang.demo()..ligarAServidor('srv-1');
      final c = abrir(almacen: AlmacenMemoriaDoyang()..datos = _json(local));
      await ctrl(c).sincronizarConServidorDoyang();
      expect(servidor.subidas, 1);
      expect(estado(c).choqueDeDatos, isNull);
    });

    test('el aviso de lo que llegó no se pierde si falla la segunda subida', () async {
      final motor = MotorDoyang.demo();
      servidor
        ..cambios = <CambioRemoto>[
          CambioRemoto.fromJson(<String, dynamic>{
            'secuencia': 1,
            'id': 'asis-1',
            'tipoOperacion': 'REGISTRAR_ASISTENCIA',
            'entidadId': 'alumno-mateo',
            'payload': <String, dynamic>{
              'id': 'asis-tab-1',
              'academiaId': motor.academia.id,
              'alumnoId': 'alumno-mateo',
              'fechaDiaIso': '2026-12-11',
              'metodo': 'qr',
            },
          }),
        ]
        ..fallarEnSubida = 2;
      final almacen = AlmacenMemoriaDoyang();
      final c = abrir(almacen: almacen);
      await ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      final avisos = '${estado(c).avisoExito ?? ''}${estado(c).avisoError ?? ''}';
      expect(avisos, contains('1 cambio'));
      await Future<void>.delayed(Duration.zero);
      expect(almacen.datos!['ultimaSecuenciaCambiosRemotos'], 1);
    });

    test('tras la vuelta automática la pantalla ya no dice que falta subir', () async {
      final c = abrir();
      await ctrl(c).cargado;
      ctrl(c).registrarNuevoGasto(
        concepto: 'x',
        categoria: CategoriaGasto.values.first,
        montoCentavos: 100,
      );
      var avisos = 0;
      c.listen(controladorDoyangProvider, (_, _) => avisos++);
      await ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      expect(avisos, greaterThan(0));
      expect(estado(c).motor.colaOutbox.where((e) => !e.sincronizado), isEmpty);
    });

    test('con la contraseña mal, la vuelta automática deja de insistir', () async {
      servidor.rechazarEntrada =
          const ErrorRedDoyang('Correo o contraseña incorrectos.', estado: 401);
      final c = abrir();
      await ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      await ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      expect(servidor.entradas, 1);
      expect(estado(c).avisoError, contains('contraseña'));
      // Si una persona sincroniza y entra bien, la automática vuelve.
      servidor.rechazarEntrada = null;
      await ctrl(c).sincronizarConServidorDoyang();
      await ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      expect(servidor.entradas, 3);
    });

    test('un archivo dañado se avisa y los datos vuelven del servidor', () async {
      servidor.estado = _conGasto('En el servidor').aEstadoParaServidor();
      final c = abrir(almacen: _AlmacenDanado());
      await ctrl(c).cargado;
      expect(estado(c).avisoError, contains('dañado'));
      await ctrl(c).sincronizarConServidorDoyang();
      expect(estado(c).motor.gastos.last.concepto, 'En el servidor');
    });
  });

  group('Conexión', () {
    test('la app no trae correo ni contraseña de fábrica', () async {
      final fabrica = ConfigBackendDoyang.desdeEntorno();
      expect(fabrica.apiUrl, isEmpty);
      expect(fabrica.correo, isEmpty);
      expect(fabrica.password, isEmpty);
      final c = abrir(config: fabrica);
      await ctrl(c).sincronizarConServidorDoyang();
      expect(servidor.entradas, 0);
      expect(estado(c).avisoError, contains('Conectar servidor'));
    });

    test('conectar valida, prueba y no guarda la contraseña', () async {
      final c = abrir(config: const ConfigBackendDoyang(apiUrl: ''));
      Future<String?> conectar(String d) => ctrl(c)
          .conectarConServidor(direccion: d, correo: 'a@b.mx', password: 'secreta');
      for (final mala in <String>[
        '',
        'http://ejemplo.com',
        'http://10.ejemplo.com',
        'ftp://192.168.1.2',
        '192.168.1.2:8097/otra',
        'http://u:p@192.168.1.2',
      ]) {
        expect(await conectar(mala), isNotNull, reason: mala);
      }
      expect(await conectar('192.168.1.2:8097'), isNull);
      expect(c.read(conexionServidorProvider).apiUrl, 'http://192.168.1.2:8097');
      final guardado =
          (c.read(almacenConexionProvider) as AlmacenMemoriaDoyang).datos;
      expect(jsonEncode(guardado), isNot(contains('secreta')));
      servidor.rechazarEntrada = const ErrorRedDoyang('No coincide.', estado: 401);
      expect(await conectar('192.168.1.9:8097'), 'No coincide.');
      expect(
        c.read(conexionServidorProvider).apiUrl,
        'http://192.168.1.2:8097',
        reason: 'Si no funcionó, se queda la conexión de antes.',
      );
    });
  });

  group('Cliente de red', () {
    late HttpServer http;
    late List<Map<String, dynamic>> cuerpos;
    late Object Function(HttpRequest r, Map<String, dynamic> cuerpo) responder;

    setUp(() async {
      // Las pruebas de pantalla bloquean la red; aquí se usa una de verdad.
      HttpOverrides.global = null;
      cuerpos = <Map<String, dynamic>>[];
      http = await HttpServer.bind('127.0.0.1', 0);
      http.listen((r) async {
        final texto = await utf8.decoder.bind(r).join();
        final cuerpo = texto.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(texto) as Map<String, dynamic>;
        cuerpos.add(cuerpo);
        final x = responder(r, cuerpo);
        r.response.headers.set('Content-Type', 'application/json; charset=utf-8');
        r.response.write(x is String ? x : jsonEncode(x));
        await r.response.close();
      });
    });
    tearDown(() => http.close(force: true));

    ConfigBackendDoyang config() => ConfigBackendDoyang(
          apiUrl: 'http://127.0.0.1:${http.port}',
          tokenJwt: 't',
        );

    MotorDoyang conCola() => MotorDoyang.demo()
      ..registrarAsistencia(
        alumnoId: 'alumno-mateo',
        fechaDiaIso: '2026-12-10',
        metodo: MetodoAsistencia.qr,
      );

    test('una página de bienvenida del Wi-Fi no cuenta como enviado', () async {
      responder = (_, _) => '<html>Bienvenido</html>';
      final motor = conCola();
      final antes = motor.colaOutbox.where((e) => !e.sincronizado).length;
      expect(antes, greaterThan(0));
      await expectLater(
        const ClienteRedDoyang().subirEstado(config(), 't', motor),
        throwsA(isA<ErrorRedDoyang>()),
      );
      expect(motor.colaOutbox.where((e) => !e.sincronizado), hasLength(antes));
    });

    test('id repetido se manda con otro; lo rechazado se aparta y no atora', () async {
      final motor = conCola();
      motor.registrarGasto(
        concepto: 'x',
        categoria: CategoriaGasto.values.first,
        montoCentavos: 100,
        fechaIso: '2026-12-01',
      );
      final pendientes = motor.colaOutbox.where((e) => !e.sincronizado).toList();
      final repetido = pendientes.first.id;
      final malo = pendientes.last.id;
      responder = (_, cuerpo) => <String, dynamic>{
            'ok': true,
            'rechazados': <Map<String, dynamic>>[
              for (final e in cuerpo['eventos'] as List)
                if (e['id'] == repetido)
                  <String, dynamic>{'id': repetido, 'codigo': 'CONFLICTO_ID', 'motivo': 'ya usado'}
                else if (e['id'] == malo)
                  <String, dynamic>{'id': malo, 'codigo': 'DATOS_INVALIDOS', 'motivo': 'no se puede'},
            ],
          };
      final fuera =
          await const ClienteRedDoyang().subirEstado(config(), 't', motor);
      expect(fuera.map((r) => r.id), <String>[malo]);
      expect(motor.colaOutbox.where((e) => !e.sincronizado), isEmpty);
      expect(cuerpos, hasLength(2));
      expect((cuerpos.last['eventos'] as List).single['id'], startsWith('$repetido-'));
      expect(cuerpos.first['permitirParcial'], isTrue);
      expect((cuerpos.first['snapshot'] as Map)['colaOutbox'], isEmpty);
    });

    test('si el servidor insiste en el conflicto, no se queda en un ciclo', () async {
      responder = (_, cuerpo) => <String, dynamic>{
            'ok': true,
            'rechazados': <Map<String, dynamic>>[
              for (final e in cuerpo['eventos'] as List)
                <String, dynamic>{'id': e['id'], 'codigo': 'CONFLICTO_ID', 'motivo': 'ya usado'},
            ],
          };
      final fuera =
          await const ClienteRedDoyang().subirEstado(config(), 't', conCola());
      expect(fuera, isNotEmpty);
      expect(cuerpos, hasLength(2));
    });

    test('el QR lleva la dirección del Wi-Fi, no 127.0.0.1', () async {
      responder = (_, _) => <String, dynamic>{
            'codigo': 'Q1w2E3r4T5y6U7i8O9p0-_abcdEFGH',
            'direcciones': <String>['http://192.168.1.20:8097'],
          };
      final qr = await const ClienteRedDoyang().pedirQrSinodal(
        config(),
        't',
        convocatoriaId: 'c',
        nombreSinodal: 'Park',
      );
      expect(qr.enlace.servidor, 'http://192.168.1.20:8097');
      expect(qr.enlace.soloFuncionaEnEstaComputadora, isFalse);
    });
  });

  group('Archivo en disco', () {
    test('guarda el anterior, lo recupera y aparta el dañado', () async {
      final dir = await Directory.systemTemp.createTemp('mi-doyang-');
      addTearDown(() => dir.delete(recursive: true));
      disco.AlmacenArchivoDoyang a() => disco.AlmacenArchivoDoyang(directorio: () async => dir);
      final ruta = '${dir.path}${Platform.pathSeparator}mi_doyang_estado.json';
      expect(await a().leer(), isNull);
      await a().guardar(<String, dynamic>{'v': 1});
      await a().guardar(<String, dynamic>{'v': 2});
      expect(await a().leer(), <String, dynamic>{'v': 2});
      await File(ruta).writeAsString('{"v":');
      expect(await a().leer(), <String, dynamic>{'v': 1});
      expect(dir.listSync().where((f) => f.path.contains('.copia-')), hasLength(1));
      // El dañado no debe quedar como respaldo del siguiente guardado.
      await a().guardar(<String, dynamic>{'v': 3});
      expect(await File('$ruta.bak').readAsString(), '{"v":1}');
      await File(ruta).writeAsString('{"v":');
      await File('$ruta.bak').writeAsString('x');
      await expectLater(a().leer(), throwsA(isA<ArchivoDanadoException>()));
      // Repetir lo mismo no saca a las copias anteriores.
      for (var i = 0; i < 3; i++) {
        await a().apartarCopia();
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      expect(dir.listSync().where((f) => f.path.contains('.copia-')), hasLength(1));
      for (var i = 0; i < 8; i++) {
        await File(ruta).writeAsString('dañado $i');
        await a().apartarCopia();
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      expect(dir.listSync().where((f) => f.path.contains('.copia-')), hasLength(5));
      await a().borrar();
      expect(dir.listSync(), isEmpty, reason: 'Borrar también quita las copias.');
    });

    test('si el sistema no deja leer, no lo toma por dañado', () async {
      final dir = await Directory.systemTemp.createTemp('mi-doyang-');
      addTearDown(() => dir.delete(recursive: true));
      final ruta = '${dir.path}${Platform.pathSeparator}mi_doyang_estado.json';
      await File(ruta).writeAsString('{"v":1}');
      final candado = await File(ruta).open(mode: FileMode.append);
      await candado.lock(FileLock.exclusive);
      final a = disco.AlmacenArchivoDoyang(directorio: () async => dir);
      await expectLater(a.leer(), throwsA(isA<FileSystemException>()));
      await candado.unlock();
      await candado.close();
      expect(await a.leer(), <String, dynamic>{'v': 1});
      expect(dir.listSync(), hasLength(1));
    }, skip: !Platform.isWindows);
  });
}
