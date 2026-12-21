import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_sinodal.dart';
import 'package:mi_doyang_app/pantallas/pantalla_sinodal.dart';
import 'package:mi_doyang_app/servicios/cliente_red_doyang.dart';
import 'package:mi_doyang_app/theme/tema_doyang.dart';
import 'package:mi_doyang_app/widgets/organizar_examen.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

const _codigo = 'Q1w2E3r4T5y6U7i8O9p0-_abcdEFGH';

/// La computadora con un examen de 3 alumnos acomodados en el bloque 1.
MotorDoyang _computadora() {
  final motor = MotorDoyang.demo();
  final conv = motor.convocatoriasExamen.first.id;
  final ids = <String>[
    for (final alumnoId in <String>['alumno-mateo', 'alumno-sofia', 'alumno-diego'])
      motor
          .inscribirAlumnoExamen(
            convocatoriaId: conv,
            alumnoId: alumnoId,
            consentimientoTutorAceptado: true,
            excepcionAutorizada: true,
            motivoExcepcionOpcional: 'Prueba de la tablet',
          )
          .id,
  ];
  motor.asignarBloqueExamen(convocatoriaId: conv, bloque: 1, inscripcionIdsEnOrden: ids);
  return motor;
}

/// Memoria que falla las veces que se le pida.
class _AlmacenFragil extends AlmacenMemoriaDoyang {
  int fallasAlLeer = 0;
  int fallasAlGuardar = 0;
  bool noBorra = false;

  @override
  Future<Map<String, dynamic>?> leer() async {
    if (fallasAlLeer-- > 0) throw StateError('ocupado');
    return super.leer();
  }

  @override
  Future<void> guardar(Map<String, dynamic> d) async {
    if (fallasAlGuardar-- > 0) throw StateError('ocupado');
    await super.guardar(d);
  }

  @override
  Future<void> borrar() async {
    if (noBorra) throw StateError('ocupado');
    await super.borrar();
  }
}

/// Hace de servidor sin red: vincula, entrega la vista y recibe lo calificado.
class _ServidorFalso extends ClienteRedDoyang {
  final MotorDoyang motor;
  bool sinWifi = false;
  bool sinVista = false;
  String? convocatoriaDeLaSesion;
  bool accesoVencido = false;
  bool seCortaLaRespuesta = false;
  String expiraEnIso = '2099-01-01T00:00:00Z';
  final recibidos = <EventoOutbox>[];
  final claves = <String>[];
  final rechazar = <String>{};

  /// Si no es `null`, el envío espera a que se complete.
  Completer<void>? espera;

  _ServidorFalso(this.motor);

  @override
  Future<EntradaSinodal> entrarComoSinodal(EnlaceEntrada enlace, {required String claveCanje}) async {
    claves.add(claveCanje);
    if (seCortaLaRespuesta) throw const ErrorRedDoyang('Sin red');
    if (enlace.codigo != _codigo) {
      throw const ErrorRedDoyang('El código no existe, ya se usó o ya venció.', estado: 400);
    }
    final sesion = SesionDispositivo.desdeVinculacion(enlace.servidor, <String, dynamic>{
      'token': 'jwt-de-prueba',
      'dispositivoId': 'disp-tab-${claves.toSet().length}',
      'expiraEnIso': expiraEnIso,
      'usuario': <String, dynamic>{
        'academiaId': motor.academia.id,
        'nombre': 'Mtro. Park',
        'rol': 'sinodal',
        'convocatoriaIdOpcional':
            convocatoriaDeLaSesion ?? motor.convocatoriasExamen.first.id,
      },
    });
    return (sesion: sesion, vista: await miVista(sesion));
  }

  @override
  Future<Map<String, dynamic>> miVista(SesionDispositivo sesion) async => sinVista
      ? throw const ErrorRedDoyang('Sin red')
      : jsonDecode(jsonEncode(motor.toJson())) as Map<String, dynamic>;

