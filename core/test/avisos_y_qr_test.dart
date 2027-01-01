import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  late MotorDoyang m;
  setUp(() {
    m = MotorDoyang.demo();
    m.gruposAcademia.clear();
    m.guardarGrupoAcademia(
      id: 'g-mateo',
      nombre: 'Tigres',
      nivel: NivelGrupo.principiante,
      diasTexto: 'Lunes',
      horaInicio: '17:00',
      horaFin: '18:00',
      instructorId: 'inst-1',
      alumnosIds: const <String>['alumno-mateo'],
    );
  });

  EventoCalendario avisar({
    List<String> grupos = const <String>[],
    RolUsuario rol = RolUsuario.dueno,
  }) =>
      m.guardarEventoCalendario(
        titulo: 'Sin clase',
        tipo: TipoEventoCalendario.aviso,
        fechaInicioIso: '2027-01-04',
        fechaFinIso: '2027-01-11',
        todoElDia: true,
        descripcionOpcional: 'El viernes no hay clase.',
        destino: grupos.isEmpty
            ? DestinoEventoCalendario.general
            : DestinoEventoCalendario.grupos,
        gruposIds: grupos,
        rolActor: rol,
      );

  test('el aviso de un grupo solo lo ve la familia de ese grupo', () {
    final a = avisar(grupos: <String>['g-mateo']);
    final mateo = m.obtenerAlumnoPorId('alumno-mateo');
    final diego = m.obtenerAlumnoPorId('alumno-diego');
    expect(diego.tutorId, isNot(mateo.tutorId));
    List<EventoCalendario> ve(String tutorId) => m.avisosVigentes(
          m.eventosVisiblesPara(rolActor: RolUsuario.tutor, tutorId: tutorId),
          '2027-01-05',
        );
    expect(ve(mateo.tutorId).single.id, a.id);
    expect(ve(diego.tutorId), isEmpty);
    expect(m.familiasDeEvento(a).map((t) => t.id), <String>[mateo.tutorId]);
  });

  test('deja de verse al vencer, no llena el calendario ni las próximas fechas', () {
    final a = avisar();
    expect(m.avisosVigentes(m.eventosCalendario, '2027-01-11'), hasLength(1));
    expect(m.avisosVigentes(m.eventosCalendario, '2027-01-12'), isEmpty);
    expect(a.ocurreEnDia('2027-01-04'), isTrue);
    expect(a.ocurreEnDia('2027-01-06'), isFalse);
    expect(
      m
          .proximasFechas(rolActor: RolUsuario.dueno, desdeIso: '2027-01-01')
          .any((f) => f.tipo == TipoEventoCalendario.aviso),
      isFalse,
    );
    expect(a.textoAvisoWhatsapp(), '*Sin clase*\nEl viernes no hay clase.');
    expect(EventoCalendario.fromJson(a.toJson()).esAviso, isTrue);
  });

  test('recepción publica y retira avisos, pero no otros eventos', () {
    final a = avisar(rol: RolUsuario.recepcion);
    m.eliminarEventoCalendario(eventoId: a.id, rolActor: RolUsuario.recepcion);
    expect(m.eventosCalendario.any((e) => e.id == a.id), isFalse);
    expect(
      () => m.guardarEventoCalendario(
        titulo: 'X',
        tipo: TipoEventoCalendario.convivio,
        fechaInicioIso: '2027-01-04',
        todoElDia: true,
        destino: DestinoEventoCalendario.general,
        rolActor: RolUsuario.recepcion,
      ),
      throwsStateError,
    );
  });

  test('el QR encuentra al alumno activo y queda anotado cómo pasó', () {
    final mateo = m.obtenerAlumnoPorId('alumno-mateo');
    expect(m.alumnoPorCodigoQr(' ${mateo.codigoQr.toLowerCase()} ')?.id, mateo.id);
    expect(m.alumnoPorCodigoQr(''), isNull);
    expect(m.alumnoPorCodigoQr('otro'), isNull);
    m.guardarPaseDeLista(
      fechaDiaIso: '2027-01-04',
      estadosPorAlumnoId: const <String, EstadoAsistencia>{
        'alumno-mateo': EstadoAsistencia.presente,
        'alumno-diego': EstadoAsistencia.presente,
      },
      leidosConQr: const <String>{'alumno-mateo'},
      registradaPorUsuarioId: 'inst-1',
    );
    MetodoAsistencia como(String id) => m.asistencias
        .firstWhere((a) => a.alumnoId == id && a.fechaDiaIso == '2027-01-04')
        .metodo;
    expect(como('alumno-mateo'), MetodoAsistencia.qr);
    expect(como('alumno-diego'), MetodoAsistencia.manual);
  });
}
