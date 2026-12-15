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

/// Genera la plantilla oficial compatible con Microsoft Excel (UTF-8 con BOM)
/// para registrar alumnos y familias de forma masiva en Mi Doyang.
String generarPlantillaExcelCsvAlumnos() {
  const bom = '\uFEFF';
  const encabezado =
      'nombre_alumno,apellidos_alumno,fecha_nacimiento,rama,grado,grupo_horario,nombre_tutor,telefono_whatsapp,correo_tutor,parentesco,patria_potestad,aviso_privacidad,tipo_sangre,alergias,consentimiento_salud';
  const ejemplo1 =
      'Valentina,Pérez Gómez,15/08/2016,femenil,10.º Kup,Infantil Principiantes M-J 17:00,María Gómez Ruiz,5512345678,maria.gomez@ejemplo.com,Madre,SI,SI,,,NO';
  const ejemplo2 =
      'Emiliano,Pérez Gómez,10/03/2018,varonil,10.º Kup,Infantil Principiantes M-J 17:00,María Gómez Ruiz,5512345678,maria.gomez@ejemplo.com,Madre,SI,SI,O+,Ninguna,SI';
  return '$bom$encabezado\r\n$ejemplo1\r\n$ejemplo2\r\n';
}

/// Importa alumnos y tutores de forma masiva desde un archivo CSV generado en Excel.
///
/// Soporta separador coma (`,`), punto y coma (`;`, común en Excel en español) o
/// tabulador (`\t`), fechas `DD/MM/AAAA` o `AAAA-MM-DD`, y agrupa hermanos
/// automáticamente cuando comparten el mismo teléfono WhatsApp o nombre de tutor.
ResultadoImportacionCsv importarAlumnosDesdeCsv(
  MotorDoyang motor,
  String contenidoCsv, {
  RolUsuario rolActor = RolUsuario.recepcion,
  String actorUsuarioId = 'recepcion-1',
}) {
  if (rolActor != RolUsuario.dueno && rolActor != RolUsuario.recepcion) {
    throw StateError(
      'Solo el dueño o recepción pueden importar alumnos de forma masiva.',
    );
  }

  final limpio = contenidoCsv.startsWith('\uFEFF')
      ? contenidoCsv.substring(1)
      : contenidoCsv;
  final lineasCrudas = limpio
      .split(RegExp(r'\r\n|\n|\r'))
      .where((l) => l.trim().isNotEmpty)
      .toList();

  if (lineasCrudas.isEmpty) {
    return const ResultadoImportacionCsv(
      alumnosRegistrados: 0,
      familiasCreadas: 0,
      idsAlumnosCreados: <String>[],
      errores: <ErrorFilaImportacionCsv>[
        ErrorFilaImportacionCsv(
          numeroFila: 1,
          detalle: 'El archivo está vacío.',
        ),
      ],
    );
  }

  final separador = _detectarSeparador(lineasCrudas.first);
  final encabezados = _parsearLineaCsv(lineasCrudas.first, separador)
      .map(_normalizarEncabezado)
      .toList();

  final idxNombre = _buscarColumna(encabezados, <String>[
    'nombre_alumno',
    'nombre',
    'nombres',
  ]);
  final idxApellidos = _buscarColumna(encabezados, <String>[
    'apellidos_alumno',
    'apellidos',
    'apellido',
  ]);
  final idxNacimiento = _buscarColumna(encabezados, <String>[
    'fecha_nacimiento',
    'nacimiento',
    'fecha_nac',
  ]);
  final idxRama = _buscarColumna(encabezados, <String>['rama', 'sexo', 'genero']);
  final idxGrado = _buscarColumna(encabezados, <String>[
    'grado',
    'cinta',
    'grado_codigo',
  ]);
  final idxGrupo = _buscarColumna(encabezados, <String>[
    'grupo_horario',
    'horario',
    'grupo',
  ]);
  final idxTutor = _buscarColumna(encabezados, <String>[
    'nombre_tutor',
    'tutor',
    'padre',
    'madre',
  ]);
  final idxTelefono = _buscarColumna(encabezados, <String>[
    'telefono_whatsapp',
    'telefono',
    'whatsapp',
    'celular',
  ]);
  final idxCorreo = _buscarColumna(encabezados, <String>[
    'correo_tutor',
    'correo',
    'email',
  ]);
  final idxParentesco = _buscarColumna(encabezados, <String>['parentesco']);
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

  if (idxNombre == -1 || idxApellidos == -1 || idxTutor == -1) {
    return const ResultadoImportacionCsv(
      alumnosRegistrados: 0,
      familiasCreadas: 0,
      idsAlumnosCreados: <String>[],
      errores: <ErrorFilaImportacionCsv>[
        ErrorFilaImportacionCsv(
          numeroFila: 1,
          detalle:
              'Faltan columnas obligatorias en el encabezado (nombre_alumno, apellidos_alumno, nombre_tutor). Descarga el formato oficial.',
        ),
      ],
    );
  }

  var alumnosRegistrados = 0;
  var familiasCreadas = 0;
  final idsCreados = <String>[];
  final errores = <ErrorFilaImportacionCsv>[];

  for (var i = 1; i < lineasCrudas.length; i++) {
    final numeroFila = i + 1;
    final celdas = _parsearLineaCsv(lineasCrudas[i], separador);
    String leer(int idx) =>
        (idx >= 0 && idx < celdas.length) ? celdas[idx].trim() : '';

    final nombreAlumno = leer(idxNombre);
    final apellidosAlumno = leer(idxApellidos);
    final nacimientoRaw = leer(idxNacimiento);
    final ramaRaw = leer(idxRama);
    final gradoRaw = leer(idxGrado);
    final grupoRaw = leer(idxGrupo);
    final nombreTutor = leer(idxTutor);
    final telefonoRaw = leer(idxTelefono);
    final correoRaw = leer(idxCorreo);
    final parentescoRaw = leer(idxParentesco);
    final patriaRaw = leer(idxPatria);
    final avisoRaw = leer(idxAviso);
    final sangreRaw = leer(idxSangre);
    final alergiasRaw = leer(idxAlergias);
    final saludRaw = leer(idxSalud);

    if (nombreAlumno.isEmpty && apellidosAlumno.isEmpty && nombreTutor.isEmpty) {
      continue;
    }

    try {
      final fechaNacIso = _normalizarFechaIso(nacimientoRaw);
      if (fechaNacIso == null) {
        throw ArgumentError(
          'Fecha de nacimiento inválida ("$nacimientoRaw"). Usa DD/MM/AAAA o AAAA-MM-DD.',
        );
      }
      final rama = _parsearRama(ramaRaw);
      final grado = _resolverGrado(motor.grados, gradoRaw);
      final grupo = grupoRaw.isEmpty ? 'General' : grupoRaw;
      final parentesco = parentescoRaw.isEmpty ? 'Madre / Padre' : parentescoRaw;
      final telefono =
          telefonoRaw.isEmpty ? '0000000000' : telefonoRaw;

      final aceptaPatria = _parsearSiNo(patriaRaw, porDefecto: false);
      final aceptaAviso = _parsearSiNo(avisoRaw, porDefecto: false);
      final tieneDatosMedicos =
          sangreRaw.isNotEmpty || alergiasRaw.isNotEmpty;
      final aceptaSalud = _parsearSiNo(saludRaw, porDefecto: false);

      if (!aceptaPatria || !aceptaAviso) {
        throw ViolacionPrivacidadException(
          'Para registrar al alumno son obligatorios patria_potestad=SI y aviso_privacidad=SI.',
        );
      }
      if (tieneDatosMedicos && !aceptaSalud) {
        throw ViolacionPrivacidadException(
          'Si capturas tipo_sangre o alergias, debes marcar consentimiento_salud=SI.',
        );
      }
      if (nombreAlumno.isEmpty || apellidosAlumno.isEmpty || nombreTutor.isEmpty) {
        throw ArgumentError(
          'nombre_alumno, apellidos_alumno y nombre_tutor son obligatorios.',
        );
      }

      var tutor = _buscarTutorExistente(motor, nombreTutor, telefono);
      if (tutor == null) {
        final nuevoTutorId = motor.nuevoIdDeFamilia('tutor');
        tutor = TutorFamilia(
          id: nuevoTutorId,
          academiaId: motor.academia.id,
          nombreCompleto: nombreTutor,
          telefonoWhatsapp: telefono,
          correo: correoRaw,
          parentesco: parentesco,
          consentimiento: ConsentimientoTutor(
            tutorId: nuevoTutorId,
            declaracionPatriaPotestad: aceptaPatria,
            aceptoAvisoIntegral: aceptaAviso,
            consentimientoSaludExpreso: aceptaSalud,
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
      } else if (tieneDatosMedicos &&
          aceptaSalud &&
          !tutor.consentimiento.consentimientoSaludExpreso) {
        tutor = tutor.copyWith(
          consentimiento: tutor.consentimiento.copyWith(
            consentimientoSaludExpreso: true,
          ),
        );
        motor.registrarTutor(
          tutor,
          actorUsuarioId: actorUsuarioId,
          rolActor: rolActor,
        );
      }

      final alumnoId = motor.nuevoIdDeFamilia('alumno');
      final alumno = Alumno(
        id: alumnoId,
        academiaId: motor.academia.id,
        tutorId: tutor.id,
        nombre: nombreAlumno,
        apellidos: apellidosAlumno,
        fechaNacimientoIso: fechaNacIso,
        sexoRama: rama,
        gradoActualId: grado.id,
        fechaUltimoGradoIso: hoyIso(),
        asistenciasEnGradoActual: 0,
        horarioGrupo: grupo,
        tipoSangreOpcional: sangreRaw.isEmpty ? null : sangreRaw,
        alergiasCuidadosOpcional: alergiasRaw.isEmpty ? null : alergiasRaw,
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
          numeroFila: numeroFila,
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

String _formatearFechaIso(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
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
      return _formatearFechaIso(dt);
    }
  }
  final dmy = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(texto);
  if (dmy != null) {
    final day = int.parse(dmy.group(1)!);
    final m = int.parse(dmy.group(2)!);
    final y = int.parse(dmy.group(3)!);
    final dt = DateTime(y, m, day);
    if (dt.year == y && dt.month == m && dt.day == day) {
      return _formatearFechaIso(dt);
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
