import 'academia.dart';
import 'familia_alumnos.dart';
import 'motor_doyang.dart';
import 'reloj.dart';

/// Error detectado al importar una fila específica del formato Excel/CSV.
class ErrorFilaImportacionCsv {
  final int numeroFila;
  final String detalle;

  const ErrorFilaImportacionCsv({
    required this.numeroFila,
    required this.detalle,
  });

  @override
  String toString() => 'Fila $numeroFila: $detalle';
}

/// Fila editable para la vista previa de importación desde Excel o Google Sheets.
class FilaPreviaImportacionCsv {
  final int numeroFila;
  String nombreTutor;
  String whatsappTutor;
  String whatsappAlterno;
  String nombreAlumno;
  String apellidosAlumno;
  String fechaNacimiento;
  String rama;
  String grado;
  String fechaUltimaCinta;
  String grupoHorario;
  String correoTutor;
  /// Lo que dice la hoja: `null` si no dice nada. Nunca se da por hecho: quien
  /// importa debe confirmar que tiene la autorización firmada.
  bool? patriaPotestad;
  bool? avisoPrivacidad;
  String tipoSangre;
  String alergias;
  bool consentimientoSalud;
  bool descartada;
  String? errorValidacion;

  /// Algo que conviene revisar, aunque la fila se pueda guardar.
  String? advertencia;

  FilaPreviaImportacionCsv({
    required this.numeroFila,
    required this.nombreTutor,
    required this.whatsappTutor,
    this.whatsappAlterno = '',
    required this.nombreAlumno,
    required this.apellidosAlumno,
    required this.fechaNacimiento,
    required this.rama,
    this.grado = '',
    this.fechaUltimaCinta = '',
    this.grupoHorario = 'General',
    this.correoTutor = '',
    this.patriaPotestad,
    this.avisoPrivacidad,
    this.tipoSangre = '',
    this.alergias = '',
    this.consentimientoSalud = false,
    this.descartada = false,
    this.errorValidacion,
  });

  bool get esValida => !descartada && errorValidacion == null;
}

/// Versión del aviso cuando el tutor lo firmó en papel, fuera de la app.
const versionAvisoEnPapel = 'PAPEL-confirmado-por-recepcion';

/// Resumen estructurado tras ejecutar una carga masiva de alumnos desde Excel/CSV.
class ResultadoImportacionCsv {
  final int alumnosRegistrados;
  final int familiasCreadas;
  final List<String> idsAlumnosCreados;
  final List<ErrorFilaImportacionCsv> errores;

  const ResultadoImportacionCsv({
    required this.alumnosRegistrados,
    required this.familiasCreadas,
    required this.idsAlumnosCreados,
    required this.errores,
  });

  bool get tuvoErrores => errores.isNotEmpty;
}

/// Valida que un número de WhatsApp tenga exactamente 10 dígitos numéricos.
String? normalizarWhatsapp10Digitos(String raw) {
  final digitos = raw.replaceAll(RegExp(r'\D'), '');
  if (digitos.length == 10) return digitos;
  // Como lo guardan los contactos del celular: +52 55… o +52 1 55…
  if (digitos.length == 12 && digitos.startsWith('52')) {
    return digitos.substring(2);
  }
  if (digitos.length == 13 && digitos.startsWith('521')) {
    return digitos.substring(3);
  }
  return null;
}

/// Genera la plantilla oficial vacía compatible con Microsoft Excel (UTF-8 BOM)
/// con las columnas del formato de inscripción. [paraPegar] la separa con
/// tabuladores: así cada dato cae en su columna al pegarla en Excel.
String generarPlantillaExcelCsvAlumnos({
  bool conEjemplo = false,
  bool paraPegar = false,
}) {
  const encabezado =
      'nombre_tutor,whatsapp_tutor,whatsapp_alterno,nombre_alumno,apellidos_alumno,fecha_nacimiento,rama,cinta,fecha_ultima_cinta';
  const ejemplo1 =
      'María Gómez Ruiz,5512345678,5587654321,Valentina,Pérez Gómez,15/08/2016,femenil,Cinta Verde,20/06/2026';
  final texto = '$encabezado\r\n${conEjemplo ? '$ejemplo1\r\n' : ''}';
  return paraPegar ? texto.replaceAll(',', '\t') : '\uFEFF$texto';
}

