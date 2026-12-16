import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/widgets/calificar_por_fila.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

final _grado = GradoCinta(
  id: 'g-verde',
  orden: 5,
  codigo: '7 KUP',
  nombre: 'Verde',
  colorBaseHex: '#1E7B3A',
  mesesMinimos: 3,
  asistenciasMinimas: 24,
  costoExamenCentavos: 50000,
);

ConvocatoriaExamen _convocatoria() => ConvocatoriaExamen(
      id: 'conv-1',
      academiaId: 'acad',
      titulo: 'Examen de invierno',
      fechaIso: '2026-12-12',
      sinodal: 'Sabonim Kim',
      bloques: <BloqueExamen>[
        BloqueExamen(numero: 2, horaInicio: '10:45', horaFin: '12:15'),
      ],
    );

List<InscripcionExamen> _inscritos() => <InscripcionExamen>[
      for (var n = 1; n <= 12; n++)
        InscripcionExamen(
          id: 'i$n',
          convocatoriaId: 'conv-1',
          alumnoId: 'a$n',
          gradoActualId: 'g-verde',
          gradoAspiradoId: 'g-azul',
          cargoId: 'c$n',
          consentimientoTutorAceptado: true,
          bloqueOpcional: 2,
          numeroOpcional: 200 + n,
        ),
    ];

Future<List<String>> _montar(
  WidgetTester tester, {
  Size pantalla = const Size(1280, 800),
  double escalaTexto = 1,
  void Function(InscripcionExamen, SeccionExamen)? alComentar,
}) async {
  tester.view.physicalSize = pantalla;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final calificados = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escalaTexto)),
        child: child!,
      ),
      home: Scaffold(
        body: CalificarPorFila(
          convocatoria: _convocatoria(),
          bloque: 2,
          inscripciones: _inscritos(),
          datosDe: (i) => (nombre: 'Alumno ${i.numeroOpcional}', grado: _grado),
          alCalificar: (i, s, v) => calificados.add('${i.numeroOpcional}:${s.clave}:$v'),
          alComentar: alComentar,
        ),
      ),
    ),
  );
  return calificados;
}

