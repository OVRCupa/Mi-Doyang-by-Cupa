import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_app/servicios/archivo_respaldo.dart';
import 'package:mi_doyang_app/servicios/utilidades_externas.dart';
import 'package:mi_doyang_app/widgets/respaldo_doyang.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

const _password = 'clave-de-prueba';

void main() {
  late ProviderContainer c;
  late AlmacenMemoriaDoyang almacen;
  Uint8List? archivo;
  MotorDoyang motor() => c.read(controladorDoyangProvider).motor;
  ControladorDoyang ctrl() => c.read(controladorDoyangProvider.notifier);

  Future<void> abrir(WidgetTester tester, double ancho) async {
    archivo = null;
    almacen = AlmacenMemoriaDoyang();
    await tester.binding.setSurfaceSize(Size(ancho, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    c = ProviderContainer(
      overrides: [
        almacenDoyangProvider.overrideWithValue(almacen),
        almacenConexionProvider.overrideWithValue(AlmacenMemoriaDoyang()),
        iniciarEnPantallaInicioProvider.overrideWithValue(false),
        archivosRespaldoProvider.overrideWithValue((
          guardar: (nombre, bytes) async {
            archivo = bytes;
            return nombre;
          },
          elegir: () async => archivo == null
              ? null
              : ArchivoSeleccionado(nombre: 'respaldo.zip', bytes: archivo!),
        )),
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

  test('sin la contraseña no se lee nada', () {
    final m = MotorDoyang.demo();
    final bytes = cifrarRespaldo(m, password: _password, creadoEnIso: ahoraIso());
    expect(latin1.decode(bytes).contains('Mateo'), isFalse);
    expect(
      jsonEncode(descifrarRespaldo(bytes, password: _password).motor.toJson()),
      jsonEncode(m.toJson()),
    );
    String fallo(Uint8List b, String p) {
      try {
        descifrarRespaldo(b, password: p);
        return 'abrió';
      } on FormatException catch (e) {
        return e.message;
      }
    }

    expect(fallo(bytes, 'otra-clave-larga'), contains('contraseña'));
    expect(fallo(bytes, ''), contains('contraseña'));
    final tocado = Uint8List.fromList(bytes);
    tocado[bytes.length ~/ 2] ^= 0xFF;
    expect(fallo(tocado, _password), isNot('abrió'));
    expect(fallo(Uint8List.fromList(<int>[1, 2, 3]), _password), isNot('abrió'));
    expect(fallo(Uint8List.sublistView(bytes, 0, 400), _password), isNot('abrió'));
  });

  for (final ancho in <double>[360, 1366]) {
    testWidgets('Respaldar y restaurar desde Ajustes a $ancho', (tester) async {
      await abrir(tester, ancho);
      final antes = motor().alumnosActivos.length;
      ctrl().abrirRecepcionSeccion(5);
      await tester.pumpAndSettle();
      await tocar(tester, 'fila-ajuste-respaldo');
      await tocar(tester, 'btn-crear-respaldo');
      await escribir(tester, 'input-password-respaldo', 'corta');
      await tocar(tester, 'btn-guardar-respaldo');
      expect(find.textContaining('al menos 10'), findsOneWidget);
      await escribir(tester, 'input-password-respaldo', _password);
      await escribir(tester, 'input-password-respaldo-2', _password);
      await tocar(tester, 'btn-guardar-respaldo');
      expect(archivo, isNotNull);
      expect(find.byKey(const Key('aviso-respaldo')), findsOneWidget);
      expect(motor().ultimoRespaldoIso, isNotNull);

      ctrl().ejecutarBajaArco(alumnoId: 'alumno-mateo');
      ctrl().darDeBajaAlumno(alumnoId: 'alumno-sofia', motivo: 'Se cambió de ciudad');
      await tester.pumpAndSettle();

      await tocar(tester, 'btn-restaurar-respaldo');
      await escribir(tester, 'input-abrir-respaldo', 'no-es-la-clave');
      await tocar(tester, 'btn-abrir-respaldo');
      expect(find.textContaining('La contraseña no es'), findsOneWidget);
      await escribir(tester, 'input-abrir-respaldo', _password);
      await tocar(tester, 'btn-abrir-respaldo');
      expect(tester.takeException(), isNull);
      await tocar(tester, 'btn-confirmar-restaurar');
      // Sofía regresa; la baja ARCO de Mateo se respeta.
      expect(motor().alumnosActivos.length, antes - 1);
      expect(motor().obtenerAlumnoPorId('alumno-sofia').activo, isTrue);
      expect(motor().obtenerAlumnoPorId('alumno-mateo').bloqueadoArco, isTrue);
      expect(almacen.copias, isNotEmpty);
      expect(almacen.datos!['empezadoEnIsoOpcional'], motor().empezadoEnIsoOpcional);
      expect(tester.takeException(), isNull);
    });
  }

  test('recuerda respaldar solo con datos de verdad y cada semana', () {
    final m = MotorDoyang.demo();
    expect(tocaRespaldar(m), isFalse);
    final mateo = m.alumnos.first.toJson()..['id'] = 'alumno-CAJA1-900';
    final tutor = m.tutores.first;
    m.empezarSinDatosDeEjemplo(nombreAcademia: 'Dojo');
    expect(tocaRespaldar(m), isFalse);
    m.tutores.add(tutor);
    m.alumnos.add(Alumno.fromJson(mateo));
    expect(tocaRespaldar(m), isTrue);
    m.registrarRespaldo();
    expect(tocaRespaldar(m), isFalse);
    addTearDown(() => relojDoyang = DateTime.now);
    relojDoyang = () => DateTime.now().add(const Duration(days: 8));
    expect(tocaRespaldar(m), isTrue);
  });

  testWidgets('El examen se cobra por transferencia con su referencia', (tester) async {
    await abrir(tester, 1366);
    final conv = motor().convocatoriasExamen.firstWhere((x) => !x.cerrada);
    ctrl().inscribirAExamen(
      convocatoriaId: conv.id,
      alumnoId: 'alumno-mateo',
      consentimientoTutorAceptado: true,
      excepcionAutorizada: true,
    );
    ctrl().abrirRecepcionSeccion(2);
    await tester.pumpAndSettle();
    await tocar(tester, 'btn-pagar-examen-transferencia-alumno-mateo');
    await escribir(tester, 'input-referencia-transferencia', '4111 1111 1111 1111');
    await tocar(tester, 'btn-confirmar-transferencia');
    expect(find.textContaining('No escribas números de tarjeta'), findsOneWidget);
    await escribir(tester, 'input-referencia-transferencia', 'SPEI 88321');
    await tocar(tester, 'btn-confirmar-transferencia');
    final t = motor().tickets.last;
    expect(t.metodoPago, MetodoPago.transferencia);
    expect(t.referenciaPagoOpcional, 'SPEI 88321');
    expect(find.text('Derecho pagado'), findsWidgets);
  });
}
