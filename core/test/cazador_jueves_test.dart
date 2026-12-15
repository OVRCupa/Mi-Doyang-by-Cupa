import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

const _hoy = '2026-12-17';

TutorFamilia _tutor(MotorDoyang m, String id) => m.registrarTutor(
      TutorFamilia(
        id: id,
        academiaId: m.academia.id,
        nombreCompleto: 'Tutor Ficticio',
        telefonoWhatsapp: '5500000000',
        correo: 'x@ejemplo.mx',
        parentesco: 'Tutor',
        consentimiento: ConsentimientoTutor(
          tutorId: id,
          declaracionPatriaPotestad: true,
          aceptoAvisoIntegral: true,
          consentimientoSaludExpreso: false,
          consentimientoFotoInterna: false,
          consentimientoPromociones: false,
          versionAviso: 'v',
          registradoEnIso: '2026-12-15T18:00:00Z',
        ),
      ),
    );

Alumno _alumno(MotorDoyang m, String id, String tutorId,
        {String desde = '2026-06-01', int clases = 99}) =>
    m.registrarAlumno(
      Alumno(
        id: id,
        academiaId: m.academia.id,
        tutorId: tutorId,
        nombre: 'Nino $id',
        apellidos: 'Ficticio',
        fechaNacimientoIso: '2015-01-01',
        sexoRama: SexoRama.varonil,
        gradoActualId: 'grado-6-kup',
        fechaUltimoGradoIso: desde,
        asistenciasEnGradoActual: clases,
        horarioGrupo: 'A',
        activo: true,
        bloqueadoArco: false,
        codigoQr: 'QR-$id',
      ),
    );