/// Parsea y valida todas las filas de un archivo CSV (Excel o Google Sheets)
/// devolviendo una vista previa editable con los errores exactos por fila.
List<FilaPreviaImportacionCsv> previsualizarImportacionCsv(
  MotorDoyang motor,
  String contenidoCsv,
) {
  final limpio = contenidoCsv.startsWith('\uFEFF')
      ? contenidoCsv.substring(1)
      : contenidoCsv;
  final lineasCrudas = _renglones(limpio);

  if (lineasCrudas.isEmpty) {
    return <FilaPreviaImportacionCsv>[];
  }

  final separador = _detectarSeparador(lineasCrudas.first.texto);
  final encabezados = _parsearLineaCsv(lineasCrudas.first.texto, separador)
      .map(_normalizarEncabezado)
      .toList();

  final idxTutor = _buscarColumna(encabezados, <String>[
    'nombre_tutor',
    'nombre_del_tutor',
    'tutor',
    'padre',
    'madre',
  ]);
  final idxWhatsapp = _buscarColumna(encabezados, <String>[
    'whatsapp_tutor',
    'whatsapp_del_tutor',
    'telefono_whatsapp',
    'telefono',
    'whatsapp',
    'celular',
  ]);
  final idxWhatsappAlterno = _buscarColumna(encabezados, <String>[
    'whatsapp_alterno',
    'telefono_alterno',
    'whatsapp_2',
  ]);
  final idxNombre = _buscarColumna(encabezados, <String>[
    'nombre_alumno',
    'nombres_del_alumno',
    'nombre_s_del_alumno',
    'nombre',
    'nombres',
  ]);
  final idxApellidos = _buscarColumna(encabezados, <String>[
    'apellidos_alumno',
    'apellidos_del_alumno',
    'apellidos',
    'apellido',
  ]);
  final idxNacimiento = _buscarColumna(encabezados, <String>[
    'fecha_nacimiento',
    'fecha_de_nacimiento',
    'nacimiento',
    'fecha_nac',
  ]);
  final idxRama = _buscarColumna(encabezados, <String>['rama', 'sexo', 'genero']);
  final idxGrado = _buscarColumna(encabezados, <String>[
    'grado',
    'cinta',
    'grado_codigo',
    'cinta_actual',
    'grado_actual',
  ]);
  final idxUltimaCinta = _buscarColumna(encabezados, <String>[
    'fecha_ultima_cinta',
    'fecha_ultimo_examen',
    'ultimo_examen',
  ]);
  final idxGrupo = _buscarColumna(encabezados, <String>[
    'grupo_horario',
    'horario',
    'grupo',
  ]);
  final idxCorreo = _buscarColumna(encabezados, <String>[
    'correo_tutor',
    'correo',
    'email',
  ]);
  final idxPatria = _buscarColumna(encabezados, <String>[
    'patria_potestad',
    'tutela',
  ]);
  final idxAviso = _buscarColumna(encabezados, <String>[
    'aviso_privacidad',
    'aviso',
  ]);
  final idxSangre = _buscarColumna(encabezados, <String>[
    'tipo_sangre',
    'sangre',
  ]);
  final idxAlergias = _buscarColumna(encabezados, <String>[
    'alergias',
    'cuidados',
  ]);
  final idxSalud = _buscarColumna(encabezados, <String>[
    'consentimiento_salud',
    'permiso_salud',
  ]);

  final filas = <FilaPreviaImportacionCsv>[];
  for (var i = 1; i < lineasCrudas.length; i++) {
    final numeroFila = lineasCrudas[i].numero;
    final celdas = _parsearLineaCsv(lineasCrudas[i].texto, separador);
    String leer(int idx) =>
        (idx >= 0 && idx < celdas.length) ? celdas[idx].trim() : '';

    final nombreTutor = leer(idxTutor);
    final whatsapp = leer(idxWhatsapp);
    final whatsappAlt = leer(idxWhatsappAlterno);
    final nombreAlumno = leer(idxNombre);
    final apellidosAlumno = leer(idxApellidos);
    final nacimiento = leer(idxNacimiento);
    final rama = leer(idxRama);
    if (nombreTutor.isEmpty &&
        whatsapp.isEmpty &&
        nombreAlumno.isEmpty &&
        apellidosAlumno.isEmpty) {
      continue;
    }

    final fila = FilaPreviaImportacionCsv(
      numeroFila: numeroFila,
      nombreTutor: nombreTutor,
      whatsappTutor: whatsapp,
      whatsappAlterno: whatsappAlt,
      nombreAlumno: nombreAlumno,
      apellidosAlumno: apellidosAlumno,
      fechaNacimiento: nacimiento,
      rama: rama,
      grado: leer(idxGrado),
      fechaUltimaCinta: leer(idxUltimaCinta),
      grupoHorario: leer(idxGrupo).isEmpty ? 'General' : leer(idxGrupo),
      correoTutor: leer(idxCorreo),
      patriaPotestad: _siNoONada(leer(idxPatria)),
      avisoPrivacidad: _siNoONada(leer(idxAviso)),
      tipoSangre: leer(idxSangre),
      alergias: leer(idxAlergias),
      consentimientoSalud: idxSalud == -1
          ? false
          : _parsearSiNo(leer(idxSalud), porDefecto: false),
    );
    validarFilaPrevia(motor, fila, filas);
    filas.add(fila);
  }
  return filas;
}

