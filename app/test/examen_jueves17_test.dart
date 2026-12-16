// Ataques del cazador de bugs para el examen del 17 de diciembre. Datos ficticios.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_app/widgets/calificar_por_fila.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

const _cab =
    'nombre_tutor,whatsapp_tutor,whatsapp_alterno,nombre_alumno,apellidos_alumno,fecha_nacimiento,rama';
String _csv(int n, {String extraCab = '', String extra = ''}) => <String>[
      '$_cab$extraCab',
      for (var i = 1; i <= n; i++)
        'Tutor Ficticio $i,55${10000000 + i},,Alumno$i,Prueba,15/08/2016,varonil$extra',
    ].join('\r\n');

void main() {
  setUpAll(() async {
    // La letra de prueba es más ancha que la real y desborda donde la app no.
    final b = File('${Platform.environment['FLUTTER_ROOT']}'
            '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf')
        .readAsBytesSync();
    await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(b)))).load();
  });

  ProviderContainer abrir() {
    final c = ProviderContainer(overrides: [
      almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
      almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
      puenteLocalProvider.overrideWithValue(null),
      sincronizacionAutomaticaProvider.overrideWithValue(false),
      iniciarEnPantallaInicioProvider.overrideWithValue(false),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  ControladorDoyang ctrl(ProviderContainer c) => c.read(controladorDoyangProvider.notifier);
  Finder k(String llave) => find.byKey(Key(llave));

  Future<void> montar(WidgetTester t, ProviderContainer c,
      Size tamano) async {
    await t.binding.setSurfaceSize(tamano);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MediaQuery(data: MediaQueryData(size: tamano), child: const MiDoyangApp()),
    ));
    await t.pumpAndSettle();
  }

  /// Motor con [n] inscritos en el bloque 1.
  (MotorDoyang, String, List<String>) examen(int n) {
    final m = MotorDoyang(academia: MotorDoyang.demo().academia);
    importarAlumnosDesdeCsv(m, _csv(n, extraCab: ',cinta', extra: ',6.º Kup'),
        confirmaAutorizacionFirmada: true, confirmaAvisoEntregado: true);
    final conv = m.crearExamen(titulo: 'Ex', fechaIso: hoyIso(), sinodal: 'S').id;
    m.organizarBloquesExamen(convocatoriaId: conv, bloques: <BloqueExamen>[
      BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
    ]);
    final ids = <String>[
      for (final a in m.alumnos.toList())
        m.inscribirAlumnoExamen(
            convocatoriaId: conv, alumnoId: a.id, consentimientoTutorAceptado: true,
            excepcionAutorizada: true, motivoExcepcionOpcional: 'Ya cumplía').id,
    ];
    m.asignarBloqueExamen(convocatoriaId: conv, bloque: 1, inscripcionIdsEnOrden: ids);
    return (m, conv, ids);
  }

  double? nota(MotorDoyang m, String id, SeccionExamen s) => m.inscripcionesExamen
      .firstWhere((i) => i.id == id).evaluacionOpcional?.calificaciones[s];

  void poner(MotorDoyang m, String id, double v, {SeccionExamen s = SeccionExamen.soguiKisul}) =>
      m.calificarSeccionExamen(
          inscripcionExamenId: id, seccion: s, calificacion: v, evaluadoEnIso: ahoraIso());

  /// La hoja conectada al motor de verdad.
  Future<void> hoja(WidgetTester t, MotorDoyang m, String conv,
      {Size tamano = const Size(1280, 800), bool tablero = false}) async {
    t.view.physicalSize = tamano;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => CalificarPorFila(
            convocatoria: m.convocatoriasExamen.firstWhere((c) => c.id == conv),
            bloque: 1,
            inscripciones:
                m.inscripcionesExamen.where((i) => i.convocatoriaId == conv).toList(),
            datosDe: (i) => (
              nombre: m.obtenerAlumnoPorId(i.alumnoId).nombreCompleto,
              grado: m.obtenerGradoPorId(i.gradoActualId),
            ),
            alCalificar: (i, s, v) => setState(() => poner(m, i.id, v, s: s)),
            alGuardarComentario: (i, s, txt) => setState(() => m.comentarExamen(
                inscripcionExamenId: i.id, seccion: s, observaciones: txt,
                evaluadoEnIso: ahoraIso())),
            alReordenar: tablero
                ? (ids) => setState(() => m.asignarBloqueExamen(
                    convocatoriaId: conv, bloque: 1, inscripcionIdsEnOrden: ids))
                : null,
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
  }

  /// El botón con [texto] de la tarjeta número [pos] (0 = la primera a la vista).
  Finder boton(String texto, int pos) => find.text(texto).hitTestable().at(pos);

  group('Calificar con el motor de verdad', () {
    testWidgets('C1 tablet: "8" y luego "+½" al último de la fila queda en 8.5', (t) async {
      final (m, conv, ids) = examen(10);
      for (final id in ids.take(4)) {
        poner(m, id, 9);
      }
      await hoja(t, m, conv);
      final mas = t.getCenter(boton('+½', 4));
      await t.tap(boton('8', 4));
      await t.pumpAndSettle();
      await t.tapAt(mas);
      await t.pumpAndSettle();
      expect(nota(m, ids[4], SeccionExamen.soguiKisul), 8.5);
    });

    testWidgets('C2 tablet: corregir enseguida (8, no, 9) no califica a otro alumno', (t) async {
      final (m, conv, ids) = examen(10);
      for (final id in ids.take(4)) {
        poner(m, id, 9);
      }
      await hoja(t, m, conv);
      final nueve = t.getCenter(boton('9', 4));
      await t.tap(boton('8', 4));
      await t.pumpAndSettle();
      await t.tapAt(nueve);
      await t.pumpAndSettle();
      expect(nota(m, ids[9], SeccionExamen.soguiKisul), isNull,
          reason: 'el 9 cayó en el alumno 110, que no ha pasado');
      expect(nota(m, ids[4], SeccionExamen.soguiKisul), 9);
    });

    testWidgets('C3 celular: "+½" no le sube medio punto al alumno siguiente ya calificado',
        (t) async {
      final (m, conv, ids) = examen(3);
      poner(m, ids[1], 7);
      await hoja(t, m, conv, tamano: const Size(400, 800));
      final mas = t.getCenter(boton('+½', 0));
      await t.tap(boton('8', 0));
      await t.pumpAndSettle();
      await t.tapAt(mas);
      await t.pumpAndSettle();
      expect(nota(m, ids[1], SeccionExamen.soguiKisul), 7, reason: 'medio punto al alumno equivocado');
    });

    testWidgets('C4 regresar a corregir una fila completa no brinca a la siguiente', (t) async {
      final (m, conv, ids) = examen(10);
      for (final id in ids) {
        poner(m, id, 9);
      }
      await hoja(t, m, conv);
      await t.tap(boton('7', 1));
      await t.pumpAndSettle();
      expect(nota(m, ids[1], SeccionExamen.soguiKisul), 7);
      expect(find.textContaining('Fila 1 de 2'), findsOneWidget,
          reason: 'la fila ya estaba completa: era una corrección');
    });

    testWidgets('C5 tablero: un 8.5 se ve como 8.5 (no como 8 ni con el 9 elegido)', (t) async {
      final (m, conv, ids) = examen(2);
      poner(m, ids[0], 8.5);
      await hoja(t, m, conv, tamano: const Size(1024, 768), tablero: true);
      await t.tap(k('tarjeta-tablero-${ids[0]}'));
      await t.pumpAndSettle();
      expect(t.widget<ChoiceChip>(k('modal-nota-9')).selected, isFalse);
      expect(find.text('Básicos (8)'), findsNothing);
    });

    testWidgets('C6 tablero: el comentario escrito no se pierde al tocar la calificación', (t) async {
      final (m, conv, ids) = examen(2);
      await hoja(t, m, conv, tamano: const Size(1024, 768), tablero: true);
      await t.tap(k('tarjeta-tablero-${ids[0]}'));
      await t.pumpAndSettle();
      await t.enterText(k('modal-comentario-examen'), 'Mejorar guardia');
      await t.tap(k('modal-nota-8'));
      await t.pumpAndSettle();
      await t.tap(k('modal-alumno-siguiente'));
      await t.pumpAndSettle();
      expect(
          m.inscripcionesExamen.first.evaluacionOpcional?.notasPorSeccion[SeccionExamen.soguiKisul],
          'Mejorar guardia');
    });

    testWidgets('C7 tablero: un comentario guardado se sigue viendo al regresar a su sección',
        (t) async {
      final (m, conv, ids) = examen(2);
      await hoja(t, m, conv, tamano: const Size(1024, 768), tablero: true);
      await t.tap(k('tarjeta-tablero-${ids[0]}'));
      await t.pumpAndSettle();
      await t.enterText(k('modal-comentario-examen'), 'Mejorar guardia');
      await t.tap(k('modal-guardar-comentario'));
      await t.pumpAndSettle();
      await t.tap(k('modal-seccion-${SeccionExamen.balKisul.clave}'));
      await t.pumpAndSettle();
      await t.tap(k('modal-seccion-${SeccionExamen.soguiKisul.clave}'));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(k('modal-comentario-examen')).controller!.text, 'Mejorar guardia');
      // Y si lo confirma de nuevo, no se borra.
      await t.tap(k('modal-guardar-comentario'));
      await t.pumpAndSettle();
      expect(
          m.inscripcionesExamen.first.evaluacionOpcional?.notasPorSeccion[SeccionExamen.soguiKisul],
          'Mejorar guardia');
    });

    testWidgets('C8 tablero: mover un lugar no saca del bloque al ausente', (t) async {
      final (m, conv, ids) = examen(4);
      m.marcarPresenciaExamen(inscripcionExamenId: ids[3], presente: false);
      await hoja(t, m, conv, tamano: const Size(1024, 768), tablero: true);
      await t.tap(k('tablero-bajar-${ids[0]}'));
      await t.pumpAndSettle();
      m.marcarPresenciaExamen(inscripcionExamenId: ids[3], presente: true); // llegó tarde
      expect(m.inscripcionesExamen.firstWhere((i) => i.id == ids[3]).bloqueOpcional, 1);
    });
  });

  group('Aguanta', () {
    testWidgets('A2 doble toque muy rápido en la última nota no califica a la fila siguiente',
        (t) async {
      final (m, conv, ids) = examen(10);
      for (final id in ids.take(4)) {
        poner(m, id, 9);
      }
      await hoja(t, m, conv);
      final ocho = t.getCenter(boton('8', 4));
      await t.tapAt(ocho);
      await t.pump(const Duration(milliseconds: 80));
      await t.tapAt(ocho);
      await t.pumpAndSettle();
      expect(nota(m, ids[9], SeccionExamen.soguiKisul), isNull);
    });

    testWidgets('A4 cada sección de recepción abre con 50 importados, a 1366 y 360', (t) async {
      final c = abrir();
      await ctrl(c).cargado;
      ctrl(c).guardarFilasPreviaCsv(ctrl(c).previsualizarImportacionExcelCsv(_csv(50, extraCab: ',cinta', extra: ',6.º Kup')),
          confirmaAutorizacionFirmada: true, confirmaAvisoEntregado: true);
      for (final ancho in <double>[1366, 360]) {
        for (var s = 0; s <= 7; s++) {
          ctrl(c).cambiarSeccionRecepcion(s);
          await montar(t, c, Size(ancho, 850));
          expect(t.takeException(), isNull, reason: 'sección $s a $ancho');
        }
      }
    });
    testWidgets('nómina: desactivar el primer puesto no rompe la pantalla', (t) async {
      final c = abrir();
      await ctrl(c).cargado;
      ctrl(c).guardarPuestoPersonal(id: 'puesto-instructor', nombre: 'Instructor', activo: false);
      ctrl(c).cambiarSeccionRecepcion(7);
      await montar(t, c, const Size(1366, 900));
      expect(t.takeException(), isNull);
    });
  });
}
