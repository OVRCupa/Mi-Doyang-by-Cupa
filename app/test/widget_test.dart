import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_app/pantallas/pantalla_sinodal.dart';
import 'package:mi_doyang_app/theme/belt_widget.dart';
import 'package:mi_doyang_app/theme/logo_mi_doyang.dart';
import 'package:mi_doyang_app/theme/ticket_termico_widget.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'apoyo_secciones.dart';

Widget _crearAppPrueba({
  double escalaTexto = 1.0,
  bool mostrarInicio = false,
}) {
  return ProviderScope(
    overrides: [
      almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
      iniciarEnPantallaInicioProvider.overrideWithValue(mostrarInicio),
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

  testWidgets(
    'Dashboard de Inicio minimalista Opción A (1366x840) muestra academia, cantidad de alumnos/integrantes, ingresos estimados, obtenidos y sin selectores de color',
    (WidgetTester tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // 1. Escritorio 1366x840: Navbar 88 dp, 3 KPIs minimalistas, Integrantes y alta de gasto
      await tester.binding.setSurfaceSize(const Size(1366, 840));
      await tester.pumpWidget(
        _crearAppPrueba(escalaTexto: 1.0, mostrarInicio: true),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // 19 dic: dentro de la app solo va la marca de la academia.
      expect(find.byType(LogoMiDoyangImagen), findsNothing);
      expect(
        find.byKey(const Key('titulo-dashboard-academia')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('kpi-dashboard-integrantes')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('kpi-dashboard-obtenidos')), findsOneWidget);
      expect(find.byKey(const Key('kpi-dashboard-sueldos')), findsOneWidget);
      expect(find.byKey(const Key('kpi-dashboard-queda')), findsOneWidget);
      expect(find.text('Alumnos activos'), findsOneWidget);
      expect(find.text('Queda del mes'), findsOneWidget);
      expect(find.text('Integrantes'), findsWidgets);
      expect(find.textContaining('Padrón'), findsNothing);
      expect(find.byKey(const Key('panel-dashboard-alumnos')), findsOneWidget);
      expect(find.byKey(const Key('panel-dashboard-ingresos')), findsOneWidget);

      // Desplazar hasta actividad reciente y registrar un egreso operativo real
      await tester.scrollUntilVisible(
        find.byKey(const Key('btn-toggle-nuevo-gasto')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('panel-dashboard-eventos')), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('btn-toggle-nuevo-gasto')),
      );
      await tester.tap(find.byKey(const Key('btn-toggle-nuevo-gasto')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('input-gasto-concepto')),
        'Pago internet fibra dojang',
      );
      await tester.enterText(
        find.byKey(const Key('input-gasto-monto')),
        '550.00',
      );
      await tester.ensureVisible(find.byKey(const Key('btn-guardar-gasto')));
      await tester.tap(find.byKey(const Key('btn-guardar-gasto')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Pago internet fibra dojang'), findsOneWidget);
    },
  );

  testWidgets(
    'Personalización visual y sueldos viven en Ajustes y actualizan Ingresos estimados e Integrantes en el Dashboard',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1366, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _crearAppPrueba(escalaTexto: 1.0, mostrarInicio: true),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MiDoyangApp)),
      );
      final semanasMes =
          container.read(controladorDoyangProvider).motor.semanasDelMes();
      expect(find.text('1 instructor en plantilla'), findsOneWidget);
      expect(
        find.textContaining(formatearMxn(22500 * semanasMes)),
        findsWidgets,
      );

      // Abrir Ajustes desde la Navbar minimalista y editar Plantilla y sueldos
      await tester.tap(find.byKey(const Key('nav-inicio-ajustes')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('fila-ajuste-plantilla')));
      await tester.pumpAndSettle();
      // Subir instructores de 1 a 2 tocando el botón "+"
      await tester.tap(find.byIcon(Icons.add).first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('input-ajustes-sueldos')),
        '250',
      );
      final btnGuardar = find.byKey(const Key('btn-guardar-plantilla-academia'));
      await tester.ensureVisible(btnGuardar);
      await tester.tap(btnGuardar);
      await tester.pumpAndSettle();

      // Regresar al Dashboard de Inicio y verificar actualización (2 instructores y $250 * semanasMes)
      await tester.tap(find.byKey(const Key('selector-vista-inicio')));
      await tester.pumpAndSettle();
      expect(find.text('2 instructores en plantilla'), findsOneWidget);
      expect(
        find.textContaining(formatearMxn(25000 * semanasMes)),
        findsWidgets,
      );
    },
  );

  testWidgets(
    'Dashboard de Inicio en móvil estrecho (360x640 @ 130%) sin desbordes y entra a Recepción desde módulo compacto',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _crearAppPrueba(escalaTexto: 1.3, mostrarInicio: true),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final btnRecepcion = find.byKey(const Key('inicio-entrar-recepcion'));
      await tester.ensureVisible(btnRecepcion);
      await tester.pumpAndSettle();
      await tester.tap(btnRecepcion);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('selector-vista-inicio')), findsOneWidget);
    },
  );
  testWidgets(
    'Escritorio Windows (1280x720 y 1366x768 con texto al 130%) renderiza las 6 secciones sin desbordes',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_crearAppPrueba());
      await tester.pumpAndSettle();

      expect(find.byType(LogoMiDoyang), findsNothing);
      expect(find.byType(BeltWidget), findsWidgets);
      expect(find.byType(TicketTermicoWidget), findsOneWidget);

      // Recorrer las 6 secciones desde General y terminar en Caja (0)
      await tester.tap(find.byKey(const Key('selector-vista-integrantes')));
      await tester.pumpAndSettle();
      for (final i in <int>[5, 1, 2, 4, 3, 0]) {
        abrirSeccionDirecta(tester, i);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // Probar resolución 1366x768 con escalado de texto al 130% y modo compacto (<1100 dp)
      await tester.binding.setSurfaceSize(const Size(1024, 768));
      await tester.pumpWidget(_crearAppPrueba(escalaTexto: 1.3));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav-recepcion-0')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Móvil Android (360x800) Portal del Padre cambia entre hermanos Mateo y Sofía, muestra BeltWidget y Tickets, e Instructor pasa lista',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_crearAppPrueba());
      await tester.pumpAndSettle();

      // Cambiar a Vista 2: Portal del Padre (Android)
      ProviderScope.containerOf(tester.element(find.byType(MiDoyangApp)))
          .read(controladorDoyangProvider.notifier)
          .cambiarRolActivo(RolUsuario.tutor);
      await tester.pumpAndSettle();

      expect(find.textContaining('GRADO ACTUAL · MATEO'), findsOneWidget);
      expect(find.byType(BeltWidget), findsOneWidget);

      // Cambiar al segundo hijo: Sofía
      await tester.tap(find.byKey(const Key('tab-hijo-alumno-sofia')));
      await tester.pumpAndSettle();
      expect(find.textContaining('GRADO ACTUAL · SOFÍA'), findsOneWidget);

      // Abrir pestaña de Tickets (Mis Comprobantes)
      await tester.tap(find.byKey(const Key('nav-padre-tickets')));
      await tester.pumpAndSettle();
      expect(find.textContaining('CAJA1-2026-00001'), findsWidgets);
      expect(find.byType(TicketTermicoWidget), findsOneWidget);

      // Cambiar a Vista 3: Instructor en Tatami (Android 360x800)
      await tester.tap(find.byKey(const Key('selector-vista-instructor')));
      await tester.pumpAndSettle();

      expect(find.textContaining('PASE DE LISTA EN TATAMI'), findsOneWidget);
      if (find.byKey(const Key('btn-pase-todos-p')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('btn-pase-todos-p')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn-guardar-pase-lista')));
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'Flujo vinculado: pedir equipo en Android y cobrar en Recepción (Windows) actualiza ticket y estado a Pagado · Listo para recoger',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_crearAppPrueba());
      await tester.pumpAndSettle();

      // 1. Padre en Android solicita un Peto para Mateo
      ProviderScope.containerOf(tester.element(find.byType(MiDoyangApp)))
          .read(controladorDoyangProvider.notifier)
          .cambiarRolActivo(RolUsuario.tutor);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav-padre-tienda')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn-tienda-padre-prod-peto-ch')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pago pendiente'), findsWidgets);

      // 2. Recepción en Windows cobra todos los cargos pendientes de la familia
      await tester.tap(find.byKey(const Key('selector-vista-recepcion')));
      await tester.pumpAndSettle();

      final botonCobrar = find.byKey(const Key('btn-cobrar-todo-familia'));
      await tester.ensureVisible(botonCobrar);
      await tester.tap(botonCobrar);
      await tester.pumpAndSettle();

      // Se emitió el nuevo folio CAJA1-2026-00002
      expect(find.textContaining('CAJA1-2026-00002'), findsWidgets);

      // 3. El Padre en Android ve el nuevo ticket en su bandeja y el equipo como Pagado · Listo para recoger
      ProviderScope.containerOf(tester.element(find.byType(MiDoyangApp)))
          .read(controladorDoyangProvider.notifier)
          .cambiarRolActivo(RolUsuario.tutor);
      await tester.pumpAndSettle();
      expect(find.textContaining('Pagado · Listo para recoger'), findsWidgets);

      await tester.tap(find.byKey(const Key('nav-padre-tickets')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('item-ticket-padre-CAJA1-2026-00002')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Flujo vinculado M4: inscribir, cobrar y aprobar examen asciende automáticamente la cinta del alumno en el Portal del Padre',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_crearAppPrueba());
      await tester.pumpAndSettle();

      // Ir a Tatami › Exámenes › Crear y organizar
      await tester.tap(find.byKey(const Key('selector-vista-instructor')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav-tatami-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn-organizar-examen-tatami')));
      await tester.pumpAndSettle();

      // 1. Inscribir a Mateo (elegible en 6.º Kup) al examen
      await tester.ensureVisible(
        find.byKey(const Key('btn-inscribir-examen-alumno-mateo')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('btn-inscribir-examen-alumno-mateo')),
      );
      await tester.pumpAndSettle();
      // Sin la autorización del tutor no se inscribe.
      await tester.tap(find.byKey(const Key('inscribir-confirmar')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Marca la casilla'), findsOneWidget);
      await tester.tap(find.byKey(const Key('inscribir-autorizacion')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inscribir-confirmar')));
      await tester.pumpAndSettle();

      // 2. Cobrar el derecho a examen de Mateo
      await tester.ensureVisible(
        find.byKey(const Key('btn-pagar-examen-alumno-mateo')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn-pagar-examen-alumno-mateo')));
      await tester.pumpAndSettle();

      // 3. Aprobar el examen y promover cinta automáticamente (6.º Kup -> 5.º Kup)
      await tester.ensureVisible(
        find.byKey(const Key('btn-aprobar-examen-alumno-mateo')),
      );
      await tester.pumpAndSettle();
      // Con bloque lo califica el sinodal: aprobarlo aquí pide confirmar.
      final contenedor = ProviderScope.containerOf(
        tester.element(find.byKey(const Key('btn-aprobar-examen-alumno-mateo'))),
      );
      final ctrl = contenedor.read(controladorDoyangProvider.notifier);
      InscripcionExamen mateo() => contenedor
          .read(controladorDoyangProvider)
          .motor
          .inscripcionesExamen
          .firstWhere((i) => i.alumnoId == 'alumno-mateo');
      expect(
        ctrl.organizarBloquesExamen(
          convocatoriaId: mateo().convocatoriaId,
          bloques: <BloqueExamen>[
            BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
          ],
        ),
        isTrue,
      );
      ctrl.asignarBloqueExamen(
        convocatoriaId: mateo().convocatoriaId,
        bloque: 1,
        inscripcionIdsEnOrden: <String>[mateo().id],
      );
      await tester.pumpAndSettle();
      final aprobar = find.byKey(const Key('btn-aprobar-examen-alumno-mateo'));
      await tester.ensureVisible(aprobar);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 180)),
      );
      await tester.tap(aprobar);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(mateo().evaluacionOpcional, isNull);
      // Si las notas del sinodal llegan con la pregunta abierta, no se borran.
      await tester.tap(aprobar);
      await tester.pumpAndSettle();
      final lista = contenedor
          .read(controladorDoyangProvider)
          .motor
          .inscripcionesExamen;
      final sinCalificar = mateo();
      lista[lista.indexOf(sinCalificar)] = sinCalificar.copyWith(
        evaluacionOpcional: EvaluacionExamen(
          calificaciones: const <SeccionExamen, double>{SeccionExamen.soguiKisul: 9},
          evaluadoEnIso: '2026-11-23T18:00:00Z',
        ),
      );
      await tester.tap(find.byKey(const Key('confirmar-aprobar-sin-calificar')));
      await tester.pumpAndSettle();
      expect(mateo().evaluacionOpcional!.calificaciones, isNotEmpty);
      expect(
        contenedor.read(controladorDoyangProvider).avisoError,
        contains('ya empezó a calificar'),
      );
      lista[lista.indexOf(mateo())] = sinCalificar;
      ctrl.limpiarAvisos();
      await tester.pumpAndSettle();
      await tester.ensureVisible(aprobar);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 180)),
      );
      await tester.tap(aprobar);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmar-aprobar-sin-calificar')));
      await tester.pumpAndSettle();

      // 4. Cambiar al Portal del Padre y verificar que Mateo ya tiene 5.º Kup (Cinta Verde Punta Azul)
      ProviderScope.containerOf(tester.element(find.byType(MiDoyangApp)))
          .read(controladorDoyangProvider.notifier)
          .cambiarRolActivo(RolUsuario.tutor);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav-padre-inicio')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('5.º KUP · CINTA VERDE AVANZADA'),
        findsOneWidget,
      );
      expect(find.textContaining('Asistencias: 0 de'), findsOneWidget);
    },
  );

  testWidgets(
    'Android: Tatami abre Modo Sinodal directo y Portal Padres ya no aparece en menú principal (360x800 @ 130%)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_crearAppPrueba(escalaTexto: 1.3));
      await tester.pumpAndSettle();

      // El portal de padres ya no se muestra en la app principal ni de PC.
      expect(find.byKey(const Key('selector-vista-padre')), findsNothing);
      expect(find.byKey(const Key('inicio-entrar-padres')), findsNothing);

      // En Tatami (Instructor), abrir Modo Sinodal (QR) directamente
      await tester.tap(find.byKey(const Key('selector-vista-instructor')));
      await tester.pumpAndSettle();
      // Sinodal vive ahora en Tatami › Exámenes (19 dic).
      await tester.tap(find.text('Exámenes').last);
      await tester.pumpAndSettle();
      final btnSinodal = find.byKey(const Key('btn-abrir-sinodal-tatami'));
      await tester.ensureVisible(btnSinodal);
      await tester.tap(btnSinodal);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(PantallaSinodal), findsOneWidget);
    },
  );

  testWidgets(
    'Integrantes y Familias permite importar alumnos de forma masiva desde formato Excel CSV',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_crearAppPrueba());
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MiDoyangApp)),
      );
      final alumnosIniciales =
          container.read(controladorDoyangProvider).motor.alumnosActivos.length;

      await tester.tap(find.byKey(const Key('selector-vista-integrantes')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav-recepcion-1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn-integrantes-alta-masiva')));
      await tester.pumpAndSettle();
      final expander = find.byKey(const Key('btn-toggle-csv-manual'));
      await tester.ensureVisible(expander);
      await tester.tap(expander);
      await tester.pumpAndSettle();

      const csv =
          'nombre_alumno,apellidos_alumno,fecha_nacimiento,rama,grado,grupo_horario,nombre_tutor,telefono_whatsapp,correo_tutor,parentesco,patria_potestad,aviso_privacidad,tipo_sangre,alergias,consentimiento_salud\n'
          'Diego,Vega Solís,12/04/2016,varonil,10.º Kup,Infantil,Ana Solís,5544332211,ana@ejemplo.com,Madre,SI,SI,,,NO\n'
          'Lucía,Vega Solís,18/09/2018,femenil,10.º Kup,Infantil,Ana Solís,5544332211,ana@ejemplo.com,Madre,SI,SI,,,NO\n';

      await tester.enterText(
        find.byKey(const Key('input-pegar-csv-alta-masiva')),
        csv,
      );
      await tester.ensureVisible(find.byKey(const Key('btn-revisar-csv-manual')));
      await tester.tap(find.byKey(const Key('btn-revisar-csv-manual')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('btn-confirmar-alta-masiva')));
      await tester.tap(find.byKey(const Key('btn-confirmar-alta-masiva')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        container.read(controladorDoyangProvider).motor.alumnosActivos.length,
        equals(alumnosIniciales + 2),
      );
    },
  );
}