/// Valida una fila de vista previa contra las reglas del punto 3.1 y duplicados.
void validarFilaPrevia(
  MotorDoyang motor,
  FilaPreviaImportacionCsv fila,
  List<FilaPreviaImportacionCsv> anteriores,
) {
  fila.advertencia = null;
  if (fila.descartada) {
    fila.errorValidacion = null;
    return;
  }
  if (fila.nombreTutor.trim().isEmpty ||
      fila.nombreAlumno.trim().isEmpty ||
      fila.apellidosAlumno.trim().isEmpty) {
    fila.errorValidacion = 'Faltan campos obligatorios (tutor, nombre o apellidos).';
    return;
  }
  if (normalizarWhatsapp10Digitos(fila.whatsappTutor) == null) {
    fila.errorValidacion = 'El WhatsApp del tutor debe tener 10 dígitos.';
    return;
  }
  if (fila.whatsappAlterno.trim().isNotEmpty &&
      normalizarWhatsapp10Digitos(fila.whatsappAlterno) == null) {
    fila.errorValidacion = 'El WhatsApp alterno debe tener 10 dígitos.';
    return;
  }
  final fechaIso = _normalizarFechaIso(fila.fechaNacimiento);
  if (fechaIso == null) {
    fila.errorValidacion = 'Fecha de nacimiento inválida (usa DD/MM/AAAA o AAAA-MM-DD).';
    return;
  }
  if (fechaIso.compareTo(hoyIso()) >= 0 || fechaIso.compareTo('1920-01-01') < 0) {
    fila.errorValidacion = 'Revisa el año de nacimiento.';
    return;
  }
  if (_parsearRama(fila.rama) == null) {
    fila.errorValidacion = fila.rama.trim().isEmpty
        ? 'Falta la rama (varonil o femenil).'
        : 'No reconozco la rama "${fila.rama.trim()}": escribe varonil o femenil.';
    return;
  }
  if (resolverCintaDeTexto(motor.grados, fila.grado) == null) {
    fila.errorValidacion = fila.grado.trim().isEmpty
        ? 'Falta la cinta que tiene hoy.'
        : 'No reconozco la cinta "${fila.grado.trim()}": elígela de la lista.';
    return;
  }
  if (fila.fechaUltimaCinta.trim().isNotEmpty) {
    final ultima = _normalizarFechaIso(fila.fechaUltimaCinta);
    if (ultima == null ||
        ultima.compareTo(hoyIso()) > 0 ||
        ultima.compareTo(fechaIso) < 0) {
      fila.errorValidacion =
          'Revisa la fecha de su última cinta (DD/MM/AAAA) o déjala vacía.';
      return;
    }
  }
  if (fila.patriaPotestad == false || fila.avisoPrivacidad == false) {
    fila.errorValidacion =
        'La hoja dice que falta la autorización o el aviso de privacidad de este alumno.';
    return;
  }
  if ((fila.tipoSangre.trim().isNotEmpty || fila.alergias.trim().isNotEmpty) &&
      !fila.consentimientoSalud) {
    fila.errorValidacion =
        'Con datos médicos es obligatorio consentimiento_salud=SI.';
    return;
  }
  final claveNueva =
      '${_comparable(fila.nombreAlumno)}|${_comparable(fila.apellidosAlumno)}|$fechaIso';
  final existeEnAcademia = motor.alumnosActivos.any(
    (a) =>
        '${_comparable(a.nombre)}|${_comparable(a.apellidos)}|${a.fechaNacimientoIso}' ==
        claveNueva,
  );
  final existeEnLote = anteriores.any(
    (o) =>
        !identical(o, fila) &&
        o.esValida &&
        '${_comparable(o.nombreAlumno)}|${_comparable(o.apellidosAlumno)}|${_normalizarFechaIso(o.fechaNacimiento) ?? ''}' ==
            claveNueva,
  );
  if (existeEnAcademia || existeEnLote) {
    fila.errorValidacion = 'Alumno duplicado (ya registrado o repetido en la hoja).';
    return;
  }

  // El teléfono es lo que junta a una familia. Dos tutores pueden llamarse
  // igual: juntarlos dejaría a un menor en la familia de alguien más.
  final telefono = normalizarWhatsapp10Digitos(fila.whatsappTutor)!;
  final nombreTutor = _comparable(fila.nombreTutor);
  final otrosTutores = <({String nombre, String? telefono})>[
    for (final t in motor.tutores)
      if (!t.bloqueadoArco)
        (
          nombre: t.nombreCompleto,
          telefono: normalizarWhatsapp10Digitos(t.telefonoWhatsapp),
        ),
    for (final o in anteriores)
      if (!identical(o, fila) && o.esValida)
        (
          nombre: o.nombreTutor,
          telefono: normalizarWhatsapp10Digitos(o.whatsappTutor),
        ),
  ];
  for (final t in otrosTutores) {
    if (t.telefono == telefono && _comparable(t.nombre) != nombreTutor) {
      fila.errorValidacion =
          'Ese WhatsApp ya es de ${t.nombre.trim()}. Si es la misma familia, escribe el mismo tutor; si no, corrige el número.';
      return;
    }
  }
  // El permiso de salud es del tutor: si la familia ya está sin él, los datos
  // médicos de este hermano no se podrían guardar.
  if (fila.tipoSangre.trim().isNotEmpty || fila.alergias.trim().isNotEmpty) {
    final registrado = _buscarTutorPorTelefono(motor, telefono);
    final enLote = anteriores
        .where(
          (o) =>
              !identical(o, fila) &&
              o.esValida &&
              normalizarWhatsapp10Digitos(o.whatsappTutor) == telefono,
        )
        .firstOrNull;
    final permiso = registrado?.consentimiento.consentimientoSaludExpreso ??
        enLote?.consentimientoSalud;
    if (permiso == false) {
      fila.errorValidacion =
          'Su familia está sin permiso de datos de salud. En Excel, quita sangre y alergias o pon el permiso en todos los hermanos, y vuelve a pegar.';
      return;
    }
  }
  if (otrosTutores.any(
        (t) => _comparable(t.nombre) == nombreTutor && t.telefono != telefono,
      ) &&
      !otrosTutores.any((t) => t.telefono == telefono)) {
    fila.advertencia =
        'Hay otro tutor con ese nombre y otro WhatsApp: se guardará como otra familia.';
  }
  fila.errorValidacion = null;
}

