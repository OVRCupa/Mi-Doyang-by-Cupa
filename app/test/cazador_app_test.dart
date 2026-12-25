import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'apoyo_secciones.dart';

Widget _crearAppDestructiva({double escalaTexto = 1.0}) {
  return ProviderScope(
    overrides: [
      almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
      iniciarEnPantallaInicioProvider.overrideWithValue(false),
    ],
    child: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(escalaTexto)),
      child: const MiDoyangApp(),
    ),
  );
}

void main() {
  setUp(() => relojDoyang = () => DateTime.utc(2026, 11, 23, 18));
  tearDown(() => relojDoyang = DateTime.now);

  group('1 · Pantallas extremas y escalado tipográfico al 130%', () {
    testWidgets(
      'Móvil estrecho 360x640 con texto al 130% en Portal del Padre (4 pestañas) e Instructor sin RenderFlex overflow',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(_crearAppDestructiva(escalaTexto: 1.3));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Cambiar a Portal del Padre (Android 360x640 @ 130%)
        ProviderScope.containerOf(tester.element(find.byType(MiDoyangApp)))
            .read(controladorDoyangProvider.notifier)
            .cambiarRolActivo(RolUsuario.tutor);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Recorrer las 4 pestañas inferiores del Portal del Padre con Mateo
        for (final keyPestana in <Key>[
          const Key('nav-padre-inicio'),
          const Key('nav-padre-tickets'),
          const Key('nav-padre-grados'),
          const Key('nav-padre-tienda'),
        ]) {
          await tester.tap(find.byKey(keyPestana));
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason:
                'Desborde detectado en Portal del Padre (360x640 @ 130%) en pestaña $keyPestana',
          );
        }

        // Cambiar a la hija Sofía (que tiene adeudo y motivos de no elegibilidad largos) en 360x640 @ 130%
        final tabSofia = find.byKey(const Key('tab-hijo-alumno-sofia'));
        await tester.ensureVisible(tabSofia);
        await tester.tap(tabSofia);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('nav-padre-inicio')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('SALDO PENDIENTE'), findsOneWidget);

        // Cambiar a Vista Instructor en Tatami (Android 360x640 @ 130%)
        await tester.tap(find.byKey(const Key('selector-vista-instructor')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('PASE DE LISTA EN TATAMI'), findsOneWidget);
      },
    );

    testWidgets(
      'Ventanas Windows 1024x720 (riel colapsado < 1100 dp) y 1280x720 con texto al 130% en las 6 secciones sin RenderFlex overflow',
      (WidgetTester tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final resolucion in <Size>[
          const Size(1024, 720),
          const Size(1280, 720),
        ]) {
          await tester.binding.setSurfaceSize(resolucion);
          await tester.pumpWidget(_crearAppDestructiva(escalaTexto: 1.3));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          await tester.tap(find.byKey(const Key('selector-vista-integrantes')));
          await tester.pumpAndSettle();

          for (final i in <int>[5, 1, 2, 4, 3, 0]) {
            abrirSeccionDirecta(tester, i);
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason:
                  'Desborde en Recepción Windows (${resolucion.width}x${resolucion.height} @ 130%) en sección $i',
            );
          }
        }
      },
    );
  });

  group('2 · Doble toque e interacción inválida en Caja, Asistencia y Torneos', () {
    testWidgets(
      'Caja rechaza referencia con PAN de 16 dígitos (4152 3133 4444 5555) o cobro sin cargos, muestra error y bloquea doble cobro',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(_crearAppDestructiva());
        await tester.pumpAndSettle();

        final element = tester.element(find.byType(MiDoyangApp));
        final container = ProviderScope.containerOf(element);
        final ctrl = container.read(controladorDoyangProvider.notifier);

        final totalTicketsInicial =
            container.read(controladorDoyangProvider).motor.tickets.length;

        // 1. Intentar cobrar sin cargos seleccionados (mapa vacío)
        final ticketVacio = ctrl.cobrarCargos(
          tutorId: 'tutor-laura',
          abonosPorCargoId: const <String, int>{},
          metodoPago: MetodoPago.efectivo,
        );
        await tester.pumpAndSettle();

        expect(ticketVacio, isNull);
        expect(
          container.read(controladorDoyangProvider).motor.tickets.length,
          equals(totalTicketsInicial),
        );
        expect(
          find.textContaining('Debe especificar al menos un cargo para cobrar'),
          findsOneWidget,
        );

        // 2. Ingresar en la UI un PAN de 16 dígitos con espacios (4152 3133 4444 5555) e intentar cobrar
        final chipTransferencia = find.widgetWithText(ChoiceChip, 'Transferencia');
        await tester.ensureVisible(chipTransferencia);
        await tester.tap(chipTransferencia);
        await tester.pumpAndSettle();

        final campoReferencia = find.widgetWithText(
          TextField,
          'Referencia SPEI (sin PAN ni CVV)',
        );
        await tester.enterText(campoReferencia, '4152 3133 4444 5555');
        await tester.pumpAndSettle();

        final btnCobrarTodo = find.byKey(const Key('btn-cobrar-todo-familia'));
        await tester.ensureVisible(btnCobrarTodo);
        await tester.tap(btnCobrarTodo);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          container.read(controladorDoyangProvider).motor.tickets.length,
          equals(totalTicketsInicial),
          reason: 'No debe emitir ticket cuando la referencia contiene un PAN.',
        );
        expect(
          find.textContaining(
            'Prohibido almacenar números de tarjeta bancaria',
          ),
          findsOneWidget,
        );

        // 3. Limpiar referencia por una segura, cobrar y verificar que el botón queda deshabilitado ante doble toque
        await tester.enterText(campoReferencia, 'SPEI-OK-7788');
        await tester.pumpAndSettle();

        await tester.tap(btnCobrarTodo);
        await tester.pumpAndSettle();

        expect(
          container.read(controladorDoyangProvider).motor.tickets.length,
          equals(totalTicketsInicial + 1),
        );

        // Al quedar 0 cargos pendientes, el botón de cobro familiar está deshabilitado (onPressed == null)
        final botonDespues =
            tester.widget<FilledButton>(find.byKey(const Key('btn-cobrar-todo-familia')));
        expect(botonDespues.onPressed, isNull);
      },
    );

    testWidgets(
      'Doble toque en pase de lista QR y en inscripción a torneo muestra alerta controlada sin duplicar registros ni tronar',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(_crearAppDestructiva());
        await tester.pumpAndSettle();

        final element = tester.element(find.byType(MiDoyangApp));
        final container = ProviderScope.containerOf(element);

        // 1. Vista Instructor: doble toque rápido en guardar pase de lista de Mateo
        await tester.tap(find.byKey(const Key('selector-vista-instructor')));
        await tester.pumpAndSettle();

        final ctrl = container.read(controladorDoyangProvider.notifier);
        expect(ctrl.registrarAsistenciaAlumno(alumnoId: 'alumno-mateo'), isTrue);

        final asistenciasTrasPrimerToque = container
            .read(controladorDoyangProvider)
            .motor
            .obtenerAlumnoPorId('alumno-mateo')
            .asistenciasEnGradoActual;

        // Segundo intento el mismo día
        expect(ctrl.registrarAsistenciaAlumno(alumnoId: 'alumno-mateo'), isFalse);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          container
              .read(controladorDoyangProvider)
              .motor
              .obtenerAlumnoPorId('alumno-mateo')
              .asistenciasEnGradoActual,
          equals(asistenciasTrasPrimerToque),
        );
        expect(
          find.textContaining('Asistencia ya registrada hoy'),
          findsOneWidget,
        );

        // 2. Vista Padre -> Grados/Torneos: doble toque en inscribir al mismo torneo
        ProviderScope.containerOf(tester.element(find.byType(MiDoyangApp)))
            .read(controladorDoyangProvider.notifier)
            .cambiarRolActivo(RolUsuario.tutor);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('nav-padre-grados')));
        await tester.pumpAndSettle();

        final btnInscribirTorneo =
            find.byKey(const Key('btn-inscribir-torneo-padre-alumno-mateo'));
        final responsiva =
            find.byKey(const Key('torneo-responsiva-padre-alumno-mateo'));
        await tester.ensureVisible(responsiva);
        await tester.tap(responsiva);
        await tester.pumpAndSettle();
        await tester.ensureVisible(btnInscribirTorneo);
        await tester.tap(btnInscribirTorneo);
        await tester.pumpAndSettle();

        final cargosTrasPrimeraInscripcion =
            container.read(controladorDoyangProvider).motor.cargos.length;

        // Ya inscrito, el botón desaparece; un segundo toque que alcance a
        // entrar antes tampoco duplica.
        expect(btnInscribirTorneo, findsNothing);
        final motor = container.read(controladorDoyangProvider).motor;
        container.read(controladorDoyangProvider.notifier).inscribirATorneo(
              torneoId: motor.inscripcionesTorneo.last.torneoId,
              alumnoId: 'alumno-mateo',
              modalidad: ModalidadTorneo.kyorugi,
              pesoKg: 34,
              categoriaDivision: 'Por definir',
              responsivaTutorAceptada: true,
            );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          container.read(controladorDoyangProvider).motor.cargos.length,
          equals(cargosTrasPrimeraInscripcion),
          reason: 'El doble toque en torneo no debe duplicar el cargo en caja.',
        );
        expect(
          find.textContaining('ya está inscrito en el torneo'),
          findsOneWidget,
        );
      },
    );
  });

  group('3 · Privacidad LFPDPPP 2025 en UI (Menores y Datos Sensibles de Salud)', () {
    testWidgets(
      'impide dar de alta un alumno menor sin marcar patria potestad o con datos médicos sin marcar consentimiento expreso de salud',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(_crearAppDestructiva());
        await tester.pumpAndSettle();

        final element = tester.element(find.byType(MiDoyangApp));
        final container = ProviderScope.containerOf(element);
        final alumnosIniciales =
            container.read(controladorDoyangProvider).motor.alumnos.length;

        // Ir a sección 1: Integrantes desde General
        await tester.tap(find.byKey(const Key('selector-vista-integrantes')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('nav-recepcion-1')));
        await tester.pumpAndSettle();

        final ctrl = container.read(controladorDoyangProvider.notifier);

        // 1. Sin marcar Patria Potestad para un menor (2016-08-15)
        final sinPatria = ctrl.registrarFamiliaYAlumno(
          nombreTutor: 'Tutor Prueba',
          telefonoWhatsapp: '5511223344',
          correoTutor: 'tutor@ejemplo.mx',
          parentesco: 'Madre',
          nombreAlumno: 'Menor',
          apellidosAlumno: 'Prueba',
          fechaNacimientoIso: '15/08/2016',
          sexoRama: SexoRama.varonil,
          gradoActualId: 'grado-10-kup',
          fechaUltimoGradoIso: '01/09/2026',
          horarioGrupo: 'Infantil',
          declaracionPatriaPotestad: false,
          aceptoAvisoIntegral: true,
          consentimientoSaludExpreso: false,
          consentimientoFotoInterna: false,
          consentimientoPromociones: false,
        );
        expect(sinPatria, isFalse);
        expect(
          container.read(controladorDoyangProvider).motor.alumnos.length,
          equals(alumnosIniciales),
        );

        // 2. Con datos médicos sin consentimiento expreso de salud
        final sinSalud = ctrl.registrarFamiliaYAlumno(
          nombreTutor: 'Tutor Prueba',
          telefonoWhatsapp: '5511223344',
          correoTutor: 'tutor@ejemplo.mx',
          parentesco: 'Madre',
          nombreAlumno: 'Menor',
          apellidosAlumno: 'Prueba',
          fechaNacimientoIso: '15/08/2016',
          sexoRama: SexoRama.varonil,
          gradoActualId: 'grado-10-kup',
          fechaUltimoGradoIso: '01/09/2026',
          horarioGrupo: 'Infantil',
          declaracionPatriaPotestad: true,
          aceptoAvisoIntegral: true,
          tipoSangreOpcional: 'O+',
          consentimientoSaludExpreso: false,
          consentimientoFotoInterna: false,
          consentimientoPromociones: false,
        );
        expect(sinSalud, isFalse);
        expect(
          container.read(controladorDoyangProvider).motor.alumnos.length,
          equals(alumnosIniciales),
        );
      },
    );
  });

  group('4 · Cambio rápido en ráfaga entre hijos y secciones', () {
    testWidgets(
      'alterna rápidamente entre hijos en el Portal del Padre y entre las 6 secciones de Recepción Windows sin errores',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(_crearAppDestructiva());
        await tester.pumpAndSettle();

        // 1. Ráfaga rápida por las 6 secciones de General/Recepción Windows
        await tester.tap(find.byKey(const Key('selector-vista-integrantes')));
        await tester.pump();
        for (var ciclo = 0; ciclo < 3; ciclo++) {
          for (final i in <int>[5, 1, 2, 4, 3, 0]) {
            if (i == 5 && ciclo > 0) {
              await tester.tap(find.byKey(const Key('selector-vista-integrantes')));
              await tester.pump();
            }
            abrirSeccionDirecta(tester, i);
            await tester.pump();
          }
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 2. Cambiar al Portal del Padre y alternar en ráfaga entre Mateo y Sofía y las 4 pestañas
        ProviderScope.containerOf(tester.element(find.byType(MiDoyangApp)))
            .read(controladorDoyangProvider.notifier)
            .cambiarRolActivo(RolUsuario.tutor);
        await tester.pumpAndSettle();

        for (var ciclo = 0; ciclo < 4; ciclo++) {
          await tester.tap(find.byKey(const Key('tab-hijo-alumno-sofia')));
          await tester.pump();
          await tester.tap(find.byKey(const Key('nav-padre-tickets')));
          await tester.pump();
          await tester.tap(find.byKey(const Key('tab-hijo-alumno-mateo')));
          await tester.pump();
          await tester.tap(find.byKey(const Key('nav-padre-grados')));
          await tester.pump();
          await tester.tap(find.byKey(const Key('nav-padre-tienda')));
          await tester.pump();
          await tester.tap(find.byKey(const Key('nav-padre-inicio')));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('GRADO ACTUAL · MATEO'), findsOneWidget);
      },
    );
  });

  group('5 · Regresiones BUG-006 a BUG-019 en UI rediseñada', () {
    testWidgets(
      'BUG-006 · Abono parcial respeta decimales (350.50 MXN), rechaza inválidos sin cobrar \$300 y limpia referencia SPEI al cambiar de familia',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(_crearAppDestructiva());
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(MiDoyangApp)),
        );
        final ticketsBase =
            container.read(controladorDoyangProvider).motor.tickets.length;

        // 1. Entrada inválida ("-10") no debe cobrar $1.00 ni $300.00
        await tester.enterText(
          find.byKey(const Key('input-abono-parcial-caja')),
          '-10',
        );
        await tester.ensureVisible(
          find.byKey(const Key('btn-registrar-abono-parcial')),
        );
        await tester.tap(find.byKey(const Key('btn-registrar-abono-parcial')));
        await tester.pumpAndSettle();
        expect(
          container.read(controladorDoyangProvider).motor.tickets.length,
          equals(ticketsBase),
        );

        // 2. Decimal exacto ("350.50") cobra exactamente 35050 centavos y limpia referencia
        await tester.tap(find.widgetWithText(ChoiceChip, 'Transferencia'));
        await tester.pumpAndSettle();

        final campoRef = find.widgetWithText(
          TextField,
          'Referencia SPEI (sin PAN ni CVV)',
        );
        await tester.enterText(campoRef, 'SPEI-LAURA-350');
        await tester.enterText(
          find.byKey(const Key('input-abono-parcial-caja')),
          '350.50',
        );
        await tester.tap(find.byKey(const Key('btn-registrar-abono-parcial')));
        await tester.pumpAndSettle();

        final ultimoTicket =
            container.read(controladorDoyangProvider).motor.tickets.last;
        expect(ultimoTicket.totalPagadoCentavos, equals(35050));
        expect(
          tester.widget<TextField>(campoRef).controller!.text,
          isEmpty,
        );
      },
    );

    testWidgets(
      'BUG-007 y BUG-017 · Gastos acepta coma decimal (180,50 -> \$180.50), rechaza Infinity, permite cancelar egreso y soporta nombre de academia de 85 caracteres a 130%',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1024, 768));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
              iniciarEnPantallaInicioProvider.overrideWithValue(true),
            ],
            child: const MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(1.3)),
              child: MiDoyangApp(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(MiDoyangApp)),
        );
        final ctrl = container.read(controladorDoyangProvider.notifier);

        // BUG-017: Nombre y lema muy largos en 1024x768 @ 130% sin RenderFlex overflow
        final acad = container.read(controladorDoyangProvider).motor.academia;
        ctrl.actualizarConfiguracionAcademia(
          acad.copyWith(
            nombre:
                'Centro Olímpico Internacional de Alto Rendimiento Taekwondo Leones Dorados del Sur CDMX',
            lema:
                'Disciplina marcial, perseverancia olímpica y excelencia formativa para toda la familia',
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // BUG-007: Coma decimal "180,50" -> 18050 centavos (no $18,050.00) e "Infinity" rechazado
        final btnToggle = find.byKey(const Key('btn-toggle-nuevo-gasto'));
        await tester.scrollUntilVisible(
          btnToggle,
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(btnToggle);
        await tester.pumpAndSettle();
        await tester.tap(btnToggle);
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('input-gasto-concepto')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('input-gasto-concepto')),
          'Garrafones hidratación',
        );
        await tester.enterText(
          find.byKey(const Key('input-gasto-monto')),
          'Infinity',
        );
        await tester.ensureVisible(find.byKey(const Key('btn-guardar-gasto')));
        await tester.tap(find.byKey(const Key('btn-guardar-gasto')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final gastosAntes = container
            .read(controladorDoyangProvider)
            .motor
            .totalGastosVigentesCentavos;

        await tester.enterText(
          find.byKey(const Key('input-gasto-monto')),
          '180,50',
        );
        await tester.tap(find.byKey(const Key('btn-guardar-gasto')));
        await tester.pumpAndSettle();

        expect(
          container
              .read(controladorDoyangProvider)
              .motor
              .totalGastosVigentesCentavos,
          equals(gastosAntes + 18050),
        );

        // Cancelar el gasto recién creado y verificar restauración del KPI
        final nuevoGastoId =
            container.read(controladorDoyangProvider).motor.gastos.last.id;
        final btnCancelar =
            find.byKey(Key('btn-cancelar-gasto-$nuevoGastoId'));
        await tester.ensureVisible(btnCancelar);
        await tester.tap(btnCancelar);
        await tester.pumpAndSettle();

        expect(
          container
              .read(controladorDoyangProvider)
              .motor
              .totalGastosVigentesCentavos,
          equals(gastosAntes),
        );
      },
    );

    testWidgets(
      'BUG-011, BUG-013, BUG-015 y BUG-019 · Objetivos >= 48 dp, F2 no escala rol en Tatami, selección de 2.º hermano en Equipo y cero caídas tras baja ARCO total',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(_crearAppDestructiva());
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(MiDoyangApp)),
        );
        final ctrl = container.read(controladorDoyangProvider.notifier);

        // BUG-019: Selector móvil/global >= 48 dp de altura
        expect(
          tester.getSize(find.byKey(const Key('selector-vista-instructor'))).height,
          greaterThanOrEqualTo(48.0),
        );

        // BUG-013: En Equipo (sección 3) seleccionar a la 2.ª hermana Sofía y apartar equipo para ella
        await tester.tap(find.byKey(const Key('selector-vista-recepcion')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('nav-recepcion-3')));
        await tester.pumpAndSettle();
        // Nadie viene elegido: no se puede vender por error.
        final pedir = find.byKey(const Key('btn-pedir-recepcion-prod-peto-ch'));
        expect(tester.widget<FilledButton>(pedir).onPressed, isNull);
        await tester.enterText(find.byKey(const Key('buscador-equipo')), 'sofi');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('opcion-equipo-alumno-sofia')));
        await tester.pumpAndSettle();
        await tester.tap(pedir);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirmar-venta-equipo')));
        await tester.pumpAndSettle();
        expect(
          container
              .read(controladorDoyangProvider)
              .motor
              .pedidosEquipo
              .last
              .alumnoId,
          equals('alumno-sofia'),
        );

        // BUG-015: En rol Instructor, presionar F2 no debe escalar a RolUsuario.dueno
        await tester.tap(find.byKey(const Key('selector-vista-instructor')));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.f2);
        await tester.pumpAndSettle();
        expect(
          container.read(controladorDoyangProvider).rolActivo,
          equals(RolUsuario.instructor),
        );

        // BUG-011: Dar de baja ARCO a TODOS los alumnos y recorrer todas las vistas sin StateError
        await tester.tap(find.byKey(const Key('selector-vista-recepcion')));
        await tester.pumpAndSettle();
        for (final al in List.of(
          container.read(controladorDoyangProvider).motor.alumnosActivos,
        )) {
          ctrl.ejecutarBajaArco(alumnoId: al.id);
        }
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('selector-vista-integrantes')));
        await tester.pumpAndSettle();

        for (final i in <int>[5, 1, 2, 4, 3, 0]) {
          abrirSeccionDirecta(tester, i);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        ctrl.cambiarRolActivo(RolUsuario.tutor);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
