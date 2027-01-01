import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/almacen_doyang.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/estado/vista_familia.dart';
import 'package:mi_doyang_app/main.dart';
import 'package:mi_doyang_app/servicios/generador_pdf_credenciales.dart';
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
    motor().gruposAcademia.clear();
    motor().guardarGrupoAcademia(
      id: 'g-mateo',
      nombre: 'Tigres',
      nivel: NivelGrupo.principiante,
      diasTexto: 'Todos',
      horarioPorDia: <int, HorarioDiaGrupo>{
        for (var d = 1; d <= 7; d++)
          d: HorarioDiaGrupo(diaSemana: d, horaInicio: '17:00', horaFin: '18:00'),
      },
      instructorId: 'inst-1',
      alumnosIds: const <String>['alumno-mateo'],
    );
  }

  Future<void> tocar(WidgetTester tester, String llave) async {
    final f = find.byKey(Key(llave));
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  for (final ancho in <double>[360, 1366]) {
    testWidgets('Avisar a un grupo desde su tarjeta a $ancho', (tester) async {
      String? copiado;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (m) async {
          if (m.method == 'Clipboard.setData') {
            copiado = (m.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await abrir(tester, ancho);
      ctrl().abrirRecepcionSeccion(6);
      await tester.pumpAndSettle();
      await tocar(tester, 'btn-avisar-grupo-g-mateo');
      await tocar(tester, 'btn-publicar-aviso');
      expect(find.text('Escribe el título y el mensaje.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('input-aviso-titulo')), 'Sin clase');
      await tester.enterText(
        find.byKey(const Key('input-aviso-mensaje')),
        'El viernes descansamos.',
      );
      await tocar(tester, 'btn-publicar-aviso');
      final aviso = motor().eventosCalendario.last;
      expect(aviso.esAviso, isTrue);
      expect(aviso.gruposIds, <String>['g-mateo']);
      final tutor = motor().obtenerAlumnoPorId('alumno-mateo').tutorId;
      expect(find.byKey(Key('aviso-familia-$tutor')), findsOneWidget);
      await tocar(tester, 'btn-copiar-aviso');
      expect(copiado, contains('El viernes descansamos.'));
      await tocar(tester, 'btn-listo-aviso');

      await tocar(tester, 'btn-avisos');
      expect(find.text('Sin clase'), findsOneWidget);
      await tocar(tester, 'btn-quitar-aviso-${aviso.id}');
      expect(motor().eventosCalendario.any((e) => e.id == aviso.id), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  test('la app de la familia ve el aviso de grupo que le mandó el servidor', () {
    final m = MotorDoyang.demo();
    final aviso = m.guardarEventoCalendario(
      titulo: 'Sin clase',
      tipo: TipoEventoCalendario.aviso,
      fechaInicioIso: '2027-01-04',
      todoElDia: true,
      destino: DestinoEventoCalendario.grupos,
      gruposIds: const <String>['g-mateo'],
    );
    final mateo = m.obtenerAlumnoPorId('alumno-mateo');
    Map<String, dynamic> vista({bool conGrupos = false}) => <String, dynamic>{
          'academia': m.academia.toJson(),
          'grados': <Object>[for (final g in m.grados) g.toJson()],
          'tutores': <Object>[m.obtenerTutorPorId(mateo.tutorId).toJson()],
          'alumnos': <Object>[mateo.toJson()],
          'eventosCalendario': <Object>[aviso.toJson()],
          if (conGrupos)
            'gruposAcademia': <Object>[
              <String, dynamic>{
                'id': 'g-mateo',
                'academiaId': m.academia.id,
                'nombre': 'Tigres',
                'diasTexto': 'Lunes',
                'horaInicio': '17:00',
                'horaFin': '18:00',
                'alumnosIds': <String>['alumno-mateo'],
                'activo': true,
              },
            ],
        };
    for (final conGrupos in <bool>[false, true]) {
      final familia = motorDesdeVistaFamilia(
        vista(conGrupos: conGrupos),
        academiaId: m.academia.id,
        usuarioId: 'u',
        prefijo: 'FAM1',
        secuenciaInterna: 1,
      );
      expect(
        familia
            .eventosVisiblesPara(rolActor: RolUsuario.tutor, tutorId: mateo.tutorId)
            .map((e) => e.id),
        <String>[aviso.id],
      );
    }
  });

  testWidgets('Pase de lista con lector QR en la computadora', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await abrir(tester, 1366);
    ctrl().cambiarRolActivo(RolUsuario.instructor);
    ctrl().salirDeInicio();
    await tester.pumpAndSettle();
    await tocar(tester, 'btn-pase-qr');
    Future<void> leer(String codigo) async {
      await tester.enterText(find.byKey(const Key('input-pase-qr')), codigo);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    final mateo = motor().obtenerAlumnoPorId('alumno-mateo');
    await leer('no-existe');
    expect(find.textContaining('no es de un alumno activo'), findsOneWidget);
    await leer(motor().obtenerAlumnoPorId('alumno-diego').codigoQr);
    expect(find.textContaining('no está en esta clase'), findsOneWidget);
    await leer(mateo.codigoQr);
    expect(find.text('${mateo.nombreCompleto} asistió.'), findsOneWidget);
    await leer(mateo.codigoQr);
    expect(find.textContaining('ya estaba marcado'), findsOneWidget);
    await tocar(tester, 'btn-terminar-pase-qr');
    final hoy = motor()
        .asistencias
        .where((a) => a.alumnoId == mateo.id && a.fechaDiaIso == hoyIso())
        .toList();
    expect(hoy.single.estado, EstadoAsistencia.presente);
    expect(hoy.single.metodo, MetodoAsistencia.qr);
    expect(
      motor().asistencias.any((a) => a.alumnoId == 'alumno-diego' && a.fechaDiaIso == hoyIso()),
      isFalse,
    );
    debugDefaultTargetPlatformOverride = null;
  });

  test('las credenciales salen aunque haya muchos alumnos y nombres raros', () async {
    final m = MotorDoyang.demo();
    final base = m.alumnos.first;
    final bytes = await generarPdfCredenciales(
      academia: m.academia,
      grupo: 'Tigres 🐯',
      alumnos: <Alumno>[
        for (var i = 0; i < 23; i++)
          base.copyWith(nombre: 'Ñandú José $i 🥋', apellidos: 'De la Peña y González ' * 2),
      ],
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