/// Guarda las filas válidas y no descartadas de la vista previa en [MotorDoyang].
ResultadoImportacionCsv guardarFilasPreviaImportacion(
  MotorDoyang motor,
  List<FilaPreviaImportacionCsv> filas, {
  RolUsuario rolActor = RolUsuario.recepcion,
  String actorUsuarioId = 'recepcion-1',
  bool confirmaAutorizacionFirmada = false,
  bool confirmaAvisoEntregado = false,
}) {
  if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
    throw StateError(
      'Solo el dueño o recepción pueden importar alumnos de forma masiva.',
    );
  }
  var alumnosRegistrados = 0;
  var familiasCreadas = 0;
  final idsCreados = <String>[];
  final errores = <ErrorFilaImportacionCsv>[];

  for (var i = 0; i < filas.length; i++) {
    final f = filas[i];
    if (f.descartada) continue;
    validarFilaPrevia(motor, f, filas.sublist(0, i));
    if (f.errorValidacion != null) {
      errores.add(
        ErrorFilaImportacionCsv(
          numeroFila: f.numeroFila,
          detalle: f.errorValidacion!,
        ),
      );
      continue;
    }
    if (!(f.patriaPotestad ?? confirmaAutorizacionFirmada) ||
        !(f.avisoPrivacidad ?? confirmaAvisoEntregado)) {
      errores.add(
        ErrorFilaImportacionCsv(
          numeroFila: f.numeroFila,
          detalle:
              'Falta confirmar que el tutor firmó la autorización y recibió el aviso de privacidad.',
        ),
      );
      continue;
    }
    try {
      final fechaNacIso = _normalizarFechaIso(f.fechaNacimiento)!;
      final tel10 = normalizarWhatsapp10Digitos(f.whatsappTutor)!;
      final alt10 = f.whatsappAlterno.trim().isEmpty
          ? null
          : normalizarWhatsapp10Digitos(f.whatsappAlterno);
      final rama = _parsearRama(f.rama)!;
      final grado = resolverCintaDeTexto(motor.grados, f.grado)!;

      var tutor = _buscarTutorPorTelefono(motor, tel10);
      if (tutor == null) {
        final nuevoTutorId = motor.nuevoIdDeFamilia('tutor');
        tutor = TutorFamilia(
          id: nuevoTutorId,
          academiaId: motor.academia.id,
          nombreCompleto: f.nombreTutor.trim(),
          telefonoWhatsapp: tel10,
          telefonoAlternoOpcional: alt10,
          correo: f.correoTutor.trim(),
          parentesco: 'Madre / Padre',
          consentimiento: ConsentimientoTutor(
            tutorId: nuevoTutorId,
            declaracionPatriaPotestad: true,
            aceptoAvisoIntegral: true,
            consentimientoSaludExpreso: f.consentimientoSalud,
            // No lo aceptó en la app: recepción confirmó que hay papel firmado.
            versionAviso: versionAvisoEnPapel,
            registradoEnIso: ahoraIso(),
          ),
        );
        motor.registrarTutor(
          tutor,
          actorUsuarioId: actorUsuarioId,
          rolActor: rolActor,
        );
        familiasCreadas++;
      }

      final alumnoId = motor.nuevoIdDeFamilia('alumno');
      final alumno = Alumno(
        id: alumnoId,
        academiaId: motor.academia.id,
        tutorId: tutor.id,
        nombre: f.nombreAlumno.trim(),
        apellidos: f.apellidosAlumno.trim(),
        fechaNacimientoIso: fechaNacIso,
        sexoRama: rama,
        gradoActualId: grado.id,
        fechaUltimoGradoIso: _normalizarFechaIso(f.fechaUltimaCinta) ?? hoyIso(),
        asistenciasEnGradoActual: 0,
        horarioGrupo: f.grupoHorario.trim().isEmpty ? 'General' : f.grupoHorario.trim(),
        tipoSangreOpcional: f.tipoSangre.trim().isEmpty ? null : f.tipoSangre.trim(),
        alergiasCuidadosOpcional: f.alergias.trim().isEmpty ? null : f.alergias.trim(),
        codigoQr: 'QR-${alumnoId.toUpperCase()}',
      );
      motor.registrarAlumno(
        alumno,
        actorUsuarioId: actorUsuarioId,
        rolActor: rolActor,
      );
      alumnosRegistrados++;
      idsCreados.add(alumno.id);
    } on Object catch (e) {
      errores.add(
        ErrorFilaImportacionCsv(
          numeroFila: f.numeroFila,
          detalle: e.toString().replaceFirst('Invalid argument(s): ', ''),
        ),
      );
    }
  }

  return ResultadoImportacionCsv(
    alumnosRegistrados: alumnosRegistrados,
    familiasCreadas: familiasCreadas,
    idsAlumnosCreados: idsCreados,
    errores: errores,
  );
}