  @override
  Future<ResultadoEnvio> enviarEventos(SesionDispositivo sesion, List<EventoOutbox> eventos) async {
    if (sinWifi) throw const ErrorRedDoyang('Sin red');
    if (accesoVencido) throw const ErrorRedDoyang('Venció', estado: 401);
    await espera?.future;
    final malos = eventos.where((e) => rechazar.contains(e.entidadId)).toList();
    final buenos = eventos.where((e) => !malos.contains(e)).toList();
    recibidos.addAll(buenos);
    return (
      aceptados: buenos.map((e) => e.id).toSet(),
      rechazados: <RechazoEnvio>[
        for (final e in malos) (id: e.id, codigo: 'DATOS_INVALIDOS', motivo: 'ese alumno faltó'),
      ],
    );
  }
}

void main() {
  late _ServidorFalso servidor;
  late ProviderContainer container;
  late DateTime hora;
  late _AlmacenFragil almacen;

  setUp(() {
    hora = DateTime.now();
    servidor = _ServidorFalso(_computadora());
    almacen = _AlmacenFragil();
    container = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenSinodalProvider.overrideWithValue(almacen),
        clienteRedDoyangProvider.overrideWithValue(servidor),
        intervaloEnvioSinodalProvider.overrideWithValue(null),
        sincronizacionAutomaticaProvider.overrideWithValue(false),
        horaDeLaTabletProvider.overrideWithValue(() => hora),
      ],
    );
  });
  tearDown(() => container.dispose());

  ControladorSinodal ctrl() => container.read(controladorSinodalProvider.notifier);
  EstadoSinodal estado() => container.read(controladorSinodalProvider);

  test('un QR que no es de Mi Doyang o que apunta a 127.0.0.1 no entra', () async {
    expect(await ctrl().entrarCon('https://ejemplo.com'), isFalse);
    expect(estado().error, contains('no es de Mi Doyang'));

    final local = EnlaceEntrada(servidor: 'http://127.0.0.1:8097', codigo: _codigo).aTexto();
    expect(await ctrl().entrarCon(local), isFalse);
    expect(estado().error, contains('solo funciona dentro de la computadora'));
    expect(estado().examen, isNull);
  });

  test('entra con el QR, califica sin Wi-Fi y manda todo cuando vuelve', () async {
    final enlace = EnlaceEntrada(servidor: 'http://192.168.1.50:8097', codigo: _codigo);
    expect(await ctrl().entrarCon(enlace.aTexto()), isTrue);
    final examen = estado().examen!;
    expect(examen.bloquesConAlumnos, <int>[1]);
    expect(examen.inscripciones.where((i) => i.bloqueOpcional == 1), hasLength(3));

    servidor.sinWifi = true;
    final primera = examen.inscripciones.first;
    ctrl().calificar(primera.id, SeccionExamen.poomsae, 9);
    await Future<void>.delayed(Duration.zero);
    expect(estado().pendientes, 1, reason: 'Sin Wi-Fi se queda guardado en la tablet');

    servidor.sinWifi = false;
    await ctrl().enviarPendientes();
    expect(estado().pendientes, 0);
    expect(servidor.recibidos.single.tipoOperacion, 'EVALUAR_EXAMEN_GRADO');
  });

  test('no deja terminar si falta mandar algo', () async {
    final enlace = EnlaceEntrada(servidor: 'http://192.168.1.50:8097', codigo: _codigo);
    await ctrl().entrarCon(enlace.aTexto());
    servidor.sinWifi = true;
    ctrl().firmarBloque(1);
    await Future<void>.delayed(Duration.zero);
    expect(estado().pendientes, 1);

    expect(await ctrl().terminar(), isFalse);
    expect(estado().examen, isNotNull);
    expect(await ctrl().terminar(perderPendientes: true), isTrue);
    expect(estado().examen, isNull);
  });

  testWidgets('pegar el enlace abre el examen en la tablet', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: PantallaEntrarSinodal(usarCamara: false)),
      ),
    );
    final enlace = EnlaceEntrada(servidor: 'http://192.168.1.50:8097', codigo: _codigo);
    await tester.enterText(find.byKey(const Key('sinodal-enlace')), enlace.aTexto());
    await tester.tap(find.byKey(const Key('sinodal-entrar')));
    await tester.pumpAndSettle();
    expect(estado().examen, isNotNull);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: PantallaExamenSinodal()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Todo enviado'), findsOneWidget);
    expect(find.byKey(const Key('sinodal-firmar')), findsOneWidget);
  });

  final enlace = EnlaceEntrada(servidor: 'http://192.168.1.50:8097', codigo: _codigo).aTexto();

  group('Arreglos de la revisión', () {
    test('si se corta la respuesta, el mismo QR se repite con la misma clave', () async {
      servidor.seCortaLaRespuesta = true;
      expect(await ctrl().entrarCon(enlace), isFalse);
      servidor.seCortaLaRespuesta = false;
      expect(await ctrl().entrarCon(enlace), isTrue);
      expect(servidor.claves.toSet(), hasLength(1));
      expect(servidor.claves.first.length, greaterThanOrEqualTo(32));
    });

    test('volver a escanear conserva lo que faltaba por mandar', () async {
      await ctrl().entrarCon(enlace);
      servidor.sinWifi = true;
      ctrl().calificar(estado().examen!.inscripciones.first.id, SeccionExamen.poomsae, 9);
      await Future<void>.delayed(Duration.zero);
      expect(await ctrl().entrarCon(enlace), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(estado().pendientes, 1);
      servidor.sinWifi = false;
      await ctrl().enviarPendientes();
      expect(servidor.recibidos, hasLength(1));
    });

    test('un QR de otro examen no borra cambios sin mandar', () async {
      await ctrl().entrarCon(enlace);
      servidor.sinWifi = true;
      ctrl().firmarBloque(1);
      await Future<void>.delayed(Duration.zero);
      final conv = servidor.motor.convocatoriasExamen.first;
      servidor.motor.convocatoriasExamen[0] = conv.copyWith(id: 'conv-otra');
      expect(await ctrl().entrarCon(enlace), isFalse);
      expect(estado().error, contains('falta 1 cambio por mandar'));
      expect(estado().examen!.convocatoria.id, conv.id);
      servidor.sinWifi = false;
      expect(await ctrl().entrarCon(enlace), isTrue);
      expect(servidor.recibidos.single.tipoOperacion, 'FIRMAR_BLOQUE_EXAMEN');
      expect(estado().examen!.convocatoria.id, 'conv-otra');
    });

    test('lo que el servidor rechaza se aparta y lo demás sí llega', () async {
      await ctrl().entrarCon(enlace);
      final insc = estado().examen!.inscripciones;
      servidor
        ..rechazar.add(insc.first.id)
        ..sinWifi = true;
      ctrl().calificar(insc.first.id, SeccionExamen.poomsae, 9);
      ctrl().calificar(insc[1].id, SeccionExamen.poomsae, 8);
      await Future<void>.delayed(Duration.zero);
      servidor.sinWifi = false;
      await ctrl().enviarPendientes();
      expect(estado().pendientes, 0);
      expect(servidor.recibidos.single.entidadId, insc[1].id);
      expect(estado().examen!.rechazados.single.motivo, contains('faltó'));
    });

    test('terminar mientras se envía no revive el examen', () async {
      await ctrl().entrarCon(enlace);
      servidor.espera = Completer<void>();
      ctrl().firmarBloque(1);
      expect(await ctrl().terminar(perderPendientes: true), isTrue);
      servidor.espera!.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(estado().examen, isNull);
      expect((container.read(almacenSinodalProvider) as AlmacenMemoriaDoyang).datos, isNull);
    });

    test('pasado el día, los datos se borran solo si ya se mandó todo', () async {
      await ctrl().entrarCon(enlace);
      hora = DateTime.utc(2099, 1, 3);
      servidor.sinWifi = true;
      ctrl().firmarBloque(1);
      await Future<void>.delayed(Duration.zero);
      expect(await ctrl().borrarSiYaTermino(), isFalse);
      servidor.sinWifi = false;
      await ctrl().enviarPendientes();
      expect(await ctrl().borrarSiYaTermino(), isTrue);
      expect(estado().examen, isNull);
    });

    test('a los 7 días se borra aunque algo no haya salido', () async {
      await ctrl().entrarCon(enlace);
      servidor.sinWifi = true;
      ctrl().firmarBloque(1);
      await Future<void>.delayed(Duration.zero);
      hora = DateTime.utc(2099, 1, 7);
      expect(await ctrl().borrarSiYaTermino(), isFalse);
      // A los 8 días sin señal todavía puede ser solo la hora de la tablet.
      hora = DateTime.utc(2099, 1, 9);
      expect(await ctrl().borrarSiYaTermino(), isFalse);
      // Si el servidor contesta que ya no lo recibe, se borra.
      servidor
        ..sinWifi = false
        ..accesoVencido = true;
      expect(await ctrl().borrarSiYaTermino(), isTrue);
      expect(estado().examen, isNull);
      expect(estado().error, contains('1 cambio no entró'));
      expect(estado().aviso, isNull);
      expect(almacen.datos, isNull);
    });

    test('sin señal, a los 30 días se borra de todos modos', () async {
      await ctrl().entrarCon(enlace);
      servidor.sinWifi = true;
      ctrl().firmarBloque(1);
      await Future<void>.delayed(Duration.zero);
      hora = DateTime.utc(2099, 2, 2);
      expect(await ctrl().borrarSiYaTermino(), isTrue);
      expect(almacen.datos, isNull);
    });

    test('si la hora de la tablet salta, primero manda y luego borra', () async {
      await ctrl().entrarCon(enlace);
      servidor.sinWifi = true;
      ctrl().firmarBloque(1);
      await Future<void>.delayed(Duration.zero);
      servidor.sinWifi = false;
      hora = DateTime.utc(2099, 1, 9);
      expect(await ctrl().borrarSiYaTermino(), isTrue);
      expect(servidor.recibidos, hasLength(1));
      expect(estado().aviso, contains('se borró de esta tablet'));
    });

    test('si falla el refresco tras un rechazo, se repite al enviar', () async {
      await ctrl().entrarCon(enlace);
      final conv = estado().examen!.convocatoria.id;
      servidor
        ..rechazar.add('$conv:1')
        ..sinVista = true;
      ctrl().firmarBloque(1);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      servidor.sinVista = false;
      await ctrl().enviarPendientes();
      expect(estado().examen!.convocatoria.bloque(1)!.firmado, isFalse);
    });

    test('lo que el servidor no aceptó no se borra sin que alguien lo lea', () async {
      await ctrl().entrarCon(enlace);
      final conv = estado().examen!.convocatoria.id;
      servidor.rechazar.add('$conv:1');
      ctrl().firmarBloque(1);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(estado().examen!.rechazados, hasLength(1));
      // Tampoco al terminar ni al escanear otro examen.
      expect(await ctrl().terminar(), isFalse);
      expect(estado().error, contains('Ver cuáles'));
      servidor.convocatoriaDeLaSesion = 'conv-otra';
      expect(await ctrl().entrarCon(enlace), isFalse);
      expect(estado().error, contains('vuelve a escanear'));
      expect(estado().examen!.rechazados, hasLength(1));
      hora = DateTime.utc(2099, 1, 2);
      expect(await ctrl().borrarSiYaTermino(), isFalse);
      // Con límite: a los 7 días se borra, pero diciendo que no entró.
      hora = DateTime.utc(2099, 1, 9);
      expect(await ctrl().borrarSiYaTermino(), isTrue);
      expect(estado().error, contains('1 cambio no entró'));
      expect(estado().aviso, isNull);
    });

    test('un examen dañado se borra y se avisa', () async {
      almacen.datos = <String, dynamic>{'otra': 'cosa'};
      final otra = ProviderContainer(
        overrides: [
          almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          almacenSinodalProvider.overrideWithValue(almacen),
        ],
      );
      addTearDown(otra.dispose);
      otra.read(controladorSinodalProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(almacen.datos, isNull);
      expect(otra.read(controladorSinodalProvider).abierto, isTrue);
      expect(
        otra.read(controladorSinodalProvider).error,
        allOf(contains('se dañó'), contains('se borró')),
      );
    });

    test('un guardado que falla se repite; si no se puede borrar, lo dice', () async {
      await ctrl().entrarCon(enlace);
      await Future<void>.delayed(Duration.zero);
      servidor.sinWifi = true;
      almacen.fallasAlGuardar = 1;
      ctrl().firmarBloque(1);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(almacen.datos!['porEnviar'], isEmpty);
      await ctrl().enviarPendientes(silencioso: true);
      await Future<void>.delayed(Duration.zero);
      expect(almacen.datos!['porEnviar'], hasLength(1));
      expect(estado().error, isNull);
      almacen.noBorra = true;
      await ctrl().terminar(perderPendientes: true);
      expect(estado().error, contains('No se pudo borrar'));
    });

    test('un examen guardado que no abre se avisa y no se pisa', () async {
      await ctrl().entrarCon(enlace);
      await Future<void>.delayed(Duration.zero);
      servidor.sinWifi = true;
      ctrl().firmarBloque(1);
      await Future<void>.delayed(Duration.zero);
      servidor.sinWifi = false;
      almacen.fallasAlLeer = 6;
      final otra = ProviderContainer(
        overrides: [
          almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          almacenSinodalProvider.overrideWithValue(almacen),
          clienteRedDoyangProvider.overrideWithValue(servidor),
          intervaloEnvioSinodalProvider.overrideWithValue(null),
          sincronizacionAutomaticaProvider.overrideWithValue(false),
        ],
      );
      addTearDown(otra.dispose);
      expect(
        await otra.read(controladorSinodalProvider.notifier).entrarCon(enlace),
        isFalse,
      );
      expect(otra.read(controladorSinodalProvider).error, contains('vuelve a abrirla'));
      expect(almacen.datos!['porEnviar'], hasLength(1));
      // Ya se deja leer: recupera lo pendiente y lo manda.
      expect(
        await otra.read(controladorSinodalProvider.notifier).entrarCon(enlace),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(servidor.recibidos, hasLength(1));
    });

    test('con la hora adelantada avisa en vez de borrar el examen recién abierto', () async {
      hora = DateTime.utc(2099, 1, 2);
      expect(await ctrl().entrarCon(enlace), isFalse);
      expect(estado().error, contains('hora de esta tablet'));
      hora = DateTime.now();
      expect(await ctrl().entrarCon(enlace), isTrue);
    });

    test('lo rechazado deja de verse como hecho', () async {
      await ctrl().entrarCon(enlace);
      final examen = estado().examen!;
      final alumno = examen.inscripciones.first.id;
      servidor.rechazar.addAll(<String>[alumno, '${examen.convocatoria.id}:1']);
      ctrl().calificar(alumno, SeccionExamen.poomsae, 9);
      ctrl().firmarBloque(1);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final despues = estado().examen!;
      expect(despues.rechazados, hasLength(2));
      expect(despues.convocatoria.bloque(1)!.firmado, isFalse);
      expect(
        despues.inscripciones.firstWhere((i) => i.id == alumno).evaluacionOpcional,
        isNull,
      );
      expect(estado().aviso ?? '', isNot(contains('firmado')));
    });

    test('actualizar trae a quien llegó tarde sin perder lo pendiente', () async {
      await ctrl().entrarCon(enlace);
      servidor.sinWifi = true;
      final primera = estado().examen!.inscripciones.first.id;
      ctrl().calificar(primera, SeccionExamen.poomsae, 9);
      await Future<void>.delayed(Duration.zero);
      servidor.motor.marcarPresenciaExamen(
        inscripcionExamenId: servidor.motor.inscripcionesExamen.last.id,
        presente: false,
      );
      await ctrl().actualizarExamen();
      expect(estado().examen!.inscripciones.last.falto, isTrue);
      expect(
        estado().examen!.inscripciones
            .firstWhere((i) => i.id == primera)
            .evaluacionOpcional!
            .calificaciones[SeccionExamen.poomsae],
        9,
      );
      expect(estado().pendientes, 1);
    });
  });

  group('Pantallas del examen', () {
    Future<void> montar(WidgetTester tester, Size tamano, {double letra = 1}) async {
      await tester.binding.setSurfaceSize(tamano);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.runAsync(() => ctrl().entrarCon(enlace));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: construirTemaDoyang(colorPrimarioHex: '#1644AD'),
            home: MediaQuery(
              data: MediaQueryData(size: tamano, textScaler: TextScaler.linear(letra)),
              child: const PantallaExamenSinodal(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final (nombre, tamano, letra) in <(String, Size, double)>[
      ('celular de 360', const Size(360, 740), 1),
      ('celular con letra grande', const Size(390, 780), 1.3),
      ('celular acostado', const Size(780, 360), 1),
      ('tablet parada', const Size(800, 1280), 1),
      ('tablet acostada con letra grande', const Size(1280, 800), 1.3),
    ]) {
      testWidgets('no se desborda en $nombre', (tester) async {
        await montar(tester, tamano, letra: letra);
        expect(tester.takeException(), isNull);
        expect(find.text('Falta calificar'), findsWidgets);
      });
    }

    testWidgets('con 40 alumnos en un celular la tarjeta conserva su lugar', (tester) async {
      final m = servidor.motor;
      final json = jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>;
      final modelo = (json['inscripcionesExamen'] as List).last as Map;
      json['inscripcionesExamen'] = <dynamic>[
        ...json['inscripcionesExamen'] as List,
        for (var k = 4; k <= 40; k++)
          <String, dynamic>{...modelo.cast<String, dynamic>(), 'id': 'mas-$k', 'numeroOpcional': 100 + k},
      ];
      servidor = _ServidorFalso(MotorDoyang.fromJson(json));
      container.dispose();
      container = ProviderContainer(
        overrides: [
          almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
          clienteRedDoyangProvider.overrideWithValue(servidor),
          intervaloEnvioSinodalProvider.overrideWithValue(null),
        ],
      );
      await montar(tester, const Size(360, 640), letra: 1.3);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('examen-avance')), findsOneWidget);
      expect(tester.getSize(find.byType(PageView)).height, greaterThan(150));
    });

    testWidgets('Terminar dice lo que no entró y no lo borra a la primera', (tester) async {
      await montar(tester, const Size(360, 640), letra: 1.3);
      servidor.rechazar.add('${estado().examen!.convocatoria.id}:1');
      ctrl().firmarBloque(1);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sinodal-terminar')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('1 cambio no entró a la computadora'), findsOneWidget);
      expect(find.byKey(const Key('sinodal-confirmar-terminar')), findsNothing);
      await tester.tap(find.text('Seguir calificando'));
      await tester.pumpAndSettle();
      expect(estado().examen, isNotNull);
      await tester.tap(find.byKey(const Key('sinodal-terminar')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seguir calificando'));
      await tester.pumpAndSettle();
      // Si además falta algo por mandar, dice las dos cosas.
      servidor.sinWifi = true;
      ctrl().firmarBloque(2);
      await tester.pumpAndSettle();
      if (estado().pendientes == 0) fail('Faltó dejar algo por mandar.');
      await tester.tap(find.byKey(const Key('sinodal-terminar')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Además, 1 cambio no entró'), findsOneWidget);
      await tester.tap(find.byKey(const Key('sinodal-terminar-perdiendo')));
      // Sin dibujar otra vez: aquí la hoja está sola, sin la pantalla que la cambia.
      await tester.idle();
      expect(estado().examen, isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('si todos faltaron lo dice y no ofrece firmar', (tester) async {
      for (final i in servidor.motor.inscripcionesExamen.toList()) {
        servidor.motor.marcarPresenciaExamen(inscripcionExamenId: i.id, presente: false);
      }
      await montar(tester, const Size(1280, 800));
      expect(find.textContaining('marcados con falta'), findsOneWidget);
      expect(find.byKey(const Key('sinodal-firmar')), findsNothing);
    });

    testWidgets('con el teclado se ve qué nota tiene el foco', (tester) async {
      await montar(tester, const Size(1280, 800));
      bool hayFoco() => tester.widgetList<Material>(find.byType(Material)).any((m) {
            final f = m.shape;
            return f is OutlinedBorder &&
                f.side.width == 3 &&
                f.side.color == ColoresDoyang.bordeActivo;
          });
      expect(hayFoco(), isFalse);
      for (var i = 0; i < 25 && !hayFoco(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(hayFoco(), isTrue);
    });

    testWidgets('se puede poner de 0 a 4 y comentar antes de calificar', (tester) async {
      await montar(tester, const Size(390, 900));
      final id = estado().examen!.inscripciones
          .firstWhere((i) => i.numeroOpcional == 101)
          .id;
      EvaluacionExamen ev() => estado().examen!.inscripciones
          .firstWhere((i) => i.id == id)
          .evaluacionOpcional!;
      await tester.tap(find.byIcon(Icons.edit_note_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('examen-comentario')), 'Más fuerza');
      await tester.tap(find.byKey(const Key('examen-comentario-guardar')));
      await tester.pumpAndSettle();
      expect(ev().notasPorSeccion[SeccionExamen.soguiKisul], 'Más fuerza');
      expect(find.text('Más fuerza'), findsOneWidget);
      await tester.tap(find.text('0–4'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp('^Poner 3 ')));
      await tester.pumpAndSettle();
      expect(ev().calificaciones[SeccionExamen.soguiKisul], 3);
      expect(ev().notasPorSeccion[SeccionExamen.soguiKisul], 'Más fuerza');
      expect(tester.takeException(), isNull);
    });

    testWidgets('al firmar dice a quién le falta y qué', (tester) async {
      await montar(tester, const Size(1280, 800));
      final examen = estado().examen!;
      final insc = examen.inscripciones.firstWhere((i) => i.numeroOpcional == 101);
      for (final s in SeccionExamen.values.take(4)) {
        ctrl().calificar(insc.id, s, 9);
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sinodal-firmar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('firma-faltantes')), findsOneWidget);
      expect(
        find.text('101 · ${examen.nombreDe(insc.alumnoId)}: falta Rompimiento de tabla'),
        findsOneWidget,
      );
      expect(find.textContaining('no tiene ninguna calificación'), findsNWidgets(2));
      await tester.ensureVisible(find.byKey(const Key('firma-canvas')));
      await tester.drag(find.byKey(const Key('firma-canvas')), const Offset(80, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sinodal-confirmar-firma')));
      await tester.pumpAndSettle();
      expect(estado().examen!.convocatoria.bloque(1)!.firmado, isTrue);
    });

    testWidgets('los cambios que no entraron se ven y se marcan como revisados', (tester) async {
      await montar(tester, const Size(1280, 800));
      final insc = estado().examen!.inscripciones.first;
      servidor.rechazar.add(insc.id);
      ctrl().calificar(insc.id, SeccionExamen.poomsae, 9);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver cuáles'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ese alumno faltó'), findsOneWidget);
      await tester.tap(find.byKey(const Key('sinodal-avisos-leidos')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sinodal-rechazados')), findsNothing);
    });

    for (final ancho in <double>[360, 1000]) {
      testWidgets('recepción arma el bloque, acomoda y marca falta a $ancho', (tester) async {
        await tester.binding.setSurfaceSize(Size(ancho, 2400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final c = container.read(controladorDoyangProvider.notifier);
        final conv = container.read(controladorDoyangProvider).motor.convocatoriasExamen.first;
        c.organizarBloquesExamen(convocatoriaId: conv.id, bloques: const <BloqueExamen>[]);
        for (final a in <String>['alumno-mateo', 'alumno-sofia']) {
          c.inscribirAExamen(
            convocatoriaId: conv.id,
            alumnoId: a,
            consentimientoTutorAceptado: true,
            excepcionAutorizada: true,
            motivoExcepcionOpcional: 'Prueba',
          );
        }
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: construirTemaDoyang(colorPrimarioHex: '#1644AD'),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final e = ref.watch(controladorDoyangProvider);
                      return OrganizarExamen(
                        estado: e,
                        ctrl: c,
                        convocatoria: e.motor.convocatoriasExamen.first,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        Future<void> tocar(String llave) async {
          final f = find.byKey(Key(llave));
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        // Solo tres botones arriba: Ajustes, Nuevo grupo y Agregar alumnos.
        expect(find.byKey(const Key('examen-ajustes')), findsOneWidget);
        expect(find.byKey(const Key('examen-grupos-btn')), findsOneWidget);
        expect(find.byKey(const Key('examen-agregar-alumnos')), findsOneWidget);
        expect(find.byKey(const Key('examen-datos')), findsNothing);

        await tocar('examen-ajustes');
        await tester.enterText(find.byKey(const Key('examen-datos-fecha')), '2027-02-31');
        await tocar('examen-datos-guardar');
        expect(find.textContaining('Escribe la fecha así'), findsOneWidget);
        await tester.enterText(find.byKey(const Key('examen-datos-fecha')), '2027-03-20');
        await tocar('examen-datos-guardar');
        expect(
          container.read(controladorDoyangProvider).motor.convocatoriasExamen.first.fechaIso,
          '2027-03-20',
        );
        await tocar('examen-ajustes');
        await tocar('examen-agregar-bloque');
        await tester.enterText(find.byKey(const Key('bloque-fin')), '08:00');
        await tocar('bloque-guardar');
        expect(find.textContaining('terminar después de empezar'), findsOneWidget);
        await tester.enterText(find.byKey(const Key('bloque-fin')), '10:30');
        await tocar('bloque-guardar');
        await tocar('examen-ajustes-cancelar');
        await tocar('examen-todos-al-1');
        MotorDoyang motor() => container.read(controladorDoyangProvider).motor;
        expect(
          motor().inscripcionesExamen.map((i) => i.numeroOpcional).toSet(),
          <int>{101, 102},
        );
        await tocar('examen-asistencia-alumno-mateo');
        expect(find.text('Faltó'), findsOneWidget);
        await tocar('examen-ajustes');
        await tocar('examen-fijar-numeros');
        await tocar('examen-confirmar-fijar');
        await tocar('examen-datos-guardar');
        expect(motor().convocatoriasExamen.first.numerosFijos, isTrue);
        expect(tester.takeException(), isNull);
      });
    }

    for (final ancho in <double>[360, 1200]) {
      testWidgets('18 · los grupos del examen se ven en tablero y se mueve con "Mover a" a $ancho',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(ancho, 2400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final c = container.read(controladorDoyangProvider.notifier);
        MotorDoyang motor() => container.read(controladorDoyangProvider).motor;
        final conv = motor().convocatoriasExamen.first;
        c.organizarBloquesExamen(convocatoriaId: conv.id, bloques: const <BloqueExamen>[]);
        for (final a in <String>['alumno-mateo', 'alumno-sofia']) {
          c.inscribirAExamen(
            convocatoriaId: conv.id,
            alumnoId: a,
            consentimientoTutorAceptado: true,
            excepcionAutorizada: true,
            motivoExcepcionOpcional: 'Prueba',
          );
        }
        expect(c.guardarGrupoExamen(convocatoriaId: conv.id, nombre: 'Infantil'), isTrue);
        expect(c.guardarGrupoExamen(convocatoriaId: conv.id, nombre: 'Adultos'), isTrue);
        final grupos = motor().convocatoriasExamen.first.gruposExamen;
        final inscritos =
            motor().inscripcionesExamen.where((i) => i.convocatoriaId == conv.id).toList();
        c.moverInscripcionesAGrupoExamen(
          convocatoriaId: conv.id,
          inscripcionIds: inscritos.map((i) => i.id).toList(),
          grupoExamenId: grupos.first.id,
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: construirTemaDoyang(colorPrimarioHex: '#1644AD'),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final e = ref.watch(controladorDoyangProvider);
                      return OrganizarExamen(
                        estado: e,
                        ctrl: c,
                        convocatoria: e.motor.convocatoriasExamen.first,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('tablero-grupos-examen')), findsOneWidget);
        expect(find.byKey(Key('columna-grupo-${grupos.first.id}')), findsOneWidget);
        expect(find.byKey(Key('columna-grupo-${grupos.last.id}')), findsOneWidget);
        expect(find.byKey(const Key('columna-grupo-sin-grupo')), findsNothing);
        expect(find.textContaining('2 alumnos'), findsWidgets);

        final tarjeta = find.byKey(Key('tarjeta-grupo-${inscritos.first.id}'));
        await tester.ensureVisible(tarjeta);
        await tester.pumpAndSettle();
        await tester.tap(tarjeta);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('mover-a-${grupos.last.id}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('mover-a-confirmar')));
        await tester.pumpAndSettle();

        final movida = motor()
            .inscripcionesExamen
            .firstWhere((i) => i.id == inscritos.first.id);
        expect(movida.grupoExamenIdOpcional, grupos.last.id);
        expect(
          find.descendant(
            of: find.byKey(Key('columna-grupo-${grupos.last.id}')),
            matching: find.byKey(Key('tarjeta-grupo-${inscritos.first.id}')),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
