import 'dart:convert';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

/// Un servidor de mentira: guarda en orden lo que mandan los aparatos.
class _Nube {
  final cambios = <CambioRemoto>[];

  void recibir(MotorDoyang m, {String rol = 'dueno', String usuario = 'u-dueno'}) {
    for (var i = 0; i < m.colaOutbox.length; i++) {
      final e = m.colaOutbox[i];
      if (e.sincronizado) continue;
      cambios.add(
        CambioRemoto(
          secuencia: cambios.length + 1,
          id: e.id,
          tipoOperacion: e.tipoOperacion,
          entidadId: e.entidadId,
          payload: jsonDecode(jsonEncode(e.payload)) as Map<String, dynamic>,
          rolOrigen: rol,
          usuarioOrigen: usuario,
          creadoEnIso: e.creadoEnIso,
        ),
      );
      m.colaOutbox[i] = e.copyWith(sincronizado: true);
    }
  }

  ResultadoCambiosRemotos entregar(MotorDoyang m) => m.aplicarCambiosRemotos(cambios);
}

MotorDoyang _copia(MotorDoyang m, String prefijo) =>
    MotorDoyang.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>)
      ..asignarPrefijoAparato(prefijo);

void main() {
  late MotorDoyang a;
  late MotorDoyang b;
  late _Nube nube;

  setUp(() {
    final base = MotorDoyang.demo()..colaOutbox.clear();
    a = _copia(base, 'CAJA1');
    b = _copia(base, 'TAB1');
    nube = _Nube();
  });

  /// Lo que se ve en las dos pantallas tiene que ser lo mismo.
  void iguales() {
    Object limpio(MotorDoyang m) {
      final j = jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>;
      return <String, dynamic>{
        for (final k in <String>[
          'academia', 'grados', 'tutores', 'alumnos', 'cargos', 'cierresCaja',
          'convocatoriasExamen', 'inscripcionesExamen', 'productosEquipo',
          'pedidosEquipo', 'torneos', 'inscripcionesTorneo', 'puestosPersonal',
          'personalAcademia', 'pagosSueldo', 'gruposAcademia', 'eventosCalendario',
        ])
          k: j[k],
      };
    }

    expect(limpio(b), limpio(a));
  }

  void pasar() {
    nube.recibir(a);
    final r = nube.entregar(b);
    expect(r.omitidos.map((o) => '${o.tipoOperacion}: ${o.motivo}'), isEmpty);
    iguales();
  }

  test('Academia, alumnos, grupos, calendario y nómina llegan al otro aparato', () {
    a.actualizarAcademia(a.academia.copyWith(mensualidadBaseCentavos: 91000));
    a.guardarGradoCinta(a.grados.first.copyWith(costoExamenCentavos: 12300));
    a.editarAlumno(alumnoId: 'alumno-mateo', nombre: 'Mateo Uriel');
    final g = a.guardarGrupoAcademia(nombre: 'Nuevo', diasTexto: 'Lun', horaInicio: '16:00', horaFin: '17:00', horarioPorDia: <int, HorarioDiaGrupo>{1: HorarioDiaGrupo(diaSemana: 1, horaInicio: '16:00', horaFin: '17:00')}, instructorId: 'x');
    a.guardarGrupoAcademia(id: g.id, nombre: 'Otro nombre', diasTexto: 'Lun', horaInicio: '16:00', horaFin: '17:00', horarioPorDia: <int, HorarioDiaGrupo>{1: HorarioDiaGrupo(diaSemana: 1, horaInicio: '16:00', horaFin: '17:00')}, instructorId: 'x');
    final e = a.guardarEventoCalendario(
      titulo: 'Junta',
      todoElDia: true,
      tipo: TipoEventoCalendario.values.first,
      fechaInicioIso: '2027-03-01',
      destino: DestinoEventoCalendario.values.first,
    );
    a.guardarPuestoPersonal(id: 'puesto-aux', nombre: 'Auxiliar');
    final p = a.guardarPersonalAcademia(
      nombre: 'Ana',
      puestoId: 'puesto-aux',
      montoSueldoCentavos: 100000,
      periodoSueldo: PeriodoSueldo.semanal,
    );
    final pago = a.registrarPagoSueldo(personalId: p.id);
    pasar();
    expect(b.pagosSueldo.any((x) => x.id == pago.id), isTrue);

    a.eliminarEventoCalendario(eventoId: e.id);
    a.desmarcarPagoMesPersonal(pagoSueldoId: pago.id);
    pasar();
  });

  test('Todo el examen llega igual: grupos, bloques, números, asistencia y firma', () {
    final conv = a.crearExamen(
      titulo: 'Examen',
      fechaIso: '2027-03-20',
      sinodal: 'Sinodal',
    );
    pasar();
    a.cambiarDatosExamen(
      convocatoriaId: conv.id,
      titulo: 'Examen de marzo',
      fechaIso: '2027-03-21',
      sinodal: 'Otro',
    );
    final ge = a.guardarGrupoExamen(convocatoriaId: conv.id, nombre: 'Azul');
    final ids = <String>[
      for (final al in a.alumnosActivos)
        if (a.obtenerSiguienteGrado(al.gradoActualId) != null)
          a
              .inscribirAlumnoExamen(
                convocatoriaId: conv.id,
                alumnoId: al.id,
                consentimientoTutorAceptado: true,
                excepcionAutorizada: true,
              )
              .id,
    ];
    a.moverInscripcionesAGrupoExamen(
      convocatoriaId: conv.id,
      inscripcionIds: ids,
      grupoExamenId: ge.id,
    );
    a.organizarBloquesExamen(
      convocatoriaId: conv.id,
      calificacionMinima: 6,
      bloques: <BloqueExamen>[
        for (final n in <int>[1, 2])
          BloqueExamen(
            numero: n,
            horaInicio: '09:00',
            horaFin: '10:00',
            modo: ModoCalificacionBloque.values.first,
          ),
      ],
    );
    a.asignarBloqueExamen(convocatoriaId: conv.id, bloque: 1, inscripcionIdsEnOrden: ids);
    a.asignarBloqueExamen(
      convocatoriaId: conv.id,
      bloque: 1,
      inscripcionIdsEnOrden: ids.reversed.skip(1).toList(),
    );
    pasar();
    a.asignarBloqueExamen(
      convocatoriaId: conv.id,
      bloque: 2,
      inscripcionIdsEnOrden: <String>[ids.last],
    );
    a.marcarInvitacionesExamenEnviadas(
      inscripcionIds: ids,
      enviadasEnIso: '2027-03-01T10:00:00',
    );
    a.fijarNumerosExamen(conv.id);
    a.marcarPresenciaExamen(inscripcionExamenId: ids.first, presente: true);
    a.marcarPresenciaExamen(inscripcionExamenId: ids.last, presente: false);
    pasar();

    a.eliminarGrupoExamen(convocatoriaId: conv.id, grupoExamenId: ge.id);
    a.deshacerInscripcionExamen(inscripcionId: ids.last);
    pasar();
  });

  test('Dos aparatos cambian datos distintos del mismo alumno: quedan los dos', () {
    a.editarAlumno(alumnoId: 'alumno-mateo', nombre: 'Mateo A');
    b.guardarCuotasAlumno(
      alumnoId: 'alumno-mateo',
      mensualidadCentavos: 40000,
      examenCentavos: null,
      torneoCentavos: null,
    );
    nube
      ..recibir(a)
      ..recibir(b)
      ..entregar(a)
      ..entregar(b);
    for (final m in <MotorDoyang>[a, b]) {
      final x = m.obtenerAlumnoPorId('alumno-mateo');
      expect((x.nombre, x.cuotaMensualCentavosOpcional), ('Mateo A', 40000));
    }
  });

  test('El mismo dato en dos aparatos: los dos terminan con el último', () {
    a.editarAlumno(alumnoId: 'alumno-mateo', nombre: 'Primero');
    b.editarAlumno(alumnoId: 'alumno-mateo', nombre: 'Segundo');
    nube
      ..recibir(a)
      ..recibir(b)
      ..entregar(a)
      ..entregar(b);
    expect(a.obtenerAlumnoPorId('alumno-mateo').nombre, 'Segundo');
    expect(b.obtenerAlumnoPorId('alumno-mateo').nombre, 'Segundo');
  });

  test('Equipo y torneo llegan con su cargo, existencias, pago y entrega', () {
    final pedido = a.crearPedidoEquipo(
      alumnoId: 'alumno-mateo',
      productoId: a.productosEquipo.first.id,
      cantidad: 1,
    );
    final abierto = a.torneos.firstWhere((t) => t.abierto);
    final libre = a.alumnosActivos.firstWhere(
      (x) => !a.inscripcionesTorneo
          .any((i) => i.torneoId == abierto.id && i.alumnoId == x.id),
    );
    final insc = a.inscribirAlumnoTorneo(
      torneoId: abierto.id,
      alumnoId: libre.id,
      modalidad: ModalidadTorneo.poomsae,
      pesoKgRegistrado: 41,
      categoriaDivision: 'Cadetes',
      responsivaTutorAceptada: true,
    );
    a.registrarMedallaTorneo(inscripcionTorneoId: insc.id, medalla: MedallaTorneo.oro);
    a.registrarCobro(
      tutorId: pedido.tutorId,
      abonosPorCargoId: <String, int>{pedido.cargoId: pedido.totalCentavos},
      metodoPago: MetodoPago.efectivo,
    );
    a.entregarPedidoEquipo(pedidoId: pedido.id);
    pasar();
  });

  test('Baja ARCO y revocar salud se aplican también en el otro aparato', () {
    final t = a.obtenerAlumnoPorId('alumno-mateo').tutorId;
    a.revocarConsentimientoSaludTutor(t, rolActor: RolUsuario.dueno);
    pasar();
    a.ejecutarBajaArcoTutorOAlumno(alumnoId: 'alumno-mateo', ejecutadoPorId: 'dueno-1');
    a.exportarExpedienteArcoJson(a.tutores.last.id);
    // Una edición que venía en camino no trae de regreso los datos.
    b.editarAlumno(alumnoId: 'alumno-mateo', nombre: 'Mateo');
    nube
      ..recibir(b)
      ..recibir(a)
      ..entregar(b)
      ..entregar(a);
    for (final m in <MotorDoyang>[a, b]) {
      final x = m.alumnos.firstWhere((y) => y.id == 'alumno-mateo');
      expect((x.nombre, x.bloqueadoArco), ('REGISTRO CANCELADO', true));
    }
  });

  test('Una firma hecha aquí no se pierde porque el otro cambió el horario', () {
    final conv = a.crearExamen(titulo: 'E', fechaIso: '2027-03-20', sinodal: 'S');
    BloqueExamen bloque(int n, String hora) => BloqueExamen(
          numero: n,
          horaInicio: hora,
          horaFin: '12:00',
          modo: ModoCalificacionBloque.values.first,
        );
    a.organizarBloquesExamen(
      convocatoriaId: conv.id,
      bloques: <BloqueExamen>[bloque(1, '09:00'), bloque(2, '10:00')],
    );
    pasar();
    final i = b.convocatoriasExamen.indexWhere((c) => c.id == conv.id);
    final c = b.convocatoriasExamen[i];
    b.convocatoriasExamen[i] = c.copyWith(
      bloques: <BloqueExamen>[
        c.bloque(1)!.copyWith(firmadoPorOpcional: 'S', firmadoEnIsoOpcional: '2027-03-20'),
        c.bloque(2)!,
      ],
    );
    a.organizarBloquesExamen(
      convocatoriaId: conv.id,
      bloques: <BloqueExamen>[bloque(1, '08:00'), bloque(2, '11:00')],
    );
    nube
      ..recibir(a)
      ..entregar(b);
    expect(b.convocatoriasExamen[i].bloque(1)!.firmado, isTrue);
    expect(b.convocatoriasExamen[i].bloque(2)!.horaInicio, '11:00');
  });

  group('Lo que pide una familia', () {
    test('Un pedido usa el precio de la academia, avisa y no toca a otros niños', () {
      final prod = a.productosEquipo.first;
      final mateo = a.obtenerAlumnoPorId('alumno-mateo');
      final fam = _copia(a, 'F1');
      fam.productosEquipo[0] = prod.copyWith(precioCentavos: 1);
      fam.crearPedidoEquipo(alumnoId: mateo.id, productoId: prod.id, cantidad: 1);
      nube.recibir(fam, rol: 'tutor', usuario: 'tutor:${mateo.tutorId}');
      final r = nube.entregar(a);
      expect(r.omitidos, isEmpty);
      expect(r.avisos.single, contains('pidió 1'));
      expect(a.pedidosEquipo.last.totalCentavos, prod.precioCentavos);
      expect(a.cargos.last.totalCentavos, prod.precioCentavos);
      expect(a.productosEquipo.first.existencias, prod.existencias - 1);

      final otro = _copia(a, 'F2')..colaOutbox.clear();
      otro.crearPedidoEquipo(alumnoId: mateo.id, productoId: prod.id, cantidad: 1);
      nube.recibir(otro, rol: 'tutor', usuario: 'tutor:otra-familia');
      expect(nube.entregar(a).omitidos.single.motivo, contains('no es de esa familia'));
    });

    test('No puede mandar cambios de recepción', () {
      final fam = _copia(a, 'F1');
      fam.editarAlumno(alumnoId: 'alumno-mateo', nombre: 'X');
      fam.actualizarAcademia(fam.academia.copyWith(mensualidadBaseCentavos: 1));
      nube.recibir(fam, rol: 'tutor', usuario: 'tutor:x');
      expect(nube.entregar(a).omitidos, hasLength(2));
    });
  });
}
