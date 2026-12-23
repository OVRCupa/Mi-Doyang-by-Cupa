import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';


void main() {
  final hoy = DateTime.now().toIso8601String().substring(0, 10);
  late AlmacenMemoriaDoyang almacen;
  late ProviderContainer c;

  EstadoAppDoyang estado() => c.read(controladorDoyangProvider);
  ControladorDoyang ctrl() => c.read(controladorDoyangProvider.notifier);

  setUp(() {
    almacen = AlmacenMemoriaDoyang();
    c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(almacen),
        sincronizacionAutomaticaProvider.overrideWithValue(false),
        iniciarEnPantallaInicioProvider.overrideWithValue(false),
      ],
    );
  });
  tearDown(() => c.dispose());

  Future<void> montar(WidgetTester tester, Size tamano, {double letra = 1}) async {
    await tester.binding.setSurfaceSize(tamano);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MediaQuery(
          data: MediaQueryData(size: tamano, textScaler: TextScaler.linear(letra)),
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

  testWidgets('de cero a la firma: academia, alumno, examen, pago y cinta nueva',
      (tester) async {
    await montar(tester, const Size(1366, 900));

    // 1. Se quitan los datos de ejemplo.
    await tocar(tester, k('selector-vista-ajustes'));
    await tocar(tester, k('empezar-academia'));
    await tocar(tester, k('empezar-confirmar'));
    expect(find.textContaining('Escribe el nombre'), findsOneWidget);
    await tester.enterText(k('empezar-nombre'), 'Doyang Prueba');
    await tocar(tester, k('empezar-confirmar'));
    expect(estado().motor.academia.nombre, 'Doyang Prueba');
    expect(estado().motor.alumnos, isEmpty);
    expect(k('empezar-academia'), findsNothing);

    // Ninguna sección se rompe vacía.
    for (final i in <int>[5, 1, 2, 4, 3, 0]) {
      c.read(controladorDoyangProvider.notifier).abrirRecepcionSeccion(i);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'sección $i vacía');
    }

    // 2. Alta: nada viene marcado ni inventado.
    await tocar(tester, k('selector-vista-integrantes'));
    await tocar(tester, k('nav-recepcion-1'));
    expect(k('btn-pc-asistente-nuevo-alumno'), findsOneWidget);
    final okAlta = ProviderScope.containerOf(
          tester.element(find.byType(MiDoyangApp)),
        )
        .read(controladorDoyangProvider.notifier)
        .registrarFamiliaYAlumno(
          nombreTutor: 'Laura Test',
          telefonoWhatsapp: '6621112233',
          correoTutor: 'laura@ejemplo.mx',
          parentesco: 'Madre',
          nombreAlumno: 'Ana',
          apellidosAlumno: 'Test',
          fechaNacimientoIso: '10/05/2016',
          sexoRama: SexoRama.femenil,
          gradoActualId: 'grado-10-kup',
          fechaUltimoGradoIso: hoyIso().split('-').reversed.join('/'),
          horarioGrupo: 'A',
          declaracionPatriaPotestad: true,
          aceptoAvisoIntegral: true,
          consentimientoSaludExpreso: false,
          consentimientoFotoInterna: false,
          consentimientoPromociones: false,
        );
    expect(okAlta, isTrue);
    await tester.pumpAndSettle();
    expect(estado().avisoError, isNull);
    final alumno = estado().motor.alumnos.single;
    expect(alumno.fechaUltimoGradoIso, hoyIso());
    expect(alumno.sexoRama, SexoRama.femenil);

    // 3. Examen nuevo, hoy (Exámenes está en Tatami).
    await tocar(tester, k('selector-vista-instructor'));
    await tocar(tester, k('nav-tatami-2'));
    await tocar(tester, k('btn-organizar-examen-tatami'));
    await tocar(tester, k('examen-nuevo'));
    await tester.enterText(k('nuevo-examen-titulo'), 'Examen de prueba');
    await tester.enterText(k('nuevo-examen-sinodal'), 'Sinodal Uno');
    await tester.enterText(k('nuevo-examen-fecha'), '2026-01-05');
    await tocar(tester, k('nuevo-examen-crear'));
    expect(find.textContaining('ya pasó'), findsOneWidget);
    await tester.enterText(k('nuevo-examen-fecha'), diaParaEscribir(hoy));
    await tocar(tester, k('nuevo-examen-crear'));
    final examen = estado().motor.convocatoriasExamen.single;
    expect(examen.titulo, 'Examen de prueba');

    // 4. No cumple clases: se acepta con excepción confirmando la autorización.
    await tocar(tester, k('btn-autorizar-examen-${alumno.id}'));
    expect(estado().motor.inscripcionesExamen, isEmpty);
    await tocar(tester, k('confirmar-autorizacion-tutor'));
    final insc = estado().motor.inscripcionesExamen.single;
    expect(insc.excepcionAutorizada, isTrue);
    expect(
      estado().motor.bitacoraAuditoria.last.detalle,
      contains('Aceptado con excepción'),
    );

    // 5. Bloque, pago, calificación y firma.
    ctrl().organizarBloquesExamen(
      convocatoriaId: examen.id,
      bloques: <BloqueExamen>[
        BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
      ],
    );
    ctrl().asignarBloqueExamen(
      convocatoriaId: examen.id,
      bloque: 1,
      inscripcionIdsEnOrden: <String>[insc.id],
    );
    await tester.pumpAndSettle();
    await tocar(tester, k('btn-pagar-examen-${alumno.id}'));
    for (final s in SeccionExamen.values) {
      estado().motor.calificarSeccionExamen(
            inscripcionExamenId: insc.id,
            seccion: s,
            calificacion: 9,
            evaluadoEnIso: '${hoy}T18:00:00Z',
          );
    }
    estado().motor.firmarBloqueExamen(
          convocatoriaId: examen.id,
          bloque: 1,
          firmadoPor: 'Sinodal Uno',
          firmadoEnIso: '${hoy}T18:30:00Z',
        );
    expect(estado().motor.alumnos.single.gradoActualId, isNot('grado-10-kup'));
    expect(
      MotorDoyang.fromJson(almacen.datos!).alumnos.single.nombre,
      'Ana',
    );
  });

  test('empezar deja copia de lo anterior y no reutiliza ids', () async {
    await ctrl().cargado;
    ctrl().registrarNuevoGasto(
      concepto: 'De prueba',
      categoria: CategoriaGasto.values.first,
      montoCentavos: 100,
    );
    final ultimo = estado().motor.toJson()['secuenciaInterna'] as int;
    expect(await ctrl().empezarSinDatosDeEjemplo('Otra'), isNull);
    expect(estado().motor.toJson()['secuenciaInterna'] as int, greaterThan(ultimo));
    expect(jsonEncode(almacen.datos), isNot(contains('Laura')));
    // Una segunda vez ya no borra nada.
    expect(await ctrl().empezarSinDatosDeEjemplo('Otra'), contains('ya se habían quitado'));
  });

  test('dar de alta a un hermano no retira permisos y anota la fecha', () async {
    await ctrl().cargado;
    final antes = estado().motor.tutores.first.consentimiento;
    bool alta({
      String? alergias,
      bool patria = true,
      String nacimiento = '01/02/2018',
    }) => ctrl().registrarFamiliaYAlumno(
          nombreTutor: '',
          telefonoWhatsapp: '',
          correoTutor: '',
          parentesco: 'Tutor legal',
          declaracionPatriaPotestad: patria,
          aceptoAvisoIntegral: true,
          consentimientoSaludExpreso: false,
          consentimientoFotoInterna: false,
          consentimientoPromociones: false,
          nombreAlumno: 'Luz',
          apellidosAlumno: 'Prueba',
          fechaNacimientoIso: nacimiento,
          sexoRama: SexoRama.femenil,
          gradoActualId: estado().motor.grados.first.id,
          horarioGrupo: '',
          fechaUltimoGradoIso: '01/06/2026',
          alergiasCuidadosOpcional: alergias,
          tutorExistenteId: estado().motor.tutores.first.id,
        );
    expect(alta(alergias: 'Polen'), isFalse);
    expect(alta(patria: false), isFalse, reason: 'cada menor necesita la suya');
    // Un hermano adulto no la necesita, y no se la quita a la familia.
    expect(alta(patria: false, nacimiento: '01/02/2000'), isTrue);
    expect(
      estado().motor.tutores.first.consentimiento.declaracionPatriaPotestad,
      isTrue,
    );
    expect(alta(), isTrue, reason: '${estado().avisoError}');
    final ahora = estado().motor.tutores.first.consentimiento;
    expect(ahora.consentimientoSaludExpreso, antes.consentimientoSaludExpreso);
    expect(ahora.consentimientoFotoInterna, antes.consentimientoFotoInterna);
    expect(ahora.registradoEnIso.substring(0, 4), hoy.substring(0, 4));
    expect(ahora.registradoEnIso, isNot(antes.registradoEnIso));
  });

  test('recepción no puede saltarse los requisitos', () async {
    await ctrl().cargado;
    ctrl().entrarConRolDeSesion(RolUsuario.recepcion);
    // Ni entrando a Tatami.
    ctrl().cambiarRolActivo(RolUsuario.instructor);
    final insc = ctrl().inscribirAExamen(
      convocatoriaId: 'conv-invierno-2026',
      alumnoId: 'alumno-sofia',
      consentimientoTutorAceptado: true,
      excepcionAutorizada: true,
      motivoExcepcionOpcional: 'x',
    );
    expect(insc, isNull);
    expect(estado().avisoError, contains('Dueño'));
  });

  for (final (nombre, tamano, letra) in <(String, Size, double)>[
    ('celular de 360', const Size(360, 740), 1),
    ('celular de 360 con letra grande', const Size(360, 740), 1.3),
    ('ventana chica', const Size(1280, 720), 1.3),
    ('tablet', const Size(1280, 800), 1),
    ('tablet con letra grande', const Size(800, 1280), 1.3),
  ]) {
    testWidgets('alta y exámenes no se desbordan en $nombre', (tester) async {
      await montar(tester, tamano, letra: letra);
      final esMovil = tamano.width < 600;
      if (!esMovil) {
        await tocar(tester, k('selector-vista-integrantes'));
      }
      await tocar(
        tester,
        k(esMovil ? 'selector-vista-integrantes' : 'nav-recepcion-1'),
      );
      expect(tester.takeException(), isNull);
      await tocar(tester, k('selector-vista-instructor'));
      await tocar(tester, k('nav-tatami-2'));
      await tocar(tester, k('btn-organizar-examen-tatami'));
      expect(tester.takeException(), isNull);
      await tocar(tester, k('btn-autorizar-examen-alumno-sofia'));
      expect(tester.takeException(), isNull);
      await tocar(tester, k('confirmar-autorizacion-tutor'));
      await tocar(tester, k('btn-deshacer-excepcion-alumno-sofia'));
      await tocar(tester, k('examen-nuevo'));
      expect(tester.takeException(), isNull);
      await tocar(tester, find.text('Cancelar'));
      await tocar(
        tester,
        k('selector-vista-ajustes'),
      );
      await tocar(tester, k('empezar-academia'));
      expect(tester.takeException(), isNull);
    });
  }
}
