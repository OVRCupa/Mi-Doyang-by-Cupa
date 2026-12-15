import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Llena el alta de una familia nueva, sin marcar ninguna casilla.
Future<void> llenarAlta(
  WidgetTester tester, {
  String nombre = 'Ana',
  String apellidos = 'Prueba Uno',
}) async {
  for (final (campo, texto) in <(String, String)>[
    ('input-alta-nombre-tutor', 'Tutor de Prueba'),
    ('input-alta-telefono-tutor', '55 1234 5678'),
    ('input-alta-correo-tutor', 'tutor@ejemplo.mx'),
    ('input-alta-nombre-alumno', nombre),
    ('input-alta-apellidos-alumno', apellidos),
    ('input-alta-nacimiento-alumno', '15/08/2016'),
    ('input-alta-fecha-cinta', '2026-06-15'),
    ('input-alta-horario', 'Infantil 17:00'),
  ]) {
    await tester.ensureVisible(find.byKey(Key(campo)));
    await tester.enterText(find.byKey(Key(campo)), texto);
  }
  await _elegir(tester, const ValueKey<String>('input-alta-cinta-0'), find.textContaining('10.º Kup'));
  await _elegir(tester, const ValueKey<String>('input-alta-rama-0'), find.text('Femenil'));
}

Future<void> _elegir(WidgetTester tester, Key campo, Finder opcion) async {
  await tester.ensureVisible(find.byKey(campo));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(campo));
  await tester.pumpAndSettle();
  await tester.tap(opcion.last);
  await tester.pumpAndSettle();
}
