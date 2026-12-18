import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  group('16 · Calendario de eventos', () {
    test('Visibilidad por destino: General, Grupos (cambio de grupo) y Alumnos específicos', () {
      final motor = MotorDoyang.demo();
      final hijos = motor.alumnosActivos;
      final hijoA = hijos[0];
      final hijoB = hijos[1];

      final grupoA = motor.guardarGrupoAcademia(
        nombre: 'Infantil A',
        diasTexto: 'Lun, Mié',
        horaInicio: '17:00',
        horaFin: '18:00',
        instructorId: 'inst-1',
      );
      final grupoB = motor.guardarGrupoAcademia(
        nombre: 'Juvenil',
        diasTexto: 'Mar, Jue',
        horaInicio: '18:00',
        horaFin: '19:00',
        instructorId: 'inst-2',
      );
      motor.actualizarAlumnoEnGrupo(grupoId: grupoA.id, alumnoId: hijoA.id, asignar: true);
      motor.actualizarAlumnoEnGrupo(grupoId: grupoB.id, alumnoId: hijoB.id, asignar: true);

      final evtGen = motor.guardarEventoCalendario(
        titulo: 'Posada navideña',
        tipo: TipoEventoCalendario.convivio,
        fechaInicioIso: '2026-12-18',
        todoElDia: true,
        destino: DestinoEventoCalendario.general,
      );
      final evtGrupoA = motor.guardarEventoCalendario(
        titulo: 'Clase especial Infantil A',
        tipo: TipoEventoCalendario.claseEspecial,
        fechaInicioIso: '2026-12-19',
        horaInicioOpcional: '09:00',
        horaFinOpcional: '11:00',
        destino: DestinoEventoCalendario.grupos,
        gruposIds: <String>[grupoA.id],
      );
      final evtSoloHijoB = motor.guardarEventoCalendario(
        titulo: 'Selección combate',
        tipo: TipoEventoCalendario.torneo,
        fechaInicioIso: '2026-12-20',
        horaInicioOpcional: '10:00',
        horaFinOpcional: '12:00',
        destino: DestinoEventoCalendario.alumnos,
        alumnosIds: <String>[hijoB.id],
      );

      // Familia de hijoA ve General + GrupoA, NO ve evento de hijoB.
      final visiblesHijoA = motor.eventosVisiblesPara(
        rolActor: RolUsuario.tutor,
        tutorId: hijoA.tutorId,
        alumnoIdOpcional: hijoA.id,
      );
      expect(visiblesHijoA.map((e) => e.id), containsAll(<String>[evtGen.id, evtGrupoA.id]));
      if (hijoA.tutorId != hijoB.tutorId) {
        expect(visiblesHijoA.map((e) => e.id), isNot(contains(evtSoloHijoB.id)));
      }

      // Si hijoA cambia de GrupoA a GrupoB, deja de ver evtGrupoA.
      motor.actualizarAlumnoEnGrupo(grupoId: grupoA.id, alumnoId: hijoA.id, asignar: false);
      motor.actualizarAlumnoEnGrupo(grupoId: grupoB.id, alumnoId: hijoA.id, asignar: true);
      final trasCambio = motor.eventosVisiblesPara(
        rolActor: RolUsuario.tutor,
        tutorId: hijoA.tutorId,
        alumnoIdOpcional: hijoA.id,
      );
      expect(trasCambio.map((e) => e.id), isNot(contains(evtGrupoA.id)));
      expect(trasCambio.map((e) => e.id), contains(evtGen.id));
    });

    test('Instructor no puede crear evento General ni editar evento de otro', () {
      final motor = MotorDoyang.demo();
      final grupo1 = motor.guardarGrupoAcademia(
        nombre: 'Grupo 1',
        diasTexto: 'Lun',
        horaInicio: '16:00',
        horaFin: '17:00',
        instructorId: 'inst-1',
      );
      expect(
        () => motor.guardarEventoCalendario(
          titulo: 'Cierre general',
          tipo: TipoEventoCalendario.sinClases,
          fechaInicioIso: '2026-12-24',
          todoElDia: true,
          destino: DestinoEventoCalendario.general,
          rolActor: RolUsuario.instructor,
          actorUsuarioId: 'inst-1',
        ),
        throwsStateError,
      );

      final evtPropio = motor.guardarEventoCalendario(
        titulo: 'Repaso poomsae',
        tipo: TipoEventoCalendario.claseEspecial,
        fechaInicioIso: '2026-12-21',
        horaInicioOpcional: '16:00',
        horaFinOpcional: '17:00',
        destino: DestinoEventoCalendario.grupos,
        gruposIds: <String>[grupo1.id],
        rolActor: RolUsuario.instructor,
        actorUsuarioId: 'inst-1',
      );
      expect(
        () => motor.eliminarEventoCalendario(
          eventoId: evtPropio.id,
          rolActor: RolUsuario.instructor,
          actorUsuarioId: 'inst-2',
        ),
        throwsStateError,
      );
    });

    test('Eventos de varios días y generación .ics', () {
      final evt = EventoCalendario(
        id: 'evt-vac',
        academiaId: 'acad-1',
        titulo: 'Vacaciones de invierno',
        tipo: TipoEventoCalendario.sinClases,
        fechaInicioIso: '2026-12-24',
        fechaFinIso: '2026-12-31',
        todoElDia: true,
        destino: DestinoEventoCalendario.general,
        creadoPorUsuarioId: 'dueno-1',
        creadoPorNombre: 'Dirección',
        creadoEnIso: '2026-12-17',
      );
      expect(evt.ocurreEnDia('2026-12-24'), isTrue);
      expect(evt.ocurreEnDia('2026-12-27'), isTrue);
      expect(evt.ocurreEnDia('2026-12-31'), isTrue);
      expect(evt.ocurreEnDia('2027-01-01'), isFalse);
      final ics = evt.generarIcs(nombreAcademia: 'Leones Woo');
      expect(ics, contains('BEGIN:VCALENDAR'));
      expect(ics, contains('DTSTART;VALUE=DATE:20261224'));
      expect(ics, contains('SUMMARY:Sin clases: Vacaciones de invierno'));
    });
  });
}
