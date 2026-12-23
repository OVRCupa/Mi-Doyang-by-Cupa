// 21 dic · La autorización del tutor siempre se pregunta: casillas sin marcar,
// datos médicos solo con permiso y enlace al aviso de privacidad.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/theme/tema_doyang.dart';
import 'package:mi_doyang_app/widgets/asistente_nuevo_alumno.dart';
import 'package:mi_doyang_app/widgets/aviso_privacidad.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  late ProviderContainer c;

  setUp(() {
    c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        sincronizacionAutomaticaProvider.overrideWithValue(false),
      ],
    );
  });
  tearDown(() => c.dispose());

  MotorDoyang motor() => c.read(controladorDoyangProvider).motor;
  Finder k(String llave) => find.byKey(Key(llave));
  Finder campo(String etiqueta) => find.widgetWithText(TextField, etiqueta);

  Future<void> tocar(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> abrirAsistente(WidgetTester t, Size tamano) async {
    await t.binding.setSurfaceSize(tamano);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await c.read(controladorDoyangProvider.notifier).cargado;
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: construirTemaDoyang(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  key: const Key('abrir'),
                  onPressed: () => mostrarAsistenteNuevoAlumno(context),
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tocar(t, k('abrir'));
  }

  Future<void> llenarHastaRevisar(
    WidgetTester t, {
    bool conSalud = false,
  }) async {
    await t.enterText(campo('Nombre completo del tutor'), 'Rosa Prueba');
    await t.enterText(campo('WhatsApp del tutor'), '6625550011');
    await tocar(t, k('nuevo-alumno-siguiente'));
    await t.enterText(campo('Nombre(s) del alumno'), 'Iker');
    await t.enterText(campo('Apellidos del alumno'), 'Prueba');
    await t.enterText(campo('Fecha de nacimiento'), '10/05/2016');
    await tocar(t, k('nuevo-alumno-siguiente'));
    await tocar(t, k('nuevo-alumno-siguiente'));
    // Sin permiso no aparecen los campos médicos.
    expect(campo('Alergias (opcional)'), findsNothing);
    if (conSalud) {
      await tocar(t, k('nuevo-alumno-consentimiento-salud'));
      await t.enterText(campo('Alergias (opcional)'), 'Penicilina');
    }
    await tocar(t, k('nuevo-alumno-siguiente'));
  }

  Alumno? alumnoNuevo() =>
      motor().alumnos.where((a) => a.nombre == 'Iker').firstOrNull;

  for (final tamano in <Size>[const Size(360, 740), const Size(1280, 800)]) {
    testWidgets(
      'alta sin marcar la autorización no inscribe a ${tamano.width}',
      (t) async {
        await abrirAsistente(t, tamano);
        await llenarHastaRevisar(t);
        expect(
          t.widget<CheckboxListTile>(k('nuevo-alumno-patria-potestad')).value,
          isFalse,
        );
        expect(
          t.widget<CheckboxListTile>(k('nuevo-alumno-aviso')).value,
          isFalse,
        );
        expect(k('enlace-aviso-privacidad'), findsOneWidget);

        await tocar(t, k('nuevo-alumno-siguiente'));
        expect(alumnoNuevo(), isNull);
        expect(find.textContaining('Marca las dos casillas'), findsOneWidget);

        await tocar(t, k('nuevo-alumno-patria-potestad'));
        await tocar(t, k('nuevo-alumno-siguiente'));
        expect(alumnoNuevo(), isNull);

        await tocar(t, k('nuevo-alumno-aviso'));
        await tocar(t, k('nuevo-alumno-siguiente'));
        final a = alumnoNuevo()!;
        expect(a.alergiasCuidadosOpcional, isNull);
        expect(a.tipoSangreOpcional, isNull);
        expect(a.tipoSeguroOpcional, isNull);
        final tutor = motor().tutores.firstWhere((x) => x.id == a.tutorId);
        expect(tutor.consentimiento.consentimientoSaludExpreso, isFalse);
        expect(t.takeException(), isNull);
      },
    );
  }

  for (final tamano in <Size>[const Size(360, 740), const Size(1280, 800)]) {
    testWidgets(
      'los datos médicos se guardan solo con el permiso a ${tamano.width}',
      (t) async {
        await abrirAsistente(t, tamano);
        await llenarHastaRevisar(t, conSalud: true);
        await tocar(t, k('nuevo-alumno-patria-potestad'));
        await tocar(t, k('nuevo-alumno-aviso'));
        await tocar(t, k('nuevo-alumno-siguiente'));
        final a = alumnoNuevo()!;
        expect(a.alergiasCuidadosOpcional, 'Penicilina');
        final tutor = motor().tutores.firstWhere((x) => x.id == a.tutorId);
        expect(tutor.consentimiento.consentimientoSaludExpreso, isTrue);
        expect(t.takeException(), isNull);
      },
    );
  }

  test('el aviso apunta a la página legal de OVR CUPA', () {
    expect(urlAvisoPrivacidad, 'https://www.ovrcupa.com/legal');
  });
}