/// Importa alumnos y tutores de forma masiva desde un archivo CSV generado en Excel
/// o Google Sheets.
ResultadoImportacionCsv importarAlumnosDesdeCsv(
  MotorDoyang motor,
  String contenidoCsv, {
  RolUsuario rolActor = RolUsuario.recepcion,
  String actorUsuarioId = 'recepcion-1',
  bool confirmaAutorizacionFirmada = false,
  bool confirmaAvisoEntregado = false,
}) {
  if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
    throw StateError(
      'Solo el dueño o recepción pueden importar alumnos de forma masiva.',
    );
  }
  final filas = previsualizarImportacionCsv(motor, contenidoCsv);
  if (filas.isEmpty) {
    return const ResultadoImportacionCsv(
      alumnosRegistrados: 0,
      familiasCreadas: 0,
      idsAlumnosCreados: <String>[],
      errores: <ErrorFilaImportacionCsv>[
        ErrorFilaImportacionCsv(
          numeroFila: 1,
          detalle: 'No se encontraron filas válidas para importar.',
        ),
      ],
    );
  }
  return guardarFilasPreviaImportacion(
    motor,
    filas,
    rolActor: rolActor,
    actorUsuarioId: actorUsuarioId,
    confirmaAutorizacionFirmada: confirmaAutorizacionFirmada,
    confirmaAvisoEntregado: confirmaAvisoEntregado,
  );
}

