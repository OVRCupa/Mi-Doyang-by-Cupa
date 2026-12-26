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
  String grupoHorario;
  String correoTutor;
  bool patriaPotestad;
  bool avisoPrivacidad;

  /// El archivo dice expresamente que NO hay permiso.
  bool permisoNegado;
  String tipoSangre;
  String alergias;
  bool consentimientoSalud;
  bool descartada;
  String? errorValidacion;
  String? idAlumnoExistente;
  bool tieneColumnaGrado;
  List<String> faltantesRevision;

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
    this.grupoHorario = 'General',
    this.correoTutor = '',
    this.patriaPotestad = false,
    this.avisoPrivacidad = false,
    this.permisoNegado = false,
    this.tipoSangre = '',
    this.alergias = '',
    this.consentimientoSalud = false,
    this.descartada = false,
    this.errorValidacion,
    this.idAlumnoExistente,
    this.tieneColumnaGrado = false,
    List<String>? faltantesRevision,
  }) : faltantesRevision = faltantesRevision ?? <String>[];

  /// El archivo no dice nada del permiso: lo confirma quien importa.
  bool get faltaPermiso => !patriaPotestad || !avisoPrivacidad;

  bool get esValida => !descartada && errorValidacion == null;
  bool get tieneFaltantesRevision =>
      !descartada && errorValidacion == null && faltantesRevision.isNotEmpty;
}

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
  return null;
}

/// Divide un nombre completo en `(nombre, apellidos)` respetando partículas
/// frecuentes en apellidos en español (`de`, `del`, `la`, `las`, `los`, `y`).
(String, String) dividirNombreCompletoAlumno(String nombreCompleto) {
  final partes = nombreCompleto
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (partes.isEmpty) return ('', '');
  if (partes.length == 1) return (partes.first, '');
  if (partes.length == 2) return (partes[0], partes[1]);

  const particulas = <String>{
    'de',
    'del',
    'la',
    'las',
    'los',
    'san',
    'santa',
    'y',
  };

  var idx = partes.length - 1;
  // Tomar segundo apellido + sus partículas (dejando al menos 1 palabra para nombre)
  idx--;
  while (idx >= 1 && particulas.contains(partes[idx].toLowerCase())) {
    idx--;
  }
  // Si aún quedan >= 2 palabras antes del corte, tomar también el primer apellido + partículas
  if (idx >= 1 && idx == partes.length - 2) {
    idx--;
    while (idx >= 1 && particulas.contains(partes[idx].toLowerCase())) {
      idx--;
    }
  }
  final corte = idx + 1;
  final nombre = partes.sublist(0, corte).join(' ');
  final apellidos = partes.sublist(corte).join(' ');
  return (nombre, apellidos);
}

