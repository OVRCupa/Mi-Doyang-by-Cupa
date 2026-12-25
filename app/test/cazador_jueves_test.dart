import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_app/servicios/cliente_red_doyang.dart';
import 'package:mi_doyang_app/servicios/servicio_tickets_y_sync.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';


const _config = ConfigBackendDoyang(
  apiUrl: 'http://192.168.1.50:8097',
  correo: 'a@b.mx',
  password: 'de-prueba',
);

/// Servidor sin red: guarda el estado y reparte los cambios como el de verdad.
class _Servidor extends ClienteRedDoyang {
  Map<String, dynamic>? estado;
  final cambios = <CambioRemoto>[];
  Future<void> Function()? alTraerCambios;

  @override
  Future<String> iniciarSesionComputadora(ConfigBackendDoyang config) async => 't';

  @override
  Future<Map<String, dynamic>?> traerEstado(
          ConfigBackendDoyang config, String token, String academiaId) async =>
      estado;

  @override
  Future<PaqueteCambios> traerCambios(ConfigBackendDoyang config, String token,
      {required int desde, bool recepcion = true}) async {
    await alTraerCambios?.call();
    final lista = cambios.where((c) => c.secuencia > desde).toList();
    return (
      cambios: lista,
      ultimaSecuencia: lista.isEmpty ? desde : lista.last.secuencia,
      hayMas: false,
      identidadServidor: estado?['empezadoEnIsoOpcional'] is String
          ? 'srv-1#${estado!['empezadoEnIsoOpcional']}'
          : 'srv-1',
      secuenciaActual: cambios.isEmpty ? 0 : cambios.last.secuencia,
      idEnDesde: cambios.where((c) => c.secuencia == desde).firstOrNull?.id,
    );
  }

  void recibir(String op, String entidad, Map<String, dynamic> payload,
      {String rol = 'recepcion', String? id, String creado = '2026-12-15T18:00:00Z'}) {
    final n = cambios.length + 1;
    cambios.add(CambioRemoto.fromJson(<String, dynamic>{
      'secuencia': n,
      'id': id ?? 'remoto-$n',
      'tipoOperacion': op,
      'entidadId': entidad,
      'payload': jsonDecode(jsonEncode(payload)),
      'rolOrigen': rol,
      'usuarioOrigen': 'u-$rol',
      'creadoEnIso': creado,
    }));
  }

  @override
  Future<List<RechazoEnvio>> subirEstado(
      ConfigBackendDoyang config, String token, MotorDoyang motor,
      {bool conEstado = true}) async {
    for (final e in motor.colaOutbox.where((e) => !e.sincronizado)) {
      recibir(e.tipoOperacion, e.entidadId, e.payload, id: e.id, creado: e.creadoEnIso);
    }
    if (conEstado) {
      estado = jsonDecode(jsonEncode(motor.aEstadoParaServidor())) as Map<String, dynamic>;
    }
    motor.marcarOutboxSincronizado();
    return const <RechazoEnvio>[];
  }

  final _prefijos = <String>{};
  @override
  Future<({String prefijo, bool apartado})> pedirPrefijoAparato(ConfigBackendDoyang config, String token,
      {required String sugerido, required bool yaLoUsaba}) async {
    var p = sugerido;
    for (var n = 2; !_prefijos.add(p); n++) {
      p = '$sugerido$n';
    }
    return (prefijo: p, apartado: false);
  }
}