String _detectarSeparador(String lineaEncabezado) {
  final comas = ','.allMatches(lineaEncabezado).length;
  final puntoYComas = ';'.allMatches(lineaEncabezado).length;
  final tabs = '\t'.allMatches(lineaEncabezado).length;
  if (tabs > comas && tabs > puntoYComas) return '\t';
  if (puntoYComas > comas) return ';';
  return ',';
}

List<String> _parsearLineaCsv(String linea, String separador) {
  final resultado = <String>[];
  final actual = StringBuffer();
  var enComillas = false;
  for (var i = 0; i < linea.length; i++) {
    final c = linea[i];
    // Una comilla a media palabra es solo una comilla.
    if (c == '"' && (enComillas || actual.toString().trim().isEmpty)) {
      if (enComillas && i + 1 < linea.length && linea[i + 1] == '"') {
        actual.write('"');
        i++;
      } else {
        enComillas = !enComillas;
      }
    } else if (c == separador && !enComillas) {
      resultado.add(actual.toString());
      actual.clear();
    } else {
      actual.write(c);
    }
  }
  resultado.add(actual.toString());
  return resultado;
}

String _normalizarEncabezado(String h) {
  return h
      .trim()
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ñ', 'n')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
}

int _buscarColumna(List<String> encabezados, List<String> alias) {
  for (final a in alias) {
    final idx = encabezados.indexOf(a);
    if (idx != -1) return idx;
  }
  return -1;
}

const _meses = <String>[
  'ene', 'feb', 'mar', 'abr', 'may', 'jun',
  'jul', 'ago', 'sep', 'oct', 'nov', 'dic', //
];

/// Día de lo que Excel copia: `15/08/2016`, `15/08/16`, `15-ago-2016`,
/// `2016-08-15`, con hora o el número con que Excel guarda las fechas.
String? _normalizarFechaIso(String valor) {
  var texto = _comparable(valor).replaceFirst(
    RegExp(r'[ t]\d{1,2}:\d{2}(:\d{2})?(\.\d+)?\s*([ap]\.?\s?m\.?)?$'),
    '',
  );
  if (RegExp(r'^\d{5}$').hasMatch(texto)) {
    final d = DateTime(1899, 12, 30 + int.parse(texto));
    return diaDeTexto('${d.day}/${d.month}/${d.year}');
  }
  final conMes =
      RegExp(r'^(\d{1,2})[ /.-]+(?:de )?([a-z]{3,})\.?[ /.-]+(?:de )?(\d{2}|\d{4})$')
          .firstMatch(texto);
  if (conMes != null) {
    final mes = _meses.indexOf(conMes[2]!.substring(0, 3)) + 1;
    if (mes == 0) return null;
    texto = '${conMes[1]}/$mes/${conMes[3]}';
  }
  final corto = RegExp(r'^(\d{1,2}[/.-]\d{1,2}[/.-])(\d{2})$').firstMatch(texto);
  if (corto != null) {
    final anio = int.parse(corto[2]!);
    final siglo = anio <= int.parse(hoyIso().substring(2, 4)) ? 2000 : 1900;
    texto = '${corto[1]}${siglo + anio}';
  }
  final iso = RegExp(r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})$').firstMatch(texto);
  if (iso != null) texto = '${iso[3]}/${iso[2]}/${iso[1]}';
  return diaDeTexto(texto);
}

SexoRama? _parsearRama(String raw) => switch (_comparable(raw)) {
      'femenil' ||
      'femenino' ||
      'femenina' ||
      'f' ||
      'mujer' ||
      'nina' ||
      'dama' ||
      'damas' =>
        SexoRama.femenil,
      'varonil' ||
      'masculino' ||
      'masculina' ||
      'v' ||
      'hombre' ||
      'nino' ||
      'varon' =>
        SexoRama.varonil,
      // "M" puede ser mujer o masculino: mejor preguntar.
      _ => null,
    };

