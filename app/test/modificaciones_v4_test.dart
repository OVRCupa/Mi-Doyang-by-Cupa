import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/pantallas/vista_padre_android.dart';
import 'package:mi_doyang_app/servicios/generador_pdf_formato_examen.dart';
import 'package:mi_doyang_app/widgets/campo_fecha_calendario.dart';
import 'package:mi_doyang_app/widgets/dialogo_rubros_examen.dart';
import 'package:mi_doyang_app/widgets/editar_atleta_doyang.dart';
import 'package:mi_doyang_app/widgets/encabezado_movil_doyang.dart';
import 'package:mi_doyang_app/widgets/precio_examenes_doyang.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  testWidgets(
    'Punto 11 · Editar atleta muestra aviso de Ajuste manual al cambiar cinta',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final motor = MotorDoyang.demo();
      final almacen = AlmacenMemoriaDoyang();
      await almacen.guardar(motor.toJson());
      final container = ProviderContainer(
        overrides: [
          almacenDoyangProvider.overrideWithValue(almacen),
          sincronizacionAutomaticaProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (ctx, ref, _) {
                  final estado = ref.watch(controladorDoyangProvider);
                  final ctrl = ref.read(controladorDoyangProvider.notifier);
                  final alumno =
                      estado.motor.alumnos.firstWhere((a) => a.activo);
                  return ElevatedButton(
                    key: const Key('abrir-editar'),
                    onPressed: () => mostrarEditarAtleta(
                      ctx,
                      estado: estado,
                      ctrl: ctrl,
                      alumno: alumno,
                    ),
                    child: const Text('Abrir'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final estadoInicial = container.read(controladorDoyangProvider);
      final alumno = estadoInicial.motor.alumnos.firstWhere((a) => a.activo);

      await tester.tap(find.byKey(const Key('abrir-editar')));
      await tester.pumpAndSettle();

      expect(find.text('Editar atleta'), findsOneWidget);
      expect(find.byKey(const Key('aviso-ajuste-manual-cinta')), findsNothing);

      // Cambiar la cinta a otro grado
      await tester.tap(find.byKey(const Key('editar-atleta-cinta')));
      await tester.pumpAndSettle();
      final gradoDestino = estadoInicial.motor.grados
          .firstWhere((g) => g.id != alumno.gradoActualId);
      await tester.tap(find.text('${gradoDestino.codigo} · ${gradoDestino.nombre}').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('aviso-ajuste-manual-cinta')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn-guardar-editar-atleta')));
      await tester.pumpAndSettle();

      final actualizado = container.read(controladorDoyangProvider).motor;
      expect(
        actualizado.alumnos.firstWhere((a) => a.id == alumno.id).gradoActualId,
        equals(gradoDestino.id),
      );
      expect(
        actualizado.historialGrados
            .where((h) => h.alumnoId == alumno.id && h.esAjusteManual),
        isNotEmpty,
      );
    },
  );

  testWidgets(
    'Punto 13 · Diálogo de rubros impide apagar todos los rubros',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                key: const Key('abrir-rubros'),
                onPressed: () => mostrarDialogoRubrosExamen(
                  ctx,
                  tituloExamen: 'Examen Prueba',
                  rubrosIniciales: const <SeccionExamen>[SeccionExamen.soguiKisul],
                  minimaInicial: 7.0,
                ),
                child: const Text('Rubros'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('abrir-rubros')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('switch-rubro-sogui_kisul')));
      await tester.pumpAndSettle();

      expect(
        find.text('No puedes apagar todos los rubros; deja al menos uno activo.'),
        findsOneWidget,
      );
    },
  );

  test('Punto 12 · Generador PDF de formato de examen produce un %PDF válido',
      () async {
    final motor = MotorDoyang.demo();
    final conv = motor.convocatoriasExamen.first;
    final alumno = motor.alumnos.firstWhere((a) => a.activo);
    final insc = motor.inscripcionesExamen
            .where((i) => i.convocatoriaId == conv.id)
            .firstOrNull ??
        motor.inscribirAlumnoExamen(
          convocatoriaId: conv.id,
          alumnoId: alumno.id,
          consentimientoTutorAceptado: true,
          excepcionAutorizada: true,
        );
    final gradoActual = motor.grados.first;
    final gradoAspirado = motor.grados[1];

    final bytes = await generarPdfFormatoExamen(
      academia: motor.academia.copyWith(
        afiliacionTextoOpcional: 'Afiliada a FMTKD',
      ),
      convocatoria: conv,
      inscripcion: insc,
      alumno: alumno,
      gradoActual: gradoActual,
      gradoAspirado: gradoAspirado,
    );

    expect(bytes.length, greaterThan(500));
    expect(ascii.decode(bytes.sublist(0, 4)), equals('%PDF'));
  });

  testWidgets(
    'Punto 12 · Mi Doyang Familia muestra Ver formato y Descargar PDF en examen firmado',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final motor = MotorDoyang.demo();
      final tutor = motor.tutores.first;
      final hijo = motor.alumnos.firstWhere((a) => a.tutorId == tutor.id);
      final conv = motor.crearExamen(
        titulo: 'Examen Otoño',
        fechaIso: '2026-12-21',
        sinodal: 'GM Woo',
      );
      motor.organizarBloquesExamen(
        convocatoriaId: conv.id,
        bloques: <BloqueExamen>[
          BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
        ],
      );
      final insc = motor.inscribirAlumnoExamen(
        convocatoriaId: conv.id,
        alumnoId: hijo.id,
        consentimientoTutorAceptado: true,
        excepcionAutorizada: true,
      );
      motor.asignarBloqueExamen(
        convocatoriaId: conv.id,
        bloque: 1,
        inscripcionIdsEnOrden: <String>[insc.id],
      );
      for (final s in SeccionExamen.values) {
        motor.calificarSeccionExamen(
          inscripcionExamenId: insc.id,
          seccion: s,
          calificacion: 9.2,
          evaluadoEnIso: '2026-12-21T09:30:00',
        );
      }
      motor.firmarBloqueExamen(
        convocatoriaId: conv.id,
        bloque: 1,
        firmadoPor: 'GM Woo',
        firmadoEnIso: '2026-12-21T10:00:00',
        firmaPngBase64Opcional: 'iVBORw0KGgo=',
        exigirPagoDerechoExamen: false,
      );

      final almacen = AlmacenMemoriaDoyang();
      await almacen.guardar(motor.toJson());
      final container = ProviderContainer(
        overrides: [
          almacenDoyangProvider.overrideWithValue(almacen),
          sincronizacionAutomaticaProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: VistaPadreAndroid()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      container
          .read(controladorDoyangProvider.notifier)
          .seleccionarTutor(tutor.id);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav-padre-grados')));
      await tester.pumpAndSettle();

      final verBtn = find.byKey(Key('familia-ver-formato-${insc.id}'));
      final pdfBtn = find.byKey(Key('familia-descargar-pdf-${insc.id}'));
      await tester.ensureVisible(verBtn);
      expect(verBtn, findsOneWidget);
      expect(pdfBtn, findsOneWidget);
    },
  );

  testWidgets(
    'CampoFechaCalendario abre popup de calendario y escribe DD/MM/AAAA',
    (tester) async {
      final ctrl = TextEditingController(text: '10/05/2015');
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CampoFechaCalendario(
              campoKey: const Key('campo-fecha-test'),
              controller: ctrl,
              labelText: 'Fecha de nacimiento',
              esFechaNacimiento: true,
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.calendar_month_outlined));
      await tester.pumpAndSettle();

      await tester.tap(find.text('15'));
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();

      expect(ctrl.text, equals('15/05/2015'));
    },
  );

  testWidgets(
    'v5 Punto 14 · EncabezadoComunMovilDoyang muestra nombre completo y sesión en 360px',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Container(
              color: const Color(0xFF031D38),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: EncabezadoComunMovilDoyang(
                nombreAcademia: 'Leones Woo Taekwondo',
                alTocarQr: () {},
                alTocarAjustes: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Leones Woo Taekwondo'), findsOneWidget);
      // Sin rol (19 dic): debajo del nombre solo va si está sincronizado.
      expect(find.text('Dueño'), findsNothing);
      expect(find.text('Sincronizado'), findsOneWidget);
      // 19 dic: el encabezado es de la academia, sin logo de Mi Doyang.
      expect(find.byKey(const Key('logo-mi-doyang-imagen')), findsNothing);
      expect(find.byIcon(Icons.qr_code_2_rounded), findsOneWidget);
      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    },
  );

  testWidgets(
    'v5 Punto 16 · Lista de precios por grado en 360px sin encimarse y con nota MXN abajo',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final motor = MotorDoyang.demo();
      final almacen = AlmacenMemoriaDoyang();
      await almacen.guardar(motor.toJson());
      final container = ProviderContainer(
        overrides: [
          almacenDoyangProvider.overrideWithValue(almacen),
          sincronizacionAutomaticaProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (ctx, ref, _) {
                  final estado = ref.watch(controladorDoyangProvider);
                  final ctrl = ref.read(controladorDoyangProvider.notifier);
                  return SingleChildScrollView(
                    child: SeccionPrecioExamenesDoyang(
                      estado: estado,
                      ctrl: ctrl,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Precios en MXN. Toca un grado para cambiar su precio.'),
        findsOneWidget,
      );
    },
  );

  test('v5 Punto 12 · Formato PDF con plantilla, notas y comentarios genera %PDF válido',
      () async {
    const png1x1Base64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final motor = MotorDoyang.demo();
    final conv = motor.convocatoriasExamen.first;
    final alumno = motor.alumnos.firstWhere((a) => a.activo);
    final insc = motor.inscripcionesExamen
            .where((i) => i.convocatoriaId == conv.id)
            .firstOrNull ??
        motor.inscribirAlumnoExamen(
          convocatoriaId: conv.id,
          alumnoId: alumno.id,
          consentimientoTutorAceptado: true,
          excepcionAutorizada: true,
        );
    motor.calificarSeccionExamen(
      inscripcionExamenId: insc.id,
      seccion: SeccionExamen.soguiKisul,
      calificacion: 9.0,
      nota: 'Buena postura',
      evaluadoEnIso: '2026-12-19T10:00:00',
    );
    final inscActual =
        motor.inscripcionesExamen.firstWhere((i) => i.id == insc.id);
    final bytes = await generarPdfFormatoExamen(
      academia: motor.academia.copyWith(
        plantillaFormatoBase64Opcional: png1x1Base64,
      ),
      convocatoria: conv,
      inscripcion: inscActual,
      alumno: alumno,
      gradoActual: motor.grados.first,
      gradoAspirado: motor.grados[1],
    );

    expect(bytes.length, greaterThan(500));
    expect(ascii.decode(bytes.sublist(0, 4)), equals('%PDF'));
  });
}
