import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';

/// Abre una sección de administración sin importar en qué menú quedó
/// (Recepción, Integrantes, Ajustes o Tatami), como si se eligiera desde ahí.
void abrirSeccionDirecta(WidgetTester tester, int seccion) {
  final contenedor = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  contenedor.read(controladorDoyangProvider.notifier).abrirRecepcionSeccion(seccion);
}