/// La cinta que alguien escribió en la hoja, o `null` si no se sabe cuál es:
/// nunca se adivina, porque de ahí sale el examen y la cinta siguiente.
GradoCinta? resolverCintaDeTexto(List<GradoCinta> grados, String raw) {
  final buscado = _claveCinta(raw);
  if (buscado.isEmpty) return null;
  // Escrita tal cual, aunque otra cinta se parezca.
  final exactas = grados
      .where(
        (g) =>
            _comparable(g.nombre) == _comparable(raw) ||
            _comparable(g.codigo) == _comparable(raw),
      )
      .toList();
  if (exactas.length == 1) return exactas.single;
  final iguales = grados
      .where(
        (g) =>
            g.id.toLowerCase() == raw.trim().toLowerCase() ||
            _claveCinta(g.codigo) == buscado ||
            _claveCinta(g.nombre) == buscado ||
            // "Negra 1er Dan (Mayores de 15 años)": la aclaración es del
            // nombre de la academia. Lo que alguien escribe entre paréntesis sí
            // cuenta: "Verde (avanzada)" no es Verde.
            _claveCinta(g.nombre.replaceAll(RegExp(r'\([^)]*\)'), ' ')) ==
                buscado,
      )
      .toList();
  return iguales.length == 1 ? iguales.single : null;
}

String _claveCinta(String raw) => _comparable(raw)
    .replaceAll(RegExp(r'[()]'), ' ')
    .replaceAllMapped(
      RegExp(r'(\d+)\s*\.?\s*(º|°|ª|er|ro|do|to|mo|vo|no|o|a)?(?![a-z])\.?'),
      (m) => '${m[1]} ',
    )
    .replaceAll(RegExp(r'\b(cinta|cinturon|grado)\b'), ' ')
    .replaceAll(RegExp(r'\bcafe\b'), 'marron')
    .replaceAll(RegExp(r'\bav(anzad[oa])?\b\.?'), 'avanzada')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Para comparar nombres sin que cuenten acentos, mayúsculas ni espacios.
String _comparable(String raw) => raw
    .trim()
    .toLowerCase()
    .replaceAll(RegExp('[áàä]'), 'a')
    .replaceAll(RegExp('[éèë]'), 'e')
    .replaceAll(RegExp('[íìï]'), 'i')
    .replaceAll(RegExp('[óòö]'), 'o')
    .replaceAll(RegExp('[úùü]'), 'u')
    .replaceAll('ñ', 'n')
    .replaceAll(RegExp(r'\s+'), ' ');

/// `null` si la celda está vacía o no existe.
bool? _siNoONada(String raw) =>
    raw.trim().isEmpty ? null : _parsearSiNo(raw, porDefecto: false);

/// Renglones con su número, sin partir una celda que trae un salto de línea
/// entre comillas.
List<({int numero, String texto})> _renglones(String contenido) {
  final salida = <({int numero, String texto})>[];
  final crudas = contenido.split(RegExp(r'\r\n|\n|\r'));
  // Excel solo abre comillas al empezar la celda y las cierra al terminarla.
  final abre = RegExp(r'(^|[\t,;])"(?:[^"]|"")*$');
  final cierra = RegExp(r'^(?:[^"]|"")*"([\t,;]|$)');
  for (var i = 0; i < crudas.length; i++) {
    final numero = i + 1;
    var texto = crudas[i];
    if (abre.hasMatch(texto)) {
      for (var j = i + 1; j < crudas.length && j <= i + 5; j++) {
        if (cierra.hasMatch(crudas[j])) {
          texto = crudas.sublist(i, j + 1).join(' ');
          i = j;
          break;
        }
      }
    }
    if (texto.trim().isNotEmpty) salida.add((numero: numero, texto: texto));
  }
  return salida;
}

bool _parsearSiNo(String raw, {required bool porDefecto}) {
  final t = raw.trim().toLowerCase();
  if (t.isEmpty) return porDefecto;
  return t == 'si' ||
      t == 'sí' ||
      t == 's' ||
      t == 'true' ||
      t == '1' ||
      t == 'x' ||
      t == 'ok';
}

TutorFamilia? _buscarTutorPorTelefono(MotorDoyang motor, String telefono10) =>
    motor.tutores
        .where(
          (t) =>
              !t.bloqueadoArco &&
              normalizarWhatsapp10Digitos(t.telefonoWhatsapp) == telefono10,
        )
        .firstOrNull;