void main() {
  late _Servidor servidor;
  late AlmacenMemoriaDoyang almacen;

  ProviderContainer abrir({
    AlmacenMemoriaDoyang? en,
    bool red = false,
    String prefijo = 'CAJA1',
    bool inicio = false,
  }) {
    final c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(en ?? almacen),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        puenteLocalProvider.overrideWithValue(null),
        sincronizacionAutomaticaProvider.overrideWithValue(false),
        iniciarEnPantallaInicioProvider.overrideWithValue(inicio),
        if (red) configBackendDoyangProvider.overrideWithValue(_config),
        clienteRedDoyangProvider.overrideWithValue(servidor),
        prefijoSugeridoProvider.overrideWithValue((_) => prefijo),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  ControladorDoyang ctrl(ProviderContainer c) => c.read(controladorDoyangProvider.notifier);
  EstadoAppDoyang estado(ProviderContainer c) => c.read(controladorDoyangProvider);

  setUp(() {
    servidor = _Servidor();
    almacen = AlmacenMemoriaDoyang();
  });

  Finder k(String llave) => find.byKey(Key(llave));

  Future<void> montar(WidgetTester t, ProviderContainer c,
      [Size tamano = const Size(1366, 900)]) async {
    await t.binding.setSurfaceSize(tamano);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MediaQuery(
        data: MediaQueryData(size: tamano),
        child: const MiDoyangApp(),
      ),
    ));
    await t.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  bool alta(ProviderContainer c, String nombre, {String? hermanoDe}) =>
      ctrl(c).registrarFamiliaYAlumno(
        nombreTutor: 'Tutor $nombre',
        telefonoWhatsapp: '5500000000',
        correoTutor: 'x@ejemplo.mx',
        parentesco: 'Tutor',
        declaracionPatriaPotestad: true,
        aceptoAvisoIntegral: true,
        consentimientoSaludExpreso: false,
        consentimientoFotoInterna: false,
        consentimientoPromociones: false,
        nombreAlumno: nombre,
        apellidosAlumno: 'Ficticio',
        fechaNacimientoIso: '2015-01-01',
        sexoRama: SexoRama.varonil,
        gradoActualId: 'grado-6-kup',
        horarioGrupo: 'A',
        fechaUltimoGradoIso: '2026-01-01',
        asistenciasEnGradoActual: 99,
        tutorExistenteId: hermanoDe,
      );

  InscripcionExamen inscribir(ProviderContainer c, String conv, String alumno) =>
      ctrl(c).inscribirAExamen(
        convocatoriaId: conv,
        alumnoId: alumno,
        consentimientoTutorAceptado: true,
      )!;

  group('Empezar con mi academia', () {
    testWidgets('los ajustes ya no traen los datos de ejemplo y guardar no los regresa',
        (t) async {
      final c = abrir();
      await montar(t, c);
      await tocar(t, k('selector-vista-ajustes'));
      await tocar(t, k('empezar-academia'));
      await t.enterText(k('empezar-nombre'), 'Doyang Real');
      await tocar(t, k('empezar-confirmar'));
      expect(estado(c).motor.academia.nombre, 'Doyang Real');
      await tocar(t, k('fila-ajuste-ticket'));
      await tocar(t, k('btn-guardar-ticket-academia'));
      expect(estado(c).motor.academia.nombre, 'Doyang Real');
      expect(estado(c).motor.academia.telefono, isEmpty);
    });

    testWidgets('el alta no queda como hermano de una familia que ya no existe', (t) async {
      final c = abrir();
      await montar(t, c);
      await tocar(t, k('selector-vista-ajustes'));
      await tocar(t, k('empezar-academia'));
      await t.enterText(k('empezar-nombre'), 'Doyang Real');
      await tocar(t, k('empezar-confirmar'));
      await tocar(t, k('selector-vista-integrantes'));
      await tocar(t, k('nav-recepcion-1'));
      expect(k('btn-pc-asistente-nuevo-alumno'), findsOneWidget);
      await tocar(t, k('btn-pc-asistente-nuevo-alumno'));
      expect(t.takeException(), isNull);
    });

    test('la familia real no hereda el id (ni el celular vinculado) de una de practica',
        () async {
      final c = abrir();
      await ctrl(c).cargado;
      expect(alta(c, 'Practica'), isTrue);
      final viejos = estado(c).motor.tutores.map((x) => x.id).toSet();
      final viejosAlumnos = estado(c).motor.alumnos.map((x) => x.id).toSet();
      expect(await ctrl(c).empezarSinDatosDeEjemplo('Real'), isNull);
      for (var i = 0; i < 5; i++) {
        expect(alta(c, 'Real$i'), isTrue);
      }
      expect(estado(c).motor.tutores.map((x) => x.id).toSet().intersection(viejos), isEmpty);
      expect(estado(c).motor.alumnos.map((x) => x.id).toSet().intersection(viejosAlumnos), isEmpty);
    });

    test('nada de ejemplo regresa del servidor, ni con cambios viejos de tablets', () async {
      final c = abrir(red: true);
      await ctrl(c).cargado;
      ctrl(c).registrarNuevoGasto(
          concepto: 'Practica', categoria: CategoriaGasto.values.first, montoCentavos: 100);
      await ctrl(c).sincronizarConServidorDoyang();
      expect(jsonEncode(servidor.estado), contains('Laura'));
      servidor.recibir('REGISTRAR_ASISTENCIA', 'as-1', <String, dynamic>{
        'id': 'as-1',
        'academiaId': 'acad-leones-tkd',
        'alumnoId': 'alumno-mateo',
        'fechaDiaIso': '2026-12-15',
        'registradaEnIso': '2026-12-15T18:00:00Z',
        'metodo': 'qr',
        'registradaPorUsuarioId': 'i',
      }, rol: 'instructor');
      expect(await ctrl(c).empezarSinDatosDeEjemplo('Real'), isNull);
      await ctrl(c).sincronizarConServidorDoyang();
      await ctrl(c).sincronizarConServidorDoyang();
      expect(servidor.estado!['alumnos'], isEmpty);
      expect(servidor.estado!['asistencias'], isEmpty);
      expect(jsonEncode(servidor.estado), isNot(contains('Laura')));
      // Y al reabrir.
      final otra = abrir(red: true);
      await ctrl(otra).cargado;
      expect(estado(otra).motor.alumnos, isEmpty);
      await ctrl(otra).sincronizarConServidorDoyang();
      expect(estado(otra).motor.alumnos, isEmpty);
      expect(estado(otra).motor.academia.nombre, 'Real');
    });

    test('empezar con una sincronizacion a medias no revive nada', () async {
      final c = abrir(red: true);
      await ctrl(c).cargado;
      await ctrl(c).sincronizarConServidorDoyang();
      final paso = Completer<void>();
      servidor.alTraerCambios = () => paso.future;
      final vuelta = ctrl(c).sincronizarConServidorDoyang(silencioso: true);
      final empezar = ctrl(c).empezarSinDatosDeEjemplo('Real');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      paso.complete();
      await vuelta;
      expect(await empezar, isNull);
      servidor.alTraerCambios = null;
      await ctrl(c).sincronizarConServidorDoyang();
      expect(servidor.estado!['alumnos'], isEmpty);
      expect(MotorDoyang.fromJson(almacen.datos!).alumnos, isEmpty);
    });

    test('otra tablet en recepcion no regresa los datos de ejemplo', () async {
      final pc = abrir(red: true);
      await ctrl(pc).cargado;
      ctrl(pc).registrarNuevoGasto(
          concepto: 'Practica', categoria: CategoriaGasto.values.first, montoCentavos: 100);
      await ctrl(pc).sincronizarConServidorDoyang();
      final tablet = abrir(red: true, en: AlmacenMemoriaDoyang(), prefijo: 'TAB1');
      await ctrl(tablet).sincronizarConServidorDoyang();
      expect(await ctrl(pc).empezarSinDatosDeEjemplo('Real'), isNull);
      ctrl(pc).crearExamen(titulo: 'Jueves', fechaIso: '2099-12-17', sinodal: 'S');
      await ctrl(pc).sincronizarConServidorDoyang();
      expect(servidor.estado!['convocatoriasExamen'], hasLength(1));
      // La vuelta automatica de la tablet, sin que nadie la toque.
      await ctrl(tablet).sincronizarConServidorDoyang(silencioso: true);
      expect(servidor.estado!['alumnos'], isEmpty, reason: 'regresaron los de ejemplo');
      expect((servidor.estado!['convocatoriasExamen'] as List).single['titulo'], 'Jueves');
    });

    test('dos aparatos que dan de alta a la vez no se enciman alumnos', () async {
      final pc = abrir(red: true);
      await ctrl(pc).cargado;
      await ctrl(pc).empezarSinDatosDeEjemplo('Real');
      await ctrl(pc).sincronizarConServidorDoyang();
      final tablet = abrir(red: true, en: AlmacenMemoriaDoyang(), prefijo: 'TAB1');
      await ctrl(tablet).sincronizarConServidorDoyang();
      expect(estado(tablet).motor.alumnos, isEmpty);
      alta(pc, 'Pepe');
      alta(tablet, 'Lupe');
      await ctrl(pc).sincronizarConServidorDoyang();
      await ctrl(tablet).sincronizarConServidorDoyang();
      await ctrl(pc).sincronizarConServidorDoyang();
      expect(estado(pc).motor.alumnos.map((a) => a.nombre).toSet(), <String>{'Pepe', 'Lupe'});
    });
  });

  testWidgets('academia vacia: ninguna pantalla ni rol truena', (t) async {
    final c = abrir(inicio: true);
    await ctrl(c).cargado;
    expect(await ctrl(c).empezarSinDatosDeEjemplo('Real'), isNull);
    for (final tam in <Size>[const Size(1366, 900), const Size(800, 1280), const Size(360, 740)]) {
      await montar(t, c, tam);
      expect(t.takeException(), isNull, reason: 'inicio $tam');
      for (final rol in RolUsuario.values) {
        ctrl(c).salirDeInicio();
        ctrl(c).cambiarRolActivo(rol);
        for (var i = 0; i < 6; i++) {
          ctrl(c)
            ..cambiarSeccionRecepcion(i)
            ..cambiarPestanaPadre(i % 4);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$rol $i $tam');
        }
        if (k('nav-tatami-2').evaluate().isNotEmpty) {
          await tocar(t, k('nav-tatami-2'));
      await tocar(t, k('btn-modo-evaluar-tatami'));
          expect(t.takeException(), isNull, reason: 'evaluar $tam');
        }
      }
      ctrl(c).irAInicio();
      await t.pumpAndSettle();
    }
  });

  group('Doble toque', () {
    for (final ms in <int>[0, 16, 60, 120]) {
      testWidgets('crear examen ($ms ms)', (t) async {
        final c = abrir();
        await ctrl(c).cargado;
        ctrl(c).cambiarSeccionRecepcion(2);
        await montar(t, c);
        final antes = estado(c).motor.convocatoriasExamen.length;
        await tocar(t, k('examen-nuevo'));
        await t.enterText(k('nuevo-examen-titulo'), 'Uno');
        await t.enterText(k('nuevo-examen-sinodal'), 'S');
        await t.enterText(k('nuevo-examen-fecha'), '2099-12-17');
        await t.pumpAndSettle();
        final p = t.getCenter(k('nuevo-examen-crear'));
        await t.tapAt(p);
        if (ms > 0) await t.pump(Duration(milliseconds: ms));
        await t.tapAt(p);
        await t.pumpAndSettle();
        expect(estado(c).motor.convocatoriasExamen.length - antes, 1);
        expect(k('examen-nuevo'), findsOneWidget, reason: 'se cerro la pantalla de atras');
      });

      testWidgets('inscribir ($ms ms)', (t) async {
        final c = abrir();
        await ctrl(c).cargado;
        ctrl(c).cambiarSeccionRecepcion(2);
        await montar(t, c);
        await tocar(t, k('btn-inscribir-examen-alumno-mateo'));
        await tocar(t, k('inscribir-autorizacion'));
        final p = t.getCenter(k('inscribir-confirmar'));
        await t.tapAt(p);
        if (ms > 0) await t.pump(Duration(milliseconds: ms));
        await t.tapAt(p);
        await t.pumpAndSettle();
        expect(estado(c).motor.inscripcionesExamen, hasLength(1));
        expect(estado(c).avisoError, isNull);
        expect(k('examen-nuevo'), findsOneWidget, reason: 'se cerro la pantalla de atras');
      });

      testWidgets('cobrar examen ($ms ms)', (t) async {
        final c = abrir();
        await ctrl(c).cargado;
        inscribir(c, 'conv-invierno-2026', 'alumno-mateo');
        ctrl(c).cambiarSeccionRecepcion(2);
        await montar(t, c);
        await t.ensureVisible(k('btn-pagar-examen-alumno-mateo'));
        await t.pumpAndSettle();
        final p = t.getCenter(k('btn-pagar-examen-alumno-mateo'));
        final antes = estado(c).motor.tickets.length;
        await t.tapAt(p);
        if (ms > 0) await t.pump(Duration(milliseconds: ms));
        await t.tapAt(p);
        await t.pumpAndSettle();
        expect(estado(c).motor.tickets.length - antes, 1);
        expect(estado(c).avisoError, isNull, reason: 'cobro hecho pero avisa error');
        expect(estado(c).motor.inscripcionesExamen.single.evaluacionOpcional, isNull,
            reason: 'el segundo toque cayo en "Aprobar y promover cinta"');
        expect(
          estado(c).motor.obtenerAlumnoPorId('alumno-mateo').gradoActualId,
          'grado-6-kup',
        );
      });
    }
  });

  group('Dos examenes', () {
    Future<(ProviderContainer, String, String)> dos() async {
      final c = abrir();
      await ctrl(c).cargado;
      final hoy = hoyIso();
      final a = ctrl(c).crearExamen(titulo: 'Manana', fechaIso: hoy, sinodal: 'SA').id!;
      final b = ctrl(c).crearExamen(titulo: 'Tarde', fechaIso: hoy, sinodal: 'SB').id!;
      for (final id in <String>[a, b]) {
        ctrl(c).organizarBloquesExamen(convocatoriaId: id, bloques: <BloqueExamen>[
          BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
        ]);
      }
      return (c, a, b);
    }

    testWidgets('recepcion: lo que se hace cae en el examen elegido', (t) async {
      final (c, _, b) = await dos();
      ctrl(c).cambiarSeccionRecepcion(2);
      await montar(t, c);
      await tocar(t, k('examen-elegir-$b'));
      await tocar(t, k('btn-inscribir-examen-alumno-mateo'));
      expect(find.textContaining('en Tarde'), findsOneWidget);
      await tocar(t, k('inscribir-autorizacion'));
      await tocar(t, k('inscribir-confirmar'));
      await tocar(t, k('examen-todos-al-1'));
      final insc = estado(c).motor.inscripcionesExamen.single;
      expect(insc.convocatoriaId, b);
      expect(insc.numeroOpcional, 101);
      await tocar(t, k('examen-qr-sinodal'));
      expect(find.widgetWithText(TextField, 'SB'), findsOneWidget);
    });

    testWidgets('instructor: puede llegar al segundo examen del mismo dia', (t) async {
      final (c, _, b) = await dos();
      final insc = inscribir(c, b, 'alumno-mateo');
      ctrl(c).asignarBloqueExamen(
          convocatoriaId: b, bloque: 1, inscripcionIdsEnOrden: <String>[insc.id]);
      ctrl(c).cambiarRolActivo(RolUsuario.instructor);
      await montar(t, c, const Size(800, 1280));
      await tocar(t, k('nav-tatami-2'));
      await tocar(t, k('btn-modo-evaluar-tatami'));
      expect(find.textContaining('Tarde'), findsWidgets);
    });
  });

  testWidgets('alumno inscrito y dado de baja: pantallas y firma siguen', (t) async {
    final c = abrir();
    await ctrl(c).cargado;
    final ex = ctrl(c).crearExamen(titulo: 'Hoy', fechaIso: hoyIso(), sinodal: 'S').id!;
    ctrl(c).organizarBloquesExamen(convocatoriaId: ex, bloques: <BloqueExamen>[
      BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
    ]);
    final insc = inscribir(c, ex, 'alumno-mateo');
    ctrl(c).asignarBloqueExamen(
        convocatoriaId: ex, bloque: 1, inscripcionIdsEnOrden: <String>[insc.id]);
    ctrl(c).ejecutarBajaArco(tutorId: 'tutor-laura');
    expect(estado(c).avisoError, isNull);
    ctrl(c).cambiarSeccionRecepcion(2);
    await montar(t, c);
    expect(t.takeException(), isNull);
    await ctrl(c).cambiarFiltro(t, k);
    ctrl(c).cambiarRolActivo(RolUsuario.instructor);
    await t.pumpAndSettle();
    await tocar(t, k('nav-tatami-2'));
      await tocar(t, k('btn-modo-evaluar-tatami'));
    expect(t.takeException(), isNull);
    // Dado de baja: no se le puede calificar, asi que no debe salir como pendiente.
    expect(find.textContaining('REGISTRO CANCELADO'), findsNothing);
  });

  testWidgets('el corte del día solo suma lo de hoy', (t) async {
    final c = abrir();
    await ctrl(c).cargado;
    ctrl(c).cambiarSeccionRecepcion(0);
    final motor = estado(c).motor;
    // El ejemplo trae un cobro de noviembre, que no es de hoy.
    expect(motor.calcularCorteCaja().totalCobradoCentavos, greaterThan(0));
    await montar(t, c);
    expect(find.text('0 / 0'), findsOneWidget);
  });

  test('reabrir a medias conserva examen, bloques, inscripcion y numero', () async {
    final c = abrir();
    await ctrl(c).cargado;
    await ctrl(c).empezarSinDatosDeEjemplo('Real');
    alta(c, 'Pepe');
    final ex = ctrl(c).crearExamen(titulo: 'Hoy', fechaIso: hoyIso(), sinodal: 'S').id!;
    ctrl(c).organizarBloquesExamen(convocatoriaId: ex, bloques: <BloqueExamen>[
      BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
    ]);
    final insc = inscribir(c, ex, estado(c).motor.alumnos.single.id);
    ctrl(c).asignarBloqueExamen(
        convocatoriaId: ex, bloque: 1, inscripcionIdsEnOrden: <String>[insc.id]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final otra = abrir();
    await ctrl(otra).cargado;
    final m = estado(otra).motor;
    expect(m.tieneDatosDeEjemplo, isFalse);
    expect(m.examenVigente(hoyIso())!.id, ex);
    expect(m.inscripcionesExamen.single.numeroOpcional, 101);
    final nuevo = ctrl(otra).crearExamen(titulo: 'Otro', fechaIso: hoyIso(), sinodal: 'S').id!;
    expect(nuevo, isNot(ex));
  });
}

extension on ControladorDoyang {
  Future<void> cambiarFiltro(WidgetTester t, Finder Function(String) k) async {
    for (final f in <String>['todos', 'elegibles', 'inscritos', 'pendientes_pago']) {
      actualizarFiltroExamenes(f);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: f);
    }
  }
}
