import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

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

  PersonalAcademia contratar(String nombre) => motor().guardarPersonalAcademia(
        nombre: nombre,
        puestoId: motor().guardarPuestoPersonal(nombre: 'Instructor').id,
        montoSueldoCentavos: 250000,
        periodoSueldo: PeriodoSueldo.values.first,
      );

  testWidgets('El dueño retira el permiso médico desde la ficha', (tester) async {
    await abrir(tester, 360);
    final mateo = motor().obtenerAlumnoPorId('alumno-mateo');
    expect(mateo.tipoSangreOpcional, isNotNull);
    ctrl().abrirRecepcionSeccion(1);
    await tester.pumpAndSettle();
    final fila = find.textContaining(mateo.nombre).first;
    await tester.ensureVisible(fila);
    await tester.pumpAndSettle();
    await tester.tap(fila);
    await tester.pumpAndSettle();
    await tocar(tester, 'btn-retirar-permiso-medico-alumno-mateo');
    expect(find.textContaining(mateo.nombreCompleto), findsWidgets);
    await tester.tap(find.byKey(const Key('btn-confirmar-retirar-permiso')));
    await tester.pumpAndSettle();
    expect(motor().obtenerAlumnoPorId('alumno-mateo').tipoSangreOpcional, isNull);
    expect(
      motor().obtenerTutorPorId(mateo.tutorId).consentimiento.consentimientoSaludExpreso,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Guardar un grupo dice qué falta y no inventa instructor', (tester) async {
    await abrir(tester, 360);
    motor().gruposAcademia.clear();
    final persona = contratar('Laura Ríos');
    contratar('Hugo Paz');
    ctrl().abrirRecepcionSeccion(6);
    await tester.pumpAndSettle();
    expect(find.text('Nuevo grupo'), findsOneWidget);
    await tocar(tester, 'btn-nuevo-grupo-vacio');
    await tocar(tester, 'btn-guardar-grupo');
    final aviso = tester.widget<Text>(find.byKey(const Key('grupo-faltan'))).data!;
    expect(aviso, contains('el nombre del grupo'));
    expect(aviso, contains('al menos un día de clase'));
    expect(aviso, contains('quién da la clase'));
    expect(motor().gruposAcademia, isEmpty);

    await tester.enterText(find.byKey(const Key('input-nombre-grupo')), 'Tigres');
    await tester.pumpAndSettle();
    final dia = find.byType(Switch).first;
    await tester.ensureVisible(dia);
    await tester.pumpAndSettle();
    await tester.tap(dia);
    await tester.pumpAndSettle();
    final chip = find.widgetWithText(FilterChip, persona.nombre);
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tocar(tester, 'btn-guardar-grupo');
    expect(motor().gruposAcademia.single.instructoresIds, <String>[persona.id]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sin personal, el grupo dice que no tiene instructor', (tester) async {
    await abrir(tester, 1366);
    motor()
      ..personalAcademia.clear()
      ..guardarGrupoAcademia(
        nombre: 'Panteras',
        diasTexto: 'Lunes',
        horaInicio: '16:00',
        horaFin: '17:00',
        instructorId: 'inst-1',
      );
    ctrl().abrirRecepcionSeccion(6);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sin instructor asignado'), findsWidgets);
    expect(find.textContaining('inst-1'), findsNothing);
  });

  testWidgets('El alta masiva pide confirmar el permiso de los tutores', (tester) async {
    await abrir(tester, 1366);
    final antes = motor().alumnosActivos.length;
    ctrl().abrirRecepcionSeccion(1);
    await tester.pumpAndSettle();
    await tocar(tester, 'btn-integrantes-alta-masiva');
    await tocar(tester, 'btn-toggle-csv-manual');
    await tester.enterText(
      find.byKey(const Key('input-pegar-csv-alta-masiva')),
      'nombre_tutor,whatsapp_tutor,nombre_alumno,apellidos_alumno,fecha_nacimiento,rama,cinta_actual\n'
      'Ana Solís,5544332211,Diego,Vega,12/04/2016,varonil,Blanca\n',
    );
    await tocar(tester, 'btn-revisar-csv-manual');
    await tocar(tester, 'btn-confirmar-alta-masiva');
    expect(motor().alumnosActivos.length, antes);
    expect(find.textContaining('Falta marcar'), findsOneWidget);
    await tocar(tester, 'alta-masiva-permiso');
    await tocar(tester, 'btn-confirmar-alta-masiva');
    expect(motor().alumnosActivos.length, antes + 1);
  });

  testWidgets('Historial de sueldos: pago extra con confirmación y se puede quitar',
      (tester) async {
    await abrir(tester, 360);
    motor().pagosSueldo.clear();
    final persona = contratar('Laura Ríos');
    ctrl().abrirRecepcionSeccion(7);
    await tester.pumpAndSettle();
    await tocar(tester, 'btn-pagar-sueldo-${persona.id}');
    expect(motor().pagosSueldo, isEmpty);
    await tocar(tester, 'btn-confirmar-pago-extra');
    final pago = motor().pagosSueldo.single;
    await tocar(tester, 'btn-historial-sueldo-${persona.id}');
    expect(find.textContaining('Pago extra ·'), findsOneWidget);
    expect(find.textContaining('1 pago ·'), findsOneWidget);
    await tocar(tester, 'btn-quitar-pago-${pago.id}');
    await tocar(tester, 'btn-confirmar-quitar-pago');
    expect(motor().pagosSueldo, isEmpty);
    expect(find.text('Todavía no hay pagos registrados.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Recepción no inscribe a un torneo con un peso inventado', (tester) async {
    await abrir(tester, 1366);
    ctrl().abrirRecepcionSeccion(4);
    await tester.pumpAndSettle();
    final campo = find.byKey(const Key('torneo-peso-recepcion')).first;
    expect(tester.widget<TextField>(campo).controller!.text, isEmpty);
  });

  testWidgets('Nada se desborda en celular: Escalafón, Precios y calendario',
      (tester) async {
    await abrir(tester, 360);
    ctrl().abrirRecepcionSeccion(8);
    await tester.pumpAndSettle();
    expect(find.text('Precio único'), findsOneWidget);
    expect(tester.takeException(), isNull);
    ctrl().abrirRecepcionSeccion(5);
    await tester.pumpAndSettle();
    final escalafon = find.textContaining('Escalafón').first;
    await tester.ensureVisible(escalafon);
    await tester.pumpAndSettle();
    await tester.tap(escalafon);
    await tester.pumpAndSettle();
    expect(find.text('ESCALAFÓN DE CINTAS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
