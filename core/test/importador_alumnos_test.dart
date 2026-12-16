import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

const _titulos =
    'nombre_tutor\twhatsapp_tutor\tnombre_alumno\tapellidos_alumno\tfecha_nacimiento\trama\tcinta';

ResultadoImportacionCsv _importar(MotorDoyang m, String filas) =>
    importarAlumnosDesdeCsv(
      m,
      '$_titulos\n$filas',
      confirmaAutorizacionFirmada: true,
      confirmaAvisoEntregado: true,
    );

String? _error(MotorDoyang m, String fila) =>
    previsualizarImportacionCsv(m, '$_titulos\n$fila').single.errorValidacion;

void main() {
  late MotorDoyang motor;
  setUp(() => motor = MotorDoyang.demo());

  test('BUG-079 · sin confirmar la autorización no se guarda a nadie', () {
    const csv = '$_titulos\nAna Ruiz\t5511110000\tLeo\tRuiz Paz\t01/02/2016\tvaronil\tCinta Verde';
    final tutores = motor.tutores.length;
    for (final (autorizacion, aviso) in <(bool, bool)>[(false, false), (true, false), (false, true)]) {
      final r = importarAlumnosDesdeCsv(
        motor,
        csv,
        confirmaAutorizacionFirmada: autorizacion,
        confirmaAvisoEntregado: aviso,
      );
      expect(r.alumnosRegistrados, 0);
      expect(r.errores.single.detalle, contains('confirmar'));
    }
    expect(motor.tutores.length, tutores);

    final r = importarAlumnosDesdeCsv(
      motor,
      csv,
      confirmaAutorizacionFirmada: true,
      confirmaAvisoEntregado: true,
    );
    expect(r.alumnosRegistrados, 1);
    expect(motor.tutores.last.consentimiento.versionAviso, versionAvisoEnPapel);
    expect(motor.tutores.last.consentimiento.consentimientoSaludExpreso, isFalse);
  });

  test('BUG-079 · un NO en la hoja no se tapa con la confirmación', () {
    final r = importarAlumnosDesdeCsv(
      motor,
      '$_titulos\tpatria_potestad\n'
      'Ana Ruiz\t5511110000\tLeo\tRuiz Paz\t01/02/2016\tvaronil\tCinta Verde\tNO',
      confirmaAutorizacionFirmada: true,
      confirmaAvisoEntregado: true,
    );
    expect(r.alumnosRegistrados, 0);
  });

  test('BUG-080 · la cinta se reconoce o se marca error, nunca se adivina', () {
    String? id(String t) => resolverCintaDeTexto(motor.grados, t)?.codigo;
    expect(id('Cinta Verde'), '6.º Kup');
    expect(id('verde'), '6.º Kup');
    expect(id('VERDE AVANZADA'), '5.º Kup');
    expect(id('verde av.'), '5.º Kup');
    expect(id('6 kup'), '6.º Kup');
    expect(id('6to Kup'), '6.º Kup');
    expect(id('6º kup'), '6.º Kup');
    expect(id('10.º Kup'), '10.º Kup');
    expect(id('10 kup av'), '10.º Kup Av.');
    expect(id('Café'), '2.º Kup');
    expect(id('marron'), '2.º Kup');
    expect(id('1er dan'), '1.º Dan');
    expect(id('Verde (avanzada)'), '5.º Kup');
    expect(id('Cinta Verde (punta azul)'), isNull);
    expect(id('Amarrilla'), isNull);
    expect(id('Negra'), isNull);
    expect(id(''), isNull);
    for (final g in motor.grados) {
      expect(resolverCintaDeTexto(motor.grados, g.nombre)?.id, g.id);
      expect(resolverCintaDeTexto(motor.grados, g.codigo)?.id, g.id);
    }

    const base = 'Ana Ruiz\t5511110000\tLeo\tRuiz Paz\t01/02/2016\tvaronil';
    expect(_error(motor, '$base\t'), contains('Falta la cinta'));
    expect(_error(motor, '$base\tAmarrilla'), contains('No reconozco'));
    _importar(motor, '$base\tAzul');
    expect(
      motor.obtenerGradoPorId(motor.alumnos.last.gradoActualId).nombre,
      'Cinta Azul',
    );
  });

  test('BUG-081 · dos tutores con el mismo nombre son dos familias', () {
    final r = _importar(
      motor,
      'María García\t5511111111\tLeo\tPaz\t01/02/2016\tvaronil\tVerde\n'
      'Maria Garcia\t+52 55 2222 2222\tEva\tSol\t01/02/2017\tfemenil\tAzul\n'
      'MARÍA GARCÍA\t5511111111\tIan\tPaz\t01/02/2018\tvaronil\tBlanca',
    );
    expect(r.errores, isEmpty);
    expect(r.familiasCreadas, 2);
    final nuevos = motor.alumnos.reversed.take(3).toList().reversed.toList();
    expect(nuevos[0].tutorId, nuevos[2].tutorId);
    expect(nuevos[0].tutorId, isNot(nuevos[1].tutorId));
    expect(
      motor.obtenerTutorPorId(nuevos[1].tutorId).telefonoWhatsapp,
      '5522222222',
    );
    expect(
      _error(motor, 'Otra Persona\t5511111111\tZoe\tX\t01/02/2016\tfemenil\tVerde'),
      contains('ya es de'),
    );
  });

  test('BUG-082 · rama, fechas y repetidos dudosos se marcan', () {
    String fila(String nombre, String nacio, String rama) =>
        'Ana Ruiz\t5511110000\t$nombre\tPérez\t$nacio\t$rama\tVerde';
    expect(_error(motor, fila('Eva', '01/02/2016', 'M')), contains('rama'));
    expect(_error(motor, fila('Eva', '01/02/2016', 'Dama')), isNull);
    expect(_error(motor, fila('Eva', '01/02/2036', 'femenil')), contains('año'));
    expect(_error(motor, fila('Eva', '31/02/2016', 'femenil')), contains('Fecha'));
    final r = _importar(
      motor,
      '${fila('José', '01/02/2016', 'varonil')}\n${fila('Jose', '01/02/2016', 'varonil')}',
    );
    expect(r.alumnosRegistrados, 1);
    expect(r.errores.single.detalle, contains('duplicado'));
  });

  test('una comilla suelta o un salto de línea en una celda no se come a otros', () {
    final filas = previsualizarImportacionCsv(
      motor,
      '$_titulos\n'
      '"Ana\nRuiz"\t5511110000\tLeo\tPaz\t01/02/2016\tvaronil\tVerde\n'
      'Eva Sol\t5511110001\tIan "I\tSol\t01/02/2016\tvaronil\tVerde\n'
      'Eva "Sol\t5511110002\tUma "U\tLuz\t01/02/2016\tfemenil\tVerde\n'
      'Pía Mar\t5511110003\tNoé\tMar\t01/02/2016\tvaronil\tVerde',
    );
    expect(filas, hasLength(4));
    expect(filas.first.nombreTutor, 'Ana Ruiz');
    expect(filas.map((f) => f.numeroFila), <int>[2, 4, 5, 6]);
    expect(filas.last.errorValidacion, isNull);
  });

  test('el formato para pegar cae en columnas y se puede volver a leer', () {
    final formato = generarPlantillaExcelCsvAlumnos(conEjemplo: true, paraPegar: true);
    expect(formato.startsWith('nombre_tutor\t'), isTrue);
    final fila = previsualizarImportacionCsv(MotorDoyang.demo(), formato).single;
    expect(fila.errorValidacion, isNull);
  });

  test('BUG-083 · la baja ARCO borra también el WhatsApp alterno', () {
    final r = importarAlumnosDesdeCsv(
      motor,
      generarPlantillaExcelCsvAlumnos(conEjemplo: true)
          .replaceAll('5587654321', '5500009999'),
      confirmaAutorizacionFirmada: true,
      confirmaAvisoEntregado: true,
    );
    expect(r.alumnosRegistrados, 1);
    final tutor = motor.tutores.last;
    expect(tutor.telefonoAlternoOpcional, '5500009999');
    motor.ejecutarBajaArcoTutorOAlumno(
      tutorId: tutor.id,
      ejecutadoPorId: 'dueno-1',
      rolEjecutor: RolUsuario.dueno,
      ejecutadoEnIso: '2026-12-16T10:00:00Z',
    );
    expect(motor.toJson().toString(), isNot(contains('5500009999')));
  });

  test('las fechas como las copia Excel se entienden', () {
    for (final f in <String>[
      '15/08/2016', '15/8/16', '15-ago-2016', '15-ago.-16', '2016-08-15',
      '15/08/2016 00:00', '15/08/2016 12:00:00 a. m.', '42597',
      '15 de agosto de 2016', //
    ]) {
      final r = _importar(
        MotorDoyang.demo(),
        'Ana Ruiz\t5511110000\tLeo\tPaz\t$f\tvaronil\tVerde',
      );
      expect(r.errores, isEmpty, reason: f);
      final m = MotorDoyang.demo();
      _importar(m, 'Ana Ruiz\t5511110000\tLeo\tPaz\t$f\tvaronil\tVerde');
      expect(m.alumnos.last.fechaNacimientoIso, '2016-08-15', reason: f);
    }
    for (final f in <String>['08/15/2016', '30/02/2016', 'agosto', '2016', '####']) {
      expect(
        _error(motor, 'Ana Ruiz\t5511110000\tLeo\tPaz\t$f\tvaronil\tVerde'),
        isNotNull,
        reason: f,
      );
    }
  });

  test('un renglón malo no bloquea al mismo alumno bien capturado abajo', () {
    final r = _importar(
      motor,
      'Ana Ruiz\t551\tLeo\tPaz\t01/02/2016\tvaronil\tVerde\n'
      'Ana Ruiz\t5511110000\tLeo\tPaz\t01/02/2016\tvaronil\tVerde',
    );
    expect(r.alumnosRegistrados, 1);
    expect(r.errores, hasLength(1));
  });
}