void main() {
  setUp(() => relojDoyang = () => DateTime(2026, 12, 15, 18, 30));
  tearDown(() => relojDoyang = DateTime.now);

  test('tras empezar, un cobro real no repite el folio de un cobro de practica', () {
    final m = MotorDoyang.demo();
    final practica = m.registrarCobro(
      tutorId: 'tutor-laura',
      abonosPorCargoId: <String, int>{'cargo-mens-sofia-2026-11': 10000},
      metodoPago: MetodoPago.efectivo,
    );
    final usados = m.tickets.map((t) => t.folio).toSet();
    expect(usados, contains(practica.folio));
    m.empezarSinDatosDeEjemplo(nombreAcademia: 'Real');
    _tutor(m, 't');
    _alumno(m, 'a', 't');
    final nuevos = <String>[];
    for (final c in m.generarMensualidadesFamilia(tutorId: 't', periodo: '2026-12')) {
      nuevos.add(m.registrarCobro(
        tutorId: 't',
        abonosPorCargoId: <String, int>{c.id: 100},
        metodoPago: MetodoPago.efectivo,
      ).folio);
      nuevos.add(m.registrarCobro(
        tutorId: 't',
        abonosPorCargoId: <String, int>{c.id: 100},
        metodoPago: MetodoPago.efectivo,
      ).folio);
    }
    expect(nuevos.toSet().intersection(usados), isEmpty);
  });

  test('quien cumple los meses el dia del examen se puede inscribir antes', () {
    final m = MotorDoyang(academia: MotorDoyang.demo().academia);
    _tutor(m, 't');
    _alumno(m, 'a', 't', desde: '2026-09-17');
    final ex = m.crearExamen(titulo: 'Ex', fechaIso: _hoy, sinodal: 'S');
    expect(
      m.evaluarElegibilidadExamen('a', fechaReferencia: DateTime(2026, 12, 17)).elegible,
      isTrue,
    );
    m.inscribirAlumnoExamen(
      convocatoriaId: ex.id,
      alumnoId: 'a',
      consentimientoTutorAceptado: true,
      rolActor: RolUsuario.recepcion,
    );
  });

  test('dos examenes el mismo dia: firmado el primero, toca el segundo', () {
    final m = MotorDoyang(academia: MotorDoyang.demo().academia);
    _tutor(m, 't');
    _alumno(m, 'a', 't');
    final a = m.crearExamen(titulo: 'Manana', fechaIso: _hoy, sinodal: 'S');
    final b = m.crearExamen(titulo: 'Tarde', fechaIso: _hoy, sinodal: 'S');
    final insc = m.inscribirAlumnoExamen(
      convocatoriaId: a.id,
      alumnoId: 'a',
      consentimientoTutorAceptado: true,
    );
    m.organizarBloquesExamen(
      convocatoriaId: a.id,
      bloques: <BloqueExamen>[BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00')],
    );
    m.asignarBloqueExamen(
        convocatoriaId: a.id, bloque: 1, inscripcionIdsEnOrden: <String>[insc.id]);
    m.firmarBloqueExamen(
        convocatoriaId: a.id, bloque: 1, firmadoPor: 'S', firmadoEnIso: '2026-12-17T16:00:00Z');
    expect(m.examenVigente(_hoy)!.id, b.id);
  });

  test('dos examenes: bloques, numeros y firma no se cruzan', () {
    final m = MotorDoyang(academia: MotorDoyang.demo().academia);
    _tutor(m, 't');
    _alumno(m, 'a', 't');
    final ids = <String>[];
    final inscs = <InscripcionExamen>[];
    for (final t in <String>['A', 'B']) {
      final ex = m.crearExamen(titulo: t, fechaIso: _hoy, sinodal: 'S');
      ids.add(ex.id);
      m.organizarBloquesExamen(convocatoriaId: ex.id, bloques: <BloqueExamen>[
        BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
      ]);
      inscs.add(m.inscribirAlumnoExamen(
          convocatoriaId: ex.id, alumnoId: 'a', consentimientoTutorAceptado: true));
    }
    expect(
      () => m.asignarBloqueExamen(
          convocatoriaId: ids[0], bloque: 1, inscripcionIdsEnOrden: <String>[inscs[1].id]),
      throwsArgumentError,
    );
    for (var i = 0; i < 2; i++) {
      m.asignarBloqueExamen(
          convocatoriaId: ids[i], bloque: 1, inscripcionIdsEnOrden: <String>[inscs[i].id]);
      m.registrarCobro(
        tutorId: 't',
        abonosPorCargoId: <String, int>{
          inscs[i].cargoId: m.cargos.firstWhere((c) => c.id == inscs[i].cargoId).saldoCentavos,
        },
        metodoPago: MetodoPago.efectivo,
      );
    }
    for (final s in SeccionExamen.values) {
      m.calificarSeccionExamen(
          inscripcionExamenId: inscs[0].id, seccion: s, calificacion: 9, evaluadoEnIso: '2026-12-17T16:00:00Z');
    }
    m.firmarBloqueExamen(
        convocatoriaId: ids[0], bloque: 1, firmadoPor: 'S', firmadoEnIso: '2026-12-17T16:00:00Z');
    expect(m.convocatoriasExamen[1].bloque(1)!.firmado, isFalse);
    expect(m.inscripcionesExamen[1].evaluacionOpcional, isNull);
    expect(m.alumnos.single.gradoActualId, isNot('grado-6-kup'));
  });

  test('fechas raras no crean examen', () {
    final m = MotorDoyang(academia: MotorDoyang.demo().academia);
    for (final f in <String>[
      '', '2026-02-29', '2026-13-01', '2026-1-5', '31/02/2026', '2026-12-17T10:00',
      '20261217', '+002026-12-17', '２０２６-12-17', '2026-12-17Z',
    ]) {
      expect(() => m.crearExamen(titulo: 'x', fechaIso: f, sinodal: 's'), throwsArgumentError,
          reason: f);
    }
    expect(m.crearExamen(titulo: 'x', fechaIso: '2028-02-29', sinodal: 's').fechaIso, '2028-02-29');
  });

  test('cerca de medianoche local: hoy, cobro, corte y ascenso quedan en el mismo dia', () {
    for (final hora in <DateTime>[
      DateTime(2026, 12, 17, 0, 1),
      DateTime(2026, 12, 17, 17, 59),
      DateTime(2026, 12, 17, 18, 1),
      DateTime(2026, 12, 17, 23, 59, 59),
    ]) {
      relojDoyang = () => hora;
      expect(hoyIso(), _hoy);
      final m = MotorDoyang(academia: MotorDoyang.demo().academia);
      _tutor(m, 't');
      _alumno(m, 'a', 't');
      final ex = m.crearExamen(titulo: 'x', fechaIso: hoyIso(), sinodal: 's');
      expect(m.examenVigente(hoyIso())!.id, ex.id);
      final insc = m.inscribirAlumnoExamen(
          convocatoriaId: ex.id, alumnoId: 'a', consentimientoTutorAceptado: true);
      final total = m.cargos.firstWhere((c) => c.id == insc.cargoId).saldoCentavos;
      m.registrarCobro(
          tutorId: 't',
          abonosPorCargoId: <String, int>{insc.cargoId: total},
          metodoPago: MetodoPago.efectivo);
      expect(m.calcularCorteCaja(fechaDiaIso: _hoy).totalCobradoCentavos, total);
      m.organizarBloquesExamen(convocatoriaId: ex.id, bloques: <BloqueExamen>[
        BloqueExamen(numero: 1, horaInicio: '09:00', horaFin: '10:00'),
      ]);
      m.asignarBloqueExamen(
          convocatoriaId: ex.id, bloque: 1, inscripcionIdsEnOrden: <String>[insc.id]);
      m.dictaminarExamen(inscripcionExamenId: insc.id, aprobado: true, evaluadoEnIso: ahoraIso());
      m.firmarBloqueExamen(
          convocatoriaId: ex.id, bloque: 1, firmadoPor: 's', firmadoEnIso: ahoraIso());
      expect(m.alumnos.single.fechaUltimoGradoIso, _hoy, reason: '$hora');
    }
  });

  test('una tablet con el reloj atrasado no pierde lo que manda sin aviso', () {
    final m = MotorDoyang.demo()..empezarSinDatosDeEjemplo(nombreAcademia: 'Real');
    _tutor(m, 't');
    _alumno(m, 'a', 't');
    // Se paso lista despues de empezar, pero el reloj de la tablet va 1 h atras.
    final r = m.aplicarCambiosRemotos(<CambioRemoto>[
      CambioRemoto.fromJson(<String, dynamic>{
        'secuencia': 1,
        'id': 'ev-1',
        'tipoOperacion': 'REGISTRAR_ASISTENCIA',
        'entidadId': 'as-1',
        'payload': <String, dynamic>{
          'id': 'as-1',
          'academiaId': m.academia.id,
          'alumnoId': 'a',
          'fechaDiaIso': '2026-12-15',
          'registradaEnIso': '2026-12-15T23:30:00Z',
          'metodo': 'qr',
          'registradaPorUsuarioId': 'i',
        },
        'rolOrigen': 'instructor',
        'usuarioOrigen': 'i',
        'creadoEnIso':
            relojDoyang().subtract(const Duration(hours: 1)).toUtc().toIso8601String(),
      }),
    ]);
    expect(m.asistencias.length + r.omitidos.length, 1, reason: 'se descarto en silencio');
  });
}
