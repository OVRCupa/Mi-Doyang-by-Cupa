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

  test('La familia retira su permiso médico y solo el suyo', () {
    final m = MotorDoyang.demo();
    final mio = m.alumnos.firstWhere((a) => a.tutorId == 'tutor-laura');
    final r = m.aplicarCambiosRemotos(<CambioRemoto>[
      _c(1, 'ACTUALIZAR_SALUD_ALUMNO', mio.id, <String, dynamic>{
        'alumnoId': mio.id,
        'consentimientoSaludExpreso': true,
        'diagnosticoOpcional': 'Asma',
      }),
      _c(2, 'SOLICITAR_INSCRIPCION', 'sol-1', _solicitud(salud: true)),
      _c(3, 'REVOCAR_CONSENTIMIENTO_SALUD', 'tutor-roberto',
          <String, dynamic>{'tutorId': 'tutor-roberto'}),
      _c(4, 'REVOCAR_CONSENTIMIENTO_SALUD', 'tutor-laura',
          <String, dynamic>{'tutorId': 'tutor-laura'}),
    ]);
    expect(r.omitidos.single.id, 'outbox-FAMX-3');
    expect(m.obtenerAlumnoPorId(mio.id).diagnosticoOpcional, isNull);
    expect(m.solicitudesInscripcion.single.alergiasOpcional, isNull);
    expect(
      m.obtenerTutorPorId('tutor-laura').consentimiento.consentimientoSaludExpreso,
      isFalse,
    );
    expect(m.toJson().toString(), isNot(contains('Asma')));
  });

  test('No se paga un sueldo que no se ha capturado', () {
    final m = MotorDoyang.demo();
    m.guardarPersonalAcademia(
      nombre: 'Laura Ríos',
      puestoId: m.guardarPuestoPersonal(nombre: 'Instructor').id,
      montoSueldoCentavos: 250000,
      periodoSueldo: PeriodoSueldo.values.first,
    );
    final i = m.personalAcademia.indexWhere((p) => p.activo);
    final json = m.toJson();
    final personal = (json['personalAcademia'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    personal[i]['montoSueldoCentavos'] = 0;
    final sin = MotorDoyang.fromJson(json);
    final antes = sin.pagosSueldo.length;
    final id = sin.personalAcademia[i].id;
    expect(
      () => sin.marcarPagoMesPersonal(
        personalId: id,
        anio: 2026,
        mes: 12,
        indiceCasilla: 0,
        fechaCasillaIso: '2026-12-01',
      ),
      throwsStateError,
    );
    expect(() => sin.registrarPagoSueldo(personalId: id), throwsStateError);
    expect(sin.pagosSueldo, hasLength(antes));
  });

  test('Inicio anuncia el examen de hoy una sola vez', () {
    final m = MotorDoyang.demo();
    m.eventosCalendario.clear();
    final conv = m.convocatoriasExamen.firstWhere((c) => !c.cerrada);
    final dia = conv.fechaIso.substring(0, 10);
    List<String> hoy() => m
        .proximasFechas(rolActor: RolUsuario.dueno, desdeIso: dia)
        .where((f) => f.tipo == TipoEventoCalendario.examen && f.fechaIso == dia)
        .map((f) => f.titulo)
        .toList();
    expect(hoy(), contains(conv.titulo));
    m.guardarEventoCalendario(
      titulo: 'Examen de grados',
      tipo: TipoEventoCalendario.examen,
      fechaInicioIso: dia,
      todoElDia: true,
      destino: DestinoEventoCalendario.general,
      rolActor: RolUsuario.dueno,
      actorUsuarioId: 'dueno-1',
    );
    expect(hoy(), <String>['Examen de grados']);
  });

  test('Importar sin permiso confirmado no guarda ni da por hecho el permiso', () {
    final m = MotorDoyang.demo();
    const base = 'nombre_tutor,whatsapp_tutor,nombre_alumno,apellidos_alumno,fecha_nacimiento,rama,cinta_actual';
    const fila = 'Ana Solís,5544332211,Diego,Vega,12/04/2016,varonil,Blanca';
    expect(importarAlumnosDesdeCsv(m, '$base\n$fila\n').alumnosRegistrados, 0);
    expect(
      importarAlumnosDesdeCsv(m, '$base,patria_potestad\n$fila,NO\n', permisoConfirmado: true)
          .alumnosRegistrados,
      0,
    );
    expect(
      importarAlumnosDesdeCsv(m, '$base\n$fila\n', permisoConfirmado: true).alumnosRegistrados,
      1,
    );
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
