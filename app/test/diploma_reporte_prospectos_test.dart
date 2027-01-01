import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_app/servicios/generador_pdf_diploma.dart';
import 'package:mi_doyang_app/servicios/generador_reporte_mes.dart';
import 'package:mi_doyang_app/widgets/historial_examenes_doyang.dart';
import 'package:mi_doyang_app/widgets/prospectos_doyang.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

/// Con esta variable las pruebas dejan los PDF ahí para verlos.
final _salida = Platform.environment['SALIDA_PDF'];

void main() {
  late ProviderContainer c;
  MotorDoyang motor() => c.read(controladorDoyangProvider).motor;
  ControladorDoyang ctrl() => c.read(controladorDoyangProvider.notifier);

  Future<void> abrir(WidgetTester tester, double ancho) async {
    await tester.binding.setSurfaceSize(Size(ancho, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        iniciarEnPantallaInicioProvider.overrideWithValue(false),
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const MiDoyangApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) async {
    final f = find.byKey(Key(llave));
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, String llave, String texto) =>
      tester.enterText(find.byKey(Key(llave)), texto);

  /// Dos inscritos; solo el primero subió de grado.
  (MotorDoyang, ConvocatoriaExamen) conExamen() {
    final m = MotorDoyang.demo();
    final examen = m.convocatoriasExamen.first;
    for (final a in m.alumnosActivos.take(2)) {
      m.inscripcionesExamen.add(
        InscripcionExamen(
          id: 'insc-${a.id}',
          convocatoriaId: examen.id,
          alumnoId: a.id,
          gradoActualId: a.gradoActualId,
          gradoAspiradoId: m.obtenerSiguienteGrado(a.gradoActualId)!.id,
          cargoId: 'cargo-${a.id}',
          bloqueOpcional: 1,
          consentimientoTutorAceptado: true,
        ),
      );
    }
    final subio = m.inscripcionesExamen.first;
    m.historialGrados.add(
      RegistroHistorialGrado(
        id: 'hist-prueba',
        alumnoId: subio.alumnoId,
        gradoId: subio.gradoAspiradoId,
        obtenidoEnIso: examen.fechaIso,
        sinodal: examen.sinodal,
        convocatoriaIdOpcional: examen.id,
      ),
    );
    return (m, examen);
  }

  test('El diploma es solo para quien subió de grado', () async {
    final (m, examen) = conExamen();
    final diplomas = diplomasDeExamen(m, examen);
    expect(diplomas.single.alumno, m.alumnosActivos.first.nombreCompleto);
    final pdf = await generarPdfDiplomas(
      academia: m.academia,
      examen: examen,
      diplomas: <DatosDiploma>[
        diplomas.single,
        (
          alumno: 'María Fernanda Guadalupe de los Ángeles Hernández-Villaseñor Ramírez',
          grado: m.grados.first,
          sinodal: examen.sinodal,
          firmaBase64: 'esto no es una imagen',
        ),
      ],
    );
    expect(latin1.decode(pdf).startsWith('%PDF'), isTrue);
    if (_salida != null) File('$_salida/diploma.pdf').writeAsBytesSync(pdf);
  });

  testWidgets('En el examen sale el botón de diploma solo de quien subió', (tester) async {
    final (m, examen) = conExamen();
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(home: PantallaDetalleExamen(motor: m, convocatoria: examen)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Diploma (1)'), findsOneWidget);
    expect(find.byKey(Key('btn-diploma-${m.inscripcionesExamen[0].id}')), findsOneWidget);
    expect(find.byKey(Key('btn-diploma-${m.inscripcionesExamen[1].id}')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('El reporte sale en PDF y Excel, con los montos como números', () async {
    final m = MotorDoyang.demo();
    final r = m.reporteMes('2026-11');
    final pdf = await generarPdfReporteMes(m.academia, r);
    expect(latin1.decode(pdf).startsWith('%PDF'), isTrue);
    if (_salida != null) File('$_salida/reporte.pdf').writeAsBytesSync(pdf);

    final libro = ZipDecoder().decodeBytes(generarExcelReporteMes(r));
    String leer(String ruta) =>
        utf8.decode(libro.files.firstWhere((f) => f.name == ruta).content as List<int>);
    expect(leer('xl/workbook.xml'), contains('name="Noviembre 2026"'));
    expect(leer('xl/worksheets/sheet1.xml'), contains('<v>500.0</v>'));
  });

  for (final ancho in <double>[360, 1366]) {
    testWidgets('Reporte del mes desde Caja ($ancho)', (tester) async {
      await abrir(tester, ancho);
      await tocar(tester, 'btn-reporte-mes');
      expect(find.text(nombreDelMes(periodoActual())), findsOneWidget);
      await tocar(tester, 'btn-mes-anterior');
      expect(find.text(nombreDelMes(periodoActual())), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Prospecto: de preguntar a inscribirse ($ancho)', (tester) async {
      await abrir(tester, ancho);
      ctrl().cambiarSeccionRecepcion(1);
      await tester.pumpAndSettle();
      await tocar(tester, 'btn-prospectos');
      await tocar(tester, 'btn-nuevo-prospecto');
      await escribir(tester, 'input-prospecto-contacto', 'Laura Ríos');
      await escribir(tester, 'input-prospecto-whatsapp', '55 1234 5678');
      await escribir(tester, 'input-prospecto-interesado', 'Emilio');

      // La casilla del aviso nunca viene marcada, y sin ella no se guarda.
      await tocar(tester, 'btn-guardar-prospecto');
      expect(motor().prospectos, isEmpty);
      expect(find.textContaining('aviso de privacidad'), findsWidgets);
      await tocar(tester, 'check-prospecto-aviso');
      await tocar(tester, 'btn-guardar-prospecto');
      final p = motor().prospectos.single;
      expect(p.estado, EstadoProspecto.nuevo);

      ctrl().guardarProspecto(
        id: p.id,
        nombreContacto: p.nombreContacto,
        whatsapp: p.whatsapp,
        nombreInteresado: p.nombreInteresado,
        origen: p.origen,
        fechaClaseIso: hoyIso(),
        conocioAviso: true,
      );
      await tester.pumpAndSettle();
      expect(find.text('Clase muestra hoy'), findsOneWidget);
      expect(
        mensajeProspecto(motor(), motor().prospectos.single),
        contains('clase muestra de Emilio'),
      );
      await tocar(tester, 'btn-vino-${p.id}');
      expect(motor().prospectos.single.estado, EstadoProspecto.asistio);

      await tocar(tester, 'btn-inscribir-${p.id}');
      expect(find.widgetWithText(TextField, 'Laura Ríos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('"No se inscribió" borra sus datos', (tester) async {
    await abrir(tester, 1366);
    ctrl().guardarProspecto(
      nombreContacto: 'Laura Ríos',
      whatsapp: '5512345678',
      origen: OrigenProspecto.redes,
      conocioAviso: true,
    );
    ctrl().cambiarSeccionRecepcion(1);
    await tester.pumpAndSettle();
    await tocar(tester, 'btn-prospectos');
    await tocar(tester, 'btn-no-inscribio-${motor().prospectos.single.id}');
    await tocar(tester, 'btn-confirmar-no-inscribio');
    expect(motor().prospectos.single.estado, EstadoProspecto.descartado);
    expect(jsonEncode(motor().toJson()), isNot(contains('5512345678')));
  });
}