/// Genera la plantilla oficial vacía compatible con Microsoft Excel (UTF-8 BOM)
/// con exactamente las 7 columnas del formato de inscripción (punto 3.1).
String generarPlantillaExcelCsvAlumnos({bool conEjemplo = false}) {
  const bom = '\uFEFF';
  const encabezado =
      'nombre_tutor,whatsapp_tutor,whatsapp_alterno,nombre_alumno,apellidos_alumno,fecha_nacimiento,rama,cinta_actual';
  if (!conEjemplo) {
    return '$bom$encabezado\r\n';
  }
  const ejemplo1 =
      'María Gómez Ruiz,5512345678,5587654321,Valentina,Pérez Gómez,15/08/2016,femenil,Blanca';
  return '$bom$encabezado\r\n$ejemplo1\r\n';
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
  final lineasCrudas = limpio
      .split(RegExp(r'\r\n|\n|\r'))
      .where((l) => l.trim().isNotEmpty)
      .toList();

  if (lineasCrudas.isEmpty) {
    return <FilaPreviaImportacionCsv>[];
  }

  final separador = _detectarSeparador(lineasCrudas.first);
  final encabezados = _parsearLineaCsv(lineasCrudas.first, separador)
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
  final idxNombreCompleto = _buscarColumna(encabezados, <String>[
    'nombre_completo',
    'nombre_completo_del_alumno',
    'nombre_completo_alumno',
    'alumno',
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
    'cinta_actual',
    'grado',
    'cinta',
    'grado_codigo',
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
    final numeroFila = i + 1;
    final celdas = _parsearLineaCsv(lineasCrudas[i], separador);
    String leer(int idx) =>
        (idx >= 0 && idx < celdas.length) ? celdas[idx].trim() : '';

    final nombreTutor = leer(idxTutor);
    final whatsapp = leer(idxWhatsapp);
    final whatsappAlt = leer(idxWhatsappAlterno);
    var nombreAlumno = leer(idxNombre);
    var apellidosAlumno = leer(idxApellidos);
    final nombreCompleto = leer(idxNombreCompleto);
    if (nombreAlumno.isEmpty &&
        apellidosAlumno.isEmpty &&
        nombreCompleto.isNotEmpty) {
      final dividido = dividirNombreCompletoAlumno(nombreCompleto);
      nombreAlumno = dividido.$1;
      apellidosAlumno = dividido.$2;
    } else if (nombreAlumno.isNotEmpty && apellidosAlumno.isEmpty) {
      final dividido = dividirNombreCompletoAlumno(nombreAlumno);
      if (dividido.$2.isNotEmpty) {
        nombreAlumno = dividido.$1;
        apellidosAlumno = dividido.$2;
      }
    }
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
      tieneColumnaGrado: idxGrado != -1,
      grupoHorario: leer(idxGrupo).isEmpty ? 'General' : leer(idxGrupo),
      correoTutor: leer(idxCorreo),
      patriaPotestad:
          idxPatria != -1 && _parsearSiNo(leer(idxPatria), porDefecto: false),
      avisoPrivacidad:
          idxAviso != -1 && _parsearSiNo(leer(idxAviso), porDefecto: false),
      permisoNegado:
          (idxPatria != -1 && !_parsearSiNo(leer(idxPatria), porDefecto: true)) ||
              (idxAviso != -1 && !_parsearSiNo(leer(idxAviso), porDefecto: true)),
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
  if (fila.descartada) {
    fila.errorValidacion = null;
    fila.idAlumnoExistente = null;
    fila.faltantesRevision = <String>[];
    return;
  }
  fila.idAlumnoExistente = null;
  fila.faltantesRevision = <String>[];

  if (fila.nombreAlumno.trim().isEmpty ||
      fila.apellidosAlumno.trim().isEmpty) {
    fila.errorValidacion = 'Faltan campos obligatorios (nombre o apellidos).';
    return;
  }
  if (fila.rama.trim().isEmpty) {
    fila.errorValidacion = 'Falta la rama (varonil o femenil).';
    return;
  }
  if (fila.tieneColumnaGrado && fila.grado.trim().isEmpty) {
    fila.errorValidacion = 'Falta la cinta actual.';
    return;
  }

  String? fechaIso = '';
  if (fila.fechaNacimiento.trim().isEmpty) {
    fila.faltantesRevision.add('Fecha de nacimiento');
  } else {
    fechaIso = _normalizarFechaIso(fila.fechaNacimiento);
    if (fechaIso == null) {
      fila.errorValidacion = 'Fecha de nacimiento inválida (usa DD/MM/AAAA o AAAA-MM-DD).';
      return;
    }
  }

  if (fila.nombreTutor.trim().isEmpty) {
    fila.faltantesRevision.add('Nombre del tutor');
  }
  if (fila.whatsappTutor.trim().isEmpty) {
    fila.faltantesRevision.add('WhatsApp del tutor');
  } else if (normalizarWhatsapp10Digitos(fila.whatsappTutor) == null) {
    fila.errorValidacion = 'El WhatsApp del tutor debe tener 10 dígitos.';
    return;
  }

  if (fila.whatsappAlterno.trim().isNotEmpty &&
      normalizarWhatsapp10Digitos(fila.whatsappAlterno) == null) {
    fila.errorValidacion = 'El WhatsApp alterno debe tener 10 dígitos.';
    return;
  }
  if (fila.permisoNegado) {
    fila.errorValidacion =
        'El archivo dice que no hay permiso del tutor o que no aceptó el aviso.';
    return;
  }
  if ((fila.tipoSangre.trim().isNotEmpty || fila.alergias.trim().isNotEmpty) &&
      !fila.consentimientoSalud) {
    fila.errorValidacion =
        'Con datos médicos es obligatorio consentimiento_salud=SI.';
    return;
  }
  final claveNueva =
      '${fila.nombreAlumno.trim().toLowerCase()}|${fila.apellidosAlumno.trim().toLowerCase()}|$fechaIso';
  Alumno? alumnoExistente;
  for (final a in motor.alumnosActivos) {
    if ('${a.nombre.trim().toLowerCase()}|${a.apellidos.trim().toLowerCase()}|${a.fechaNacimientoIso}' ==
        claveNueva) {
      alumnoExistente = a;
      break;
    }
  }
  final existeEnAcademia = alumnoExistente != null;
  final existeEnLote = anteriores.any(
    (o) =>
        !identical(o, fila) &&
        !o.descartada &&
        '${o.nombreAlumno.trim().toLowerCase()}|${o.apellidosAlumno.trim().toLowerCase()}|${_normalizarFechaIso(o.fechaNacimiento) ?? ''}' ==
            claveNueva,
  );
  if (existeEnAcademia) {
    fila.idAlumnoExistente = alumnoExistente.id;
    fila.errorValidacion = 'Alumno duplicado (ya está registrada en la academia).';
    return;
  }
  if (existeEnLote) {
    fila.errorValidacion = 'Alumno duplicado (repetido en la hoja).';
    return;
  }
  fila.errorValidacion = null;
}

/// Guarda las filas válidas y no descartadas de la vista previa en [MotorDoyang].
///
/// [permisoConfirmado]: quien importa declara que ya tiene el permiso de los
/// tutores. Sin eso, las filas cuyo archivo no lo dice no se guardan.
ResultadoImportacionCsv guardarFilasPreviaImportacion(
  MotorDoyang motor,
  List<FilaPreviaImportacionCsv> filas, {
  bool permisoConfirmado = false,
  RolUsuario rolActor = RolUsuario.recepcion,
  String actorUsuarioId = 'recepcion-1',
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
    if (f.faltaPermiso && !permisoConfirmado) {
      errores.add(
        ErrorFilaImportacionCsv(
          numeroFila: f.numeroFila,
          detalle: 'Falta confirmar el permiso del papá, mamá o tutor.',
        ),
      );
      continue;
    }
    try {
      final fechaNacIso = f.fechaNacimiento.trim().isEmpty
          ? ''
          : _normalizarFechaIso(f.fechaNacimiento)!;
      final tel10 = f.whatsappTutor.trim().isEmpty
          ? ''
          : normalizarWhatsapp10Digitos(f.whatsappTutor)!;
      final nombreTutorFinal = f.nombreTutor.trim().isEmpty
          ? 'Por completar'
          : f.nombreTutor.trim();
      final alt10 = f.whatsappAlterno.trim().isEmpty
          ? null
          : normalizarWhatsapp10Digitos(f.whatsappAlterno);
      final rama = _parsearRama(f.rama);
      final grado = _resolverGrado(motor.grados, f.grado);

      var tutor = tel10.isNotEmpty
          ? _buscarTutorExistente(motor, nombreTutorFinal, tel10)
          : null;
      if (tutor == null) {
        final nuevoTutorId = motor.nuevoIdDeFamilia('tutor');
        tutor = TutorFamilia(
          id: nuevoTutorId,
          academiaId: motor.academia.id,
          nombreCompleto: nombreTutorFinal,
          telefonoWhatsapp: tel10,
          telefonoAlternoOpcional: alt10,
          correo: f.correoTutor.trim(),
          parentesco: 'Madre / Padre',
          consentimiento: ConsentimientoTutor(
            tutorId: nuevoTutorId,
            declaracionPatriaPotestad: f.patriaPotestad || permisoConfirmado,
            aceptoAvisoIntegral: f.avisoPrivacidad || permisoConfirmado,
            consentimientoSaludExpreso: f.consentimientoSalud,
            versionAviso: 'LFPDPPP-2025-v1',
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
        fechaUltimoGradoIso: hoyIso(),
        asistenciasEnGradoActual: 0,
        horarioGrupo: f.grupoHorario.trim().isEmpty ? 'General' : f.grupoHorario.trim(),
        tipoSangreOpcional: f.tipoSangre.trim().isEmpty ? null : f.tipoSangre.trim(),
        alergiasCuidadosOpcional: f.alergias.trim().isEmpty ? null : f.alergias.trim(),
        codigoQr: 'QR-${alumnoId.toUpperCase()}',
        revisionNecesaria: f.faltantesRevision.isNotEmpty,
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
  bool permisoConfirmado = false,
  RolUsuario rolActor = RolUsuario.recepcion,
  String actorUsuarioId = 'recepcion-1',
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
    permisoConfirmado: permisoConfirmado,
    rolActor: rolActor,
    actorUsuarioId: actorUsuarioId,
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
    if (c == '"') {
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

String? _normalizarFechaIso(String valor) {
  final d = diaDeTexto(valor.trim());
  if (d != null) return d;
  final texto = valor.trim();
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(texto);
  if (iso != null) {
    final y = int.parse(iso.group(1)!);
    final m = int.parse(iso.group(2)!);
    final day = int.parse(iso.group(3)!);
    final dt = DateTime(y, m, day);
    if (dt.year == y && dt.month == m && dt.day == day) {
      return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    }
  }
  final dmy = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(texto);
  if (dmy != null) {
    final day = int.parse(dmy.group(1)!);
    final m = int.parse(dmy.group(2)!);
    final y = int.parse(dmy.group(3)!);
    final dt = DateTime(y, m, day);
    if (dt.year == y && dt.month == m && dt.day == day) {
      return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    }
  }
  return null;
}

SexoRama _parsearRama(String raw) {
  final t = raw.trim().toLowerCase();
  if (t.startsWith('f') || t.contains('mujer') || t.contains('nina') || t.contains('niña')) {
    return SexoRama.femenil;
  }
  return SexoRama.varonil;
}

GradoCinta _resolverGrado(List<GradoCinta> grados, String raw) {
  final t = raw.trim().toLowerCase();
  if (t.isEmpty) return grados.first;
  for (final g in grados) {
    if (g.id.toLowerCase() == t ||
        g.codigo.toLowerCase() == t ||
        g.nombre.toLowerCase() == t) {
      return g;
    }
  }
  for (final g in grados) {
    if (g.nombre.toLowerCase().contains(t) ||
        g.codigo.toLowerCase().contains(t)) {
      return g;
    }
  }
  return grados.first;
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

TutorFamilia? _buscarTutorExistente(
  MotorDoyang motor,
  String nombreTutor,
  String telefono,
) {
  final telLimpio = telefono.replaceAll(RegExp(r'\D'), '');
  final nombreLower = nombreTutor.trim().toLowerCase();
  for (final t in motor.tutores) {
    if (t.bloqueadoArco) continue;
    final telT = t.telefonoWhatsapp.replaceAll(RegExp(r'\D'), '');
    if (telLimpio.length >= 8 && telT == telLimpio) {
      return t;
    }
    if (t.nombreCompleto.trim().toLowerCase() == nombreLower) {
      return t;
    }
  }
  return null;
}
