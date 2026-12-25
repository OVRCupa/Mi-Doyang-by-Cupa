import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

CambioRemoto _c(int n, String tipo, String id, Map<String, dynamic> p,
        {String rol = 'tutor', String usuario = 'tutor:tutor-laura'}) =>
    CambioRemoto(
      secuencia: n,
      id: 'outbox-FAMX-$n',
      tipoOperacion: tipo,
      entidadId: id,
      payload: p,
      rolOrigen: rol,
      usuarioOrigen: usuario,
      creadoEnIso: '2026-12-24T10:00:00.000',
    );

Map<String, dynamic> _solicitud({bool salud = false, bool aviso = true}) =>
    <String, dynamic>{
      'tutorIdOpcional': 'tutor-roberto',
      'nombreTutor': 'Eva',
      'whatsappTutor': '6621234567',
      'nombre': 'Leo',
      'apellidos': 'Paz',
      'fechaNacimientoIso': '2017-02-03',
      'rama': 'varonil',
      'declaracionPatriaPotestad': true,
      'aceptoAviso': aviso,
      'consentimientoSalud': salud,
      'alergiasOpcional': 'Nueces',
    };

void main() {
  test('La solicitud pública llega, sobrevive al guardado y se borra al atenderla', () {
    final m = MotorDoyang.demo();
    final antes = m.alumnos.length;
    final r = m.aplicarCambiosRemotos(<CambioRemoto>[
      _c(1, 'SOLICITAR_INSCRIPCION', 'sol-1', _solicitud(), rol: 'publico', usuario: 'qr'),
    ]);
    expect(r.omitidos, isEmpty);
    expect(r.avisos.single, contains('Leo Paz'));
    final s = MotorDoyang.fromJson(m.toJson()).solicitudesInscripcion.single;
    expect(s.tutorIdOpcional, isNull);
    expect(s.alergiasOpcional, isNull, reason: 'no dio permiso de salud');
    expect(m.alumnos, hasLength(antes));

    m.atenderSolicitud('sol-1', inscrita: false);
    expect(m.solicitudesInscripcion, isEmpty);
    expect(m.toJson().toString(), isNot(contains('Paz')));
  });

  test('De qué familia es lo dice la sesión; sin autorización no entra', () {
    final m = MotorDoyang.demo();
    final r = m.aplicarCambiosRemotos(<CambioRemoto>[
      _c(1, 'SOLICITAR_INSCRIPCION', 'sol-1', _solicitud(salud: true)),
      _c(2, 'SOLICITAR_INSCRIPCION', 'sol-2', _solicitud(aviso: false)),
      _c(3, 'SOLICITAR_INSCRIPCION', 'sol-3', _solicitud(), rol: 'instructor'),
    ]);
    expect(r.omitidos, hasLength(2));
    expect(m.solicitudesInscripcion.single.tutorIdOpcional, 'tutor-laura');
    expect(m.solicitudesInscripcion.single.alergiasOpcional, 'Nueces');
  });

  test('El tutor solo cambia la salud de sus hijos y con su permiso', () {
    final m = MotorDoyang.demo();
    final ajeno = m.alumnos.firstWhere((a) => a.tutorId != 'tutor-laura');
    final mio = m.alumnos.firstWhere((a) => a.tutorId == 'tutor-laura');
    Map<String, dynamic> p(String id, bool si) => <String, dynamic>{
          'alumnoId': id,
          'consentimientoSaludExpreso': si,
          'diagnosticoOpcional': 'Asma',
        };
    final r = m.aplicarCambiosRemotos(<CambioRemoto>[
      _c(1, 'ACTUALIZAR_SALUD_ALUMNO', ajeno.id, p(ajeno.id, true)),
      _c(2, 'ACTUALIZAR_SALUD_ALUMNO', mio.id, p(mio.id, false)),
      _c(3, 'ACTUALIZAR_SALUD_ALUMNO', mio.id, p(mio.id, true)),
    ]);
    expect(r.omitidos, hasLength(2));
    expect(m.obtenerAlumnoPorId(mio.id).diagnosticoOpcional, 'Asma');
    expect(m.obtenerTutorPorId('tutor-laura').consentimiento.consentimientoSaludExpreso, isTrue);

    m.revocarConsentimientoSaludTutor('tutor-laura', rolActor: RolUsuario.dueno);
    expect(m.obtenerAlumnoPorId(mio.id).diagnosticoOpcional, isNull);
  });

  test('Un cambio ajeno con mi mismo id no se toma como propio', () {
    final m = MotorDoyang.demo()..asignarPrefijoAparato('CAJA1');
    final r = m.aplicarCambiosRemotos(<CambioRemoto>[
      CambioRemoto(
        secuencia: 1,
        id: 'outbox-CAJA1-150~abc',
        tipoOperacion: 'SOLICITAR_INSCRIPCION',
        entidadId: 'sol-9',
        payload: _solicitud(),
        rolOrigen: 'publico',
        usuarioOrigen: 'qr',
        creadoEnIso: '2026-12-24T10:00:00.000',
      ),
    ]);
    expect(r.aplicados, 1);
  });
}
