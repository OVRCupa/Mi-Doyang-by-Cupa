import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_sinodal.dart';
import 'package:mi_doyang_app/pantallas/pantalla_sinodal.dart';
import 'package:mi_doyang_app/servicios/cliente_red_doyang.dart';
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

/// Hace de servidor sin red: vincula, entrega la vista y recibe lo calificado.
class _ServidorFalso extends ClienteRedDoyang {
  final MotorDoyang motor;
  bool sinWifi = false;
  final recibidos = <EventoOutbox>[];

  _ServidorFalso(this.motor);

  @override
  Future<SesionDispositivo> vincular(EnlaceEntrada enlace, {required String nombreDispositivo}) async {
    if (enlace.codigo != _codigo) {
      throw const ErrorRedDoyang('El código no existe, ya se usó o ya venció.', estado: 400);
    }
    return SesionDispositivo.desdeVinculacion(enlace.servidor, <String, dynamic>{
      'token': 'jwt-de-prueba',
      'dispositivoId': 'disp-tab-1',
      'expiraEnIso': '2099-01-01T00:00:00Z',
      'usuario': <String, dynamic>{
        'academiaId': motor.academia.id,
        'nombre': 'Mtro. Park',
        'rol': 'sinodal',
        'convocatoriaIdOpcional': motor.convocatoriasExamen.first.id,
      },
    });
  }

  @override
  Future<Map<String, dynamic>> miVista(SesionDispositivo sesion) async =>
      jsonDecode(jsonEncode(motor.toJson())) as Map<String, dynamic>;

  @override
  Future<Set<String>> enviarEventos(SesionDispositivo sesion, List<EventoOutbox> eventos) async {
    if (sinWifi) throw const ErrorRedDoyang('Sin red');
    recibidos.addAll(eventos);
    return eventos.map((e) => e.id).toSet();
  }
}

void main() {
  late _ServidorFalso servidor;
  late ProviderContainer container;

  setUp(() {
    servidor = _ServidorFalso(_computadora());
    container = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        clienteRedDoyangProvider.overrideWithValue(servidor),
        intervaloEnvioSinodalProvider.overrideWithValue(null),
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
    expect(estado().error, contains('127.0.0.1'));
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
}