void main() {
  setUpAll(() async {
    // La letra de prueba es mucho más ancha que Roboto, la de la tablet.
    final roboto = File(
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Bold.ttf',
    ).readAsBytesSync();
    await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(roboto)))).load();
  });

  testWidgets('deslizar con el dedo pasa a los siguientes 5 alumnos', (tester) async {
    await _montar(tester);
    expect(find.textContaining('Fila 1 de 3 · 201 a 205'), findsOneWidget);

    await tester.drag(find.text('Alumno 203'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('Fila 2 de 3 · 206 a 210'), findsOneWidget);
    expect(find.text('Alumno 207'), findsOneWidget);

    // Deslizar al otro lado regresa
    await tester.drag(find.text('Alumno 208'), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bloque 2 · Fila 1 de 3'), findsOneWidget);
  });

  testWidgets('el S Pen no mueve la fila', (tester) async {
    await _montar(tester);
    await tester.drag(
      find.text('Alumno 203'),
      const Offset(-500, 0),
      kind: PointerDeviceKind.stylus,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Fila 1 de 3 · 201 a 205'), findsOneWidget);
  });

  testWidgets('soltar antes de un cuarto de pantalla regresa la fila', (tester) async {
    await _montar(tester);
    final gesto = await tester.startGesture(tester.getCenter(find.text('Alumno 203')));
    for (var i = 0; i < 10; i++) {
      await gesto.moveBy(const Offset(-15, 0));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await gesto.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('Bloque 2 · Fila 1 de 3'), findsOneWidget);
  });

  testWidgets('en la última fila ofrece la siguiente sección desde la fila 1', (tester) async {
    await _montar(tester);
    await tester.tap(find.textContaining('Fila 2 · 206 a 210'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Fila 3 · 211 a 212'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bloque 2 · Fila 3 de 3'), findsOneWidget);

    await tester.tap(find.text('Pateo · desde la fila 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bloque 2 · Fila 1 de 3'), findsOneWidget);
  });

  testWidgets('calificar manda la sección y el valor', (tester) async {
    final calificados = await _montar(tester);
    await tester.tap(find.text('9').first);
    await tester.pump();
    expect(calificados, <String>['201:sogui_kisul:9.0']);
  });

  testWidgets('detener el dedo pasando un cuarto de pantalla cambia de fila', (tester) async {
    await _montar(tester);
    final gesto = await tester.startGesture(tester.getCenter(find.text('Alumno 203')));
    for (var i = 0; i < 20; i++) {
      await gesto.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await gesto.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('Bloque 2 · Fila 2 de 3'), findsOneWidget);
  });

  testWidgets('en la Galaxy Tab S9 los ocho botones caben en dos renglones', (tester) async {
    // 2560x1600 a 340 ppp, menos los márgenes de la pantalla del sinodal.
    await _montar(tester, pantalla: const Size(1172, 560), alComentar: (_, _) {});
    expect(tester.takeException(), isNull);
    final renglones = <double>{
      for (final t in <String>['0–4', '5', '6', '7', '8', '9', '10', '+½'])
        tester.getCenter(find.text(t).last).dy.roundToDouble(),
    };
    expect(renglones, hasLength(2));
    expect(find.text('10').hitTestable(), findsNWidgets(5));
    expect(find.text('+½').hitTestable(), findsNWidgets(5));

    // Las bajas cambian de lugar con las altas: tampoco se recortan.
    await tester.tap(find.text('0–4').first);
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('4').first).dx, lessThan(230));
    expect(find.text('4').hitTestable(), findsOneWidget);
    expect(find.text('+½').hitTestable(), findsNWidgets(5));
    await tester.tap(find.text('5–10'));
    await tester.pumpAndSettle();
    expect(find.text('10').hitTestable(), findsNWidgets(5));
  });

  testWidgets('con letra al 130% la tarjeta no se desborda y se alcanza el +½', (tester) async {
    final comentados = <int?>[];
    await _montar(
      tester,
      pantalla: const Size(1200, 640),
      escalaTexto: 1.3,
      alComentar: (i, s) => comentados.add(i.numeroOpcional),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Falta calificar').hitTestable(), findsNWidgets(5));
    await tester.tap(find.byTooltip('Comentario para Alumno 201'));
    expect(comentados, <int?>[201]);
    await tester.ensureVisible(find.text('+½').first);
    await tester.pumpAndSettle();
    expect(find.text('+½').first.hitTestable(), findsOneWidget);
    expect(find.textContaining('Bloque 2 · Fila 1 de 3'), findsOneWidget);
  });

  testWidgets('BUG-084 · al completar la fila no se mueve sola: cabe el +½', (tester) async {
    tester.view.physicalSize = const Size(1205, 753);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var lista = _inscritos();
    final notas = <String, double>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => CalificarPorFila(
              convocatoria: _convocatoria(),
              bloque: 2,
              inscripciones: lista,
              datosDe: (i) => (nombre: 'Alumno ${i.numeroOpcional}', grado: _grado),
              alCalificar: (insc, sec, val) => setState(() {
                notas[insc.id] = val;
                lista = <InscripcionExamen>[
                  for (final e in lista)
                    e.id != insc.id
                        ? e
                        : e.copyWith(
                            evaluacionOpcional: EvaluacionExamen(
                              evaluadoEnIso: '2026-12-15T10:00:00Z',
                              calificaciones: <SeccionExamen, double>{sec: val},
                            ),
                          ),
                ];
              }),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('8').at(i));
      await tester.pump();
    }
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.textContaining('Bloque 2 · Fila 1 de 3'), findsOneWidget);
    await tester.tap(find.text('+½').at(4));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(notas, hasLength(5));
    expect(notas.values.where((v) => v == 8.5), hasLength(1));
  });

  testWidgets('BUG-078 · el aviso de cambio de fila no recorre los botones', (tester) async {
    tester.view.physicalSize = const Size(1205, 753);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CalificarPorFila(
            convocatoria: _convocatoria(),
            bloque: 2,
            inscripciones: _inscritos(),
            datosDe: (i) => (nombre: 'Alumno ${i.numeroOpcional}', grado: _grado),
            alCalificar: (_, _, _) {},
          ),
        ),
      ),
    );
    final alto = tester.getTopLeft(find.text('8').first).dy;
    await tester.tap(find.byKey(const Key('examen-siguiente')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Sigues en'), findsOneWidget);
    expect(tester.getTopLeft(find.text('8').first).dy, alto);
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Sigues en'), findsNothing);
    expect(tester.getTopLeft(find.text('8').first).dy, alto);
  });
}
