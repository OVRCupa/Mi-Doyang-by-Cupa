import 'academia.dart';

/// M4 · Dictamen de elegibilidad de un alumno para presentar examen de grado.
class DictamenElegibilidad {
  final String alumnoId;
  final GradoCinta gradoActual;
  final GradoCinta? siguienteGrado;
  final bool elegible;
  final bool cumpleAsistencias;
  final bool cumpleTiempoMeses;
  final bool cumplePagosAlCorriente;
  final int asistenciasActuales;
  final int asistenciasRequeridas;
  final int porcentajeAsistenciaActual;
  final int porcentajeAsistenciaRequerido;
  final int presentes;
  final int faltas;
  final int justificadas;
  final int mesesTranscurridos;
  final int mesesRequeridos;
  final int adeudoCentavos;
  final List<String> motivos;

  DictamenElegibilidad({
    required this.alumnoId,
    required this.gradoActual,
    required this.siguienteGrado,
    required this.elegible,
    required this.cumpleAsistencias,
    required this.cumpleTiempoMeses,
    required this.cumplePagosAlCorriente,
    required this.asistenciasActuales,
    required this.asistenciasRequeridas,
    this.porcentajeAsistenciaActual = 0,
    this.porcentajeAsistenciaRequerido = 0,
    this.presentes = 0,
    this.faltas = 0,
    this.justificadas = 0,
    required this.mesesTranscurridos,
    required this.mesesRequeridos,
    required this.adeudoCentavos,
    required List<String> motivos,
  }) : motivos = List<String>.unmodifiable(motivos);

  /// Alias descriptivo de los motivos por los que no cumple elegibilidad.
  List<String> get motivosNoElegible => motivos;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'alumnoId': alumnoId,
        'gradoActual': gradoActual.toJson(),
        'siguienteGrado': siguienteGrado?.toJson(),
        'elegible': elegible,
        'cumpleAsistencias': cumpleAsistencias,
        'cumpleTiempoMeses': cumpleTiempoMeses,
        'cumplePagosAlCorriente': cumplePagosAlCorriente,
        'asistenciasActuales': asistenciasActuales,
        'asistenciasRequeridas': asistenciasRequeridas,
        'porcentajeAsistenciaActual': porcentajeAsistenciaActual,
        'porcentajeAsistenciaRequerido': porcentajeAsistenciaRequerido,
        'presentes': presentes,
        'faltas': faltas,
        'justificadas': justificadas,
        'mesesTranscurridos': mesesTranscurridos,
        'mesesRequeridos': mesesRequeridos,
        'adeudoCentavos': adeudoCentavos,
        'motivos': motivos,
      };
}

/// Las 5 secciones de la hoja de examen de la academia, en el orden del papel.
enum SeccionExamen {
  soguiKisul('sogui_kisul', 'Sogui kisul', 'Básicos'),
  balKisul('bal_kisul', 'Bal kisul', 'Pateo'),
  poomsae('poomsae', 'Poomsaes', 'Formas'),
  sonKisul('son_kisul', 'Son kisul gong kiok maki', 'Defensa personal'),
  kyokPa('kyok_pa', 'Kyok pa', 'Rompimiento de tabla');

  const SeccionExamen(this.clave, this.nombre, this.descripcion);

  /// Clave estable para guardar en JSON y mandar al servidor.
  final String clave;

  /// Nombre como viene en la hoja (por ejemplo "Bal kisul").
  final String nombre;

  /// Qué evalúa, en palabras de todos los días (por ejemplo "Pateo").
  final String descripcion;

  static SeccionExamen? desdeClave(String clave) {
    for (final s in SeccionExamen.values) {
      if (s.clave == clave) return s;
    }
    return null;
  }
}

/// Cómo califica el sinodal un bloque.
enum ModoCalificacionBloque {
  /// Una sección a la vez, 5 alumnos por fila (lo recomendado).
  porFila('por_fila'),

  /// Un alumno a la vez, sus 5 secciones.
  porAlumno('por_alumno'),

  /// Solo Aprobado o No aprobado, sin calificar secciones.
  soloDictamen('solo_dictamen');

  const ModoCalificacionBloque(this.clave);
  final String clave;

  static ModoCalificacionBloque desdeClave(String? clave) {
    for (final m in ModoCalificacionBloque.values) {
      if (m.clave == clave) return m;
    }
    return ModoCalificacionBloque.porFila;
  }
}

/// Un bloque del día del examen: un horario y un grupo de alumnos.
/// Los números de los alumnos del bloque 2 empiezan en 201, del 3 en 301…
class BloqueExamen {
  final int numero;

  /// Hora de inicio en formato 24 h, por ejemplo "09:00".
  final String horaInicio;

  /// Hora de fin en formato 24 h, por ejemplo "10:30".
  final String horaFin;
  final ModoCalificacionBloque modo;

  /// Quién firmó el bloque. Una vez firmado, sus calificaciones ya no cambian.
  final String? firmadoPorOpcional;
  final String? firmadoEnIsoOpcional;
  final String? firmaPngBase64Opcional;
  final String? destacadoInscripcionIdOpcional;
  final String? comentarioGeneralOpcional;
  final bool reabierto;
  final Map<String, dynamic>? respaldoAntesReabrirOpcional;

  BloqueExamen({
    required this.numero,
    required this.horaInicio,
    required this.horaFin,
    this.modo = ModoCalificacionBloque.porFila,
    this.firmadoPorOpcional,
    this.firmadoEnIsoOpcional,
    this.firmaPngBase64Opcional,
    this.destacadoInscripcionIdOpcional,
    this.comentarioGeneralOpcional,
    this.reabierto = false,
    this.respaldoAntesReabrirOpcional,
  }) {
    if (numero < 1 || numero > 9) {
      throw ArgumentError.value(numero, 'numero', 'El bloque debe ser del 1 al 9.');
    }
  }

  bool get firmado => firmadoEnIsoOpcional != null;

  /// Primer número de alumno del bloque (bloque 2 → 201).
  int get primerNumero => numero * 100 + 1;

  BloqueExamen copyWith({
    String? horaInicio,
    String? horaFin,
    ModoCalificacionBloque? modo,
    String? firmadoPorOpcional,
    String? firmadoEnIsoOpcional,
    String? firmaPngBase64Opcional,
    String? destacadoInscripcionIdOpcional,
    String? comentarioGeneralOpcional,
    bool? reabierto,
    Map<String, dynamic>? respaldoAntesReabrirOpcional,
    bool limpiarFirma = false,
    bool limpiarDestacado = false,
    bool limpiarRespaldo = false,
  }) {
    return BloqueExamen(
      numero: numero,
      horaInicio: horaInicio ?? this.horaInicio,
      horaFin: horaFin ?? this.horaFin,
      modo: modo ?? this.modo,
      firmadoPorOpcional:
          limpiarFirma ? null : (firmadoPorOpcional ?? this.firmadoPorOpcional),
      firmadoEnIsoOpcional:
          limpiarFirma ? null : (firmadoEnIsoOpcional ?? this.firmadoEnIsoOpcional),
      firmaPngBase64Opcional: limpiarFirma
          ? null
          : (firmaPngBase64Opcional ?? this.firmaPngBase64Opcional),
      destacadoInscripcionIdOpcional: limpiarDestacado
          ? null
          : (destacadoInscripcionIdOpcional ?? this.destacadoInscripcionIdOpcional),
      comentarioGeneralOpcional:
          comentarioGeneralOpcional ?? this.comentarioGeneralOpcional,
      reabierto: reabierto ?? this.reabierto,
      respaldoAntesReabrirOpcional: limpiarRespaldo
          ? null
          : (respaldoAntesReabrirOpcional ?? this.respaldoAntesReabrirOpcional),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'numero': numero,
        'horaInicio': horaInicio,
        'horaFin': horaFin,
        'modo': modo.clave,
        'firmadoPorOpcional': firmadoPorOpcional,
        'firmadoEnIsoOpcional': firmadoEnIsoOpcional,
        if (firmaPngBase64Opcional != null)
          'firmaPngBase64Opcional': firmaPngBase64Opcional,
        if (destacadoInscripcionIdOpcional != null)
          'destacadoInscripcionIdOpcional': destacadoInscripcionIdOpcional,
        if (comentarioGeneralOpcional != null)
          'comentarioGeneralOpcional': comentarioGeneralOpcional,
        if (reabierto) 'reabierto': reabierto,
        if (respaldoAntesReabrirOpcional != null)
          'respaldoAntesReabrirOpcional': respaldoAntesReabrirOpcional,
      };

  factory BloqueExamen.fromJson(Map<String, dynamic> json) {
    return BloqueExamen(
      numero: (json['numero'] as num).toInt(),
      horaInicio: json['horaInicio'] as String,
      horaFin: json['horaFin'] as String,
      modo: ModoCalificacionBloque.desdeClave(json['modo'] as String?),
      firmadoPorOpcional: json['firmadoPorOpcional'] as String?,
      firmadoEnIsoOpcional: json['firmadoEnIsoOpcional'] as String?,
      firmaPngBase64Opcional: json['firmaPngBase64Opcional'] as String?,
      destacadoInscripcionIdOpcional:
          json['destacadoInscripcionIdOpcional'] as String?,
      comentarioGeneralOpcional: json['comentarioGeneralOpcional'] as String?,
      reabierto: json['reabierto'] as bool? ?? false,
      respaldoAntesReabrirOpcional: json['respaldoAntesReabrirOpcional'] is Map
          ? Map<String, dynamic>.from(json['respaldoAntesReabrirOpcional'] as Map)
          : null,
    );
  }
}

/// Grupo de examen dentro de una convocatoria (independiente del grupo de clase).
class GrupoExamen {
  final String id;
  final String nombre;
  final List<String> instructoresIds;

  GrupoExamen({
    required this.id,
    required this.nombre,
    List<String>? instructoresIds,
  }) : instructoresIds =
            List<String>.unmodifiable(instructoresIds ?? const <String>[]) {
    if (nombre.trim().isEmpty) {
      throw ArgumentError('El nombre del grupo de examen no puede estar vacío.');
    }
  }

  GrupoExamen copyWith({
    String? nombre,
    List<String>? instructoresIds,
  }) {
    return GrupoExamen(
      id: id,
      nombre: nombre ?? this.nombre,
      instructoresIds: instructoresIds ?? this.instructoresIds,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'nombre': nombre,
        'instructoresIds': instructoresIds,
      };

  factory GrupoExamen.fromJson(Map<String, dynamic> json) {
    return GrupoExamen(
      id: json['id'] as String,
      nombre: json['nombre'] as String,
      instructoresIds: (json['instructoresIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
    );
  }
}

/// M4 · Convocatoria oficial de examen interno de grados del dojang.
class ConvocatoriaExamen {
  final String id;
  final String academiaId;
  final String titulo;
  final String fechaIso;
  final String sinodal;
  final bool cerrada;

  /// Bloques del día, con su horario y modo de calificación.
  final List<BloqueExamen> bloques;

  /// Calificación mínima para aprobar (promedio de las 5 secciones, de 0 a 10).
  final double calificacionMinima;

  /// Se vuelve `true` al imprimir las pegatinas: desde ahí los números no cambian.
  final bool numerosFijos;

  /// Grupos de examen independientes del grupo de clase.
  final List<GrupoExamen> gruposExamen;

  /// Rubros que se califican en este examen (por defecto los 5).
  final List<SeccionExamen> rubrosActivos;

  /// Cada grupo de examen es también su bloque (grupo 1 → bloque 1…): al mover
  /// a un alumno de grupo también cambia de bloque.
  final bool gruposComoBloques;

  ConvocatoriaExamen({
    required this.id,
    required this.academiaId,
    required this.titulo,
    required this.fechaIso,
    required this.sinodal,
    this.cerrada = false,
    List<BloqueExamen>? bloques,
    this.calificacionMinima = 7.0,
    this.numerosFijos = false,
    List<GrupoExamen>? gruposExamen,
    List<SeccionExamen>? rubrosActivos,
    this.gruposComoBloques = false,
  })  : bloques =
            List<BloqueExamen>.unmodifiable(bloques ?? const <BloqueExamen>[]),
        gruposExamen = List<GrupoExamen>.unmodifiable(
            gruposExamen ?? const <GrupoExamen>[]),
        rubrosActivos = List<SeccionExamen>.unmodifiable(
            rubrosActivos ?? SeccionExamen.values) {
    if (this.rubrosActivos.isEmpty) {
      throw ArgumentError('Debe haber al menos un rubro activo en el examen.');
    }
    if (calificacionMinima < 0 || calificacionMinima > 10) {
      throw ArgumentError.value(
        calificacionMinima,
        'calificacionMinima',
        'La calificación mínima debe estar entre 0 y 10.',
      );
    }
  }

  BloqueExamen? bloque(int numero) {
    for (final b in bloques) {
      if (b.numero == numero) return b;
    }
    return null;
  }

  ConvocatoriaExamen copyWith({
    String? id,
    String? academiaId,
    String? titulo,
    String? fechaIso,
    String? sinodal,
    bool? cerrada,
    List<BloqueExamen>? bloques,
    double? calificacionMinima,
    bool? numerosFijos,
    List<GrupoExamen>? gruposExamen,
    List<SeccionExamen>? rubrosActivos,
    bool? gruposComoBloques,
  }) {
    return ConvocatoriaExamen(
      id: id ?? this.id,
      academiaId: academiaId ?? this.academiaId,
      titulo: titulo ?? this.titulo,
      fechaIso: fechaIso ?? this.fechaIso,
      sinodal: sinodal ?? this.sinodal,
      cerrada: cerrada ?? this.cerrada,
      bloques: bloques ?? this.bloques,
      calificacionMinima: calificacionMinima ?? this.calificacionMinima,
      numerosFijos: numerosFijos ?? this.numerosFijos,
      gruposExamen: gruposExamen ?? this.gruposExamen,
      rubrosActivos: rubrosActivos ?? this.rubrosActivos,
      gruposComoBloques: gruposComoBloques ?? this.gruposComoBloques,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'academiaId': academiaId,
        'titulo': titulo,
        'fechaIso': fechaIso,
        'sinodal': sinodal,
        'cerrada': cerrada,
        'bloques': bloques.map((b) => b.toJson()).toList(),
        'calificacionMinima': calificacionMinima,
        'numerosFijos': numerosFijos,
        if (gruposExamen.isNotEmpty)
          'gruposExamen': gruposExamen.map((g) => g.toJson()).toList(),
        if (rubrosActivos.length != SeccionExamen.values.length)
          'rubrosActivos': rubrosActivos.map((r) => r.clave).toList(),
        if (gruposComoBloques) 'gruposComoBloques': true,
      };

  factory ConvocatoriaExamen.fromJson(Map<String, dynamic> json) {
    final bloquesJson = json['bloques'];
    final gruposJson = json['gruposExamen'];
    final rubrosJson = json['rubrosActivos'];
    return ConvocatoriaExamen(
      id: json['id'] as String,
      academiaId: json['academiaId'] as String,
      titulo: json['titulo'] as String,
      fechaIso: json['fechaIso'] as String,
      sinodal: json['sinodal'] as String,
      cerrada: (json['cerrada'] as bool?) ?? false,
      bloques: bloquesJson is List
          ? bloquesJson
              .map((b) => BloqueExamen.fromJson(Map<String, dynamic>.from(b as Map)))
              .toList()
          : const <BloqueExamen>[],
      calificacionMinima: (json['calificacionMinima'] as num?)?.toDouble() ?? 7.0,
      numerosFijos: (json['numerosFijos'] as bool?) ?? false,
      gruposExamen: gruposJson is List
          ? gruposJson
              .map((g) => GrupoExamen.fromJson(Map<String, dynamic>.from(g as Map)))
              .toList()
          : const <GrupoExamen>[],
      rubrosActivos: rubrosJson is List
          ? rubrosJson
              .map((r) => SeccionExamen.desdeClave(r.toString()))
              .whereType<SeccionExamen>()
              .toSet()
              .toList()
          : null,
      gruposComoBloques: (json['gruposComoBloques'] as bool?) ?? false,
    );
  }
}

/// M4 · Calificaciones del alumno en su examen de grado, por las 5 secciones
/// de la hoja (de 0 a 10). Se puede guardar a medias: el sinodal califica una
/// sección a la vez para toda la fila.
class EvaluacionExamen {
  /// Calificación de 0 a 10 por sección. Falta la sección si no se ha calificado.
  final Map<SeccionExamen, double> calificaciones;

  /// Comentario escrito (teclado o S Pen convertido a texto) por sección.
  final Map<SeccionExamen, String> notasPorSeccion;

  /// Comentario general del sinodal.
  final String observaciones;

  /// Trazos del S Pen guardados como JSON (para volver a dibujarlos), si los hay.
  final String? trazosSPenJsonOpcional;

  /// `true` Aprobado, `false` No aprobado, `null` decide el promedio.
  final bool? dictamenManualOpcional;

  /// Mínimo para aprobar por promedio (viene de la convocatoria).
  final double calificacionMinima;

  final String evaluadoEnIso;

  EvaluacionExamen({
    Map<SeccionExamen, double>? calificaciones,
    Map<SeccionExamen, String>? notasPorSeccion,
    this.observaciones = '',
    this.trazosSPenJsonOpcional,
    this.dictamenManualOpcional,
    this.calificacionMinima = 7.0,
    required this.evaluadoEnIso,
  })  : calificaciones = Map<SeccionExamen, double>.unmodifiable(
          calificaciones ?? const <SeccionExamen, double>{},
        ),
        notasPorSeccion = Map<SeccionExamen, String>.unmodifiable(
          notasPorSeccion ?? const <SeccionExamen, String>{},
        ) {
    for (final entry in this.calificaciones.entries) {
      if (entry.value.isNaN || entry.value < 0 || entry.value > 10) {
        throw ArgumentError.value(
          entry.value,
          entry.key.nombre,
          'La calificación debe estar entre 0 y 10.',
        );
      }
    }
  }

  /// Ya tiene las 5 secciones calificadas.
  bool get completa => SeccionExamen.values.every(calificaciones.containsKey);

  /// Promedio de las secciones calificadas, o `null` si no hay ninguna.
  double? get promedio {
    if (calificaciones.isEmpty) return null;
    final suma = calificaciones.values.fold<double>(0, (a, b) => a + b);
    return suma / calificaciones.length;
  }

  /// Ya hay resultado: un dictamen manual o las 5 secciones calificadas.
  bool get tieneResultado => dictamenManualOpcional != null || completa;

  /// Aprobado si el sinodal lo marcó así, o si con las 5 secciones el promedio
  /// alcanza la calificación mínima.
  bool get aprobado {
    final manual = dictamenManualOpcional;
    if (manual != null) return manual;
    final p = promedio;
    return completa && p != null && p + 1e-9 >= calificacionMinima;
  }

  bool estaCompletaPara(List<SeccionExamen> rubrosActivos) =>
      rubrosActivos.every(calificaciones.containsKey);

  double? promedioPara(List<SeccionExamen> rubrosActivos) {
    final vals = <double>[
      for (final s in rubrosActivos) ?calificaciones[s],
    ];
    if (vals.isEmpty) return null;
    final suma = vals.fold<double>(0, (a, b) => a + b);
    return suma / vals.length;
  }

  bool tieneResultadoPara(List<SeccionExamen> rubrosActivos) =>
      dictamenManualOpcional != null || estaCompletaPara(rubrosActivos);

  bool aprobadoPara(List<SeccionExamen> rubrosActivos) {
    final manual = dictamenManualOpcional;
    if (manual != null) return manual;
    final p = promedioPara(rubrosActivos);
    return estaCompletaPara(rubrosActivos) &&
        p != null &&
        p + 1e-9 >= calificacionMinima;
  }

  /// Devuelve una copia con la calificación de una sección.
  EvaluacionExamen conCalificacion(
    SeccionExamen seccion,
    double calificacion, {
    String? nota,
    required String evaluadoEnIso,
  }) {
    final nuevas = Map<SeccionExamen, double>.from(calificaciones)
      ..[seccion] = calificacion;
    final notas = Map<SeccionExamen, String>.from(notasPorSeccion);
    if (nota != null) {
      if (nota.trim().isEmpty) {
        notas.remove(seccion);
      } else {
        notas[seccion] = nota.trim();
      }
    }
    return EvaluacionExamen(
      calificaciones: nuevas,
      notasPorSeccion: notas,
      observaciones: observaciones,
      trazosSPenJsonOpcional: trazosSPenJsonOpcional,
      dictamenManualOpcional: dictamenManualOpcional,
      calificacionMinima: calificacionMinima,
      evaluadoEnIso: evaluadoEnIso,
    );
  }

  /// Copia con el comentario de una sección, aunque todavía no tenga
  /// calificación. Un texto vacío borra el comentario.
  EvaluacionExamen conNota(
    SeccionExamen seccion,
    String nota, {
    required String evaluadoEnIso,
  }) {
    final notas = Map<SeccionExamen, String>.from(notasPorSeccion);
    if (nota.trim().isEmpty) {
      notas.remove(seccion);
    } else {
      notas[seccion] = nota.trim();
    }
    return copyWith(notasPorSeccion: notas, evaluadoEnIso: evaluadoEnIso);
  }

  /// Secciones que todavía no tienen calificación, en el orden de la hoja.
  List<SeccionExamen> get seccionesFaltantes => SeccionExamen.values
      .where((s) => !calificaciones.containsKey(s))
      .toList();

  /// Secciones de [rubrosActivos] que todavía no tienen calificación.
  List<SeccionExamen> seccionesFaltantesPara(
    List<SeccionExamen> rubrosActivos,
  ) =>
      rubrosActivos.where((s) => !calificaciones.containsKey(s)).toList();

  /// Suma un cambio hecho en otro aparato sin borrar lo que ya estaba: solo
  /// toca las secciones, comentarios o dictamen que vienen en [cambio].
  EvaluacionExamen conCambio(
    Map<String, dynamic> cambio, {
    required String evaluadoEnIso,
  }) {
    var r = copyWith(evaluadoEnIso: evaluadoEnIso);
    final califs = cambio['calificaciones'];
    if (califs is Map) {
      for (final e in califs.entries) {
        final seccion = SeccionExamen.desdeClave(e.key.toString());
        final valor = e.value;
        if (seccion == null || valor is! num) continue;
        r = r.conCalificacion(
          seccion,
          valor.toDouble(),
          evaluadoEnIso: evaluadoEnIso,
        );
      }
    }
    final notas = cambio['notasPorSeccion'];
    if (notas is Map) {
      for (final e in notas.entries) {
        final seccion = SeccionExamen.desdeClave(e.key.toString());
        final valor = e.value;
        if (seccion == null || valor is! String) continue;
        r = r.conNota(seccion, valor, evaluadoEnIso: evaluadoEnIso);
      }
    }
    final observaciones = cambio['observaciones'];
    final trazos = cambio['trazosSPenJsonOpcional'];
    r = r.copyWith(
      observaciones: observaciones is String ? observaciones : null,
      trazosSPenJsonOpcional: trazos is String ? trazos : null,
    );
    if (cambio.containsKey('dictamenManualOpcional')) {
      final dictamen = cambio['dictamenManualOpcional'];
      r = r.conDictamen(
        dictamen is bool ? dictamen : null,
        evaluadoEnIso: evaluadoEnIso,
      );
    }
    return r;
  }

  /// Copia con el dictamen manual. Pasa `null` para que decida el promedio.
  EvaluacionExamen conDictamen(bool? dictamen, {required String evaluadoEnIso}) {
    return EvaluacionExamen(
      calificaciones: calificaciones,
      notasPorSeccion: notasPorSeccion,
      observaciones: observaciones,
      trazosSPenJsonOpcional: trazosSPenJsonOpcional,
      dictamenManualOpcional: dictamen,
      calificacionMinima: calificacionMinima,
      evaluadoEnIso: evaluadoEnIso,
    );
  }

  EvaluacionExamen copyWith({
    Map<SeccionExamen, double>? calificaciones,
    Map<SeccionExamen, String>? notasPorSeccion,
    String? observaciones,
    String? trazosSPenJsonOpcional,
    bool? dictamenManualOpcional,
    double? calificacionMinima,
    String? evaluadoEnIso,
  }) {
    return EvaluacionExamen(
      calificaciones: calificaciones ?? this.calificaciones,
      notasPorSeccion: notasPorSeccion ?? this.notasPorSeccion,
      observaciones: observaciones ?? this.observaciones,
      trazosSPenJsonOpcional:
          trazosSPenJsonOpcional ?? this.trazosSPenJsonOpcional,
      dictamenManualOpcional:
          dictamenManualOpcional ?? this.dictamenManualOpcional,
      calificacionMinima: calificacionMinima ?? this.calificacionMinima,
      evaluadoEnIso: evaluadoEnIso ?? this.evaluadoEnIso,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'calificaciones': <String, dynamic>{
          for (final e in calificaciones.entries) e.key.clave: e.value,
        },
        'notasPorSeccion': <String, dynamic>{
          for (final e in notasPorSeccion.entries) e.key.clave: e.value,
        },
        'observaciones': observaciones,
        'trazosSPenJsonOpcional': trazosSPenJsonOpcional,
        'dictamenManualOpcional': dictamenManualOpcional,
        'calificacionMinima': calificacionMinima,
        'promedio': promedio,
        'aprobado': aprobado,
        'evaluadoEnIso': evaluadoEnIso,
      };

  factory EvaluacionExamen.fromJson(Map<String, dynamic> json) {
    final evaluadoEnIso = json['evaluadoEnIso'] as String;
    final observaciones = (json['observaciones'] as String?) ?? '';

    // Evaluaciones guardadas antes de la hoja de 5 secciones (poomsae, kyorugi,
    // rompimiento y teoría de 0 a 100): se conserva el resultado y las
    // calificaciones viejas quedan escritas en las observaciones.
    if (!json.containsKey('calificaciones') && json.containsKey('poomsae')) {
      final anteriores = 'Calificación anterior (0 a 100): '
          'Poomsae ${json['poomsae']}, Kyorugi ${json['kyorugi']}, '
          'Rompimiento ${json['rompimiento']}, Teoría ${json['teoria']}.';
      return EvaluacionExamen(
        observaciones:
            observaciones.isEmpty ? anteriores : '$observaciones\n$anteriores',
        dictamenManualOpcional: (json['aprobado'] as bool?) ?? false,
        evaluadoEnIso: evaluadoEnIso,
      );
    }

    final calificaciones = <SeccionExamen, double>{};
    final crudas = json['calificaciones'];
    if (crudas is Map) {
      for (final e in crudas.entries) {
        final seccion = SeccionExamen.desdeClave(e.key.toString());
        if (seccion != null && e.value is num) {
          calificaciones[seccion] = (e.value as num).toDouble();
        }
      }
    }
    final notas = <SeccionExamen, String>{};
    final notasCrudas = json['notasPorSeccion'];
    if (notasCrudas is Map) {
      for (final e in notasCrudas.entries) {
        final seccion = SeccionExamen.desdeClave(e.key.toString());
        if (seccion != null && e.value is String) {
          notas[seccion] = e.value as String;
        }
      }
    }
    return EvaluacionExamen(
      calificaciones: calificaciones,
      notasPorSeccion: notas,
      observaciones: observaciones,
      trazosSPenJsonOpcional: json['trazosSPenJsonOpcional'] as String?,
      dictamenManualOpcional: json['dictamenManualOpcional'] as bool?,
      calificacionMinima: (json['calificacionMinima'] as num?)?.toDouble() ?? 7.0,
      evaluadoEnIso: evaluadoEnIso,
    );
  }
}

/// M4 · Inscripción de un alumno a una [ConvocatoriaExamen].
class InscripcionExamen {
  final String id;
  final String convocatoriaId;
  final String alumnoId;
  final String gradoActualId;
  final String gradoAspiradoId;
  final String cargoId;
  final bool excepcionAutorizada;
  final String? motivoExcepcionOpcional;
  final bool consentimientoTutorAceptado;
  final EvaluacionExamen? evaluacionOpcional;

  /// Bloque del día del examen (1 a 9), si ya se asignó.
  final int? bloqueOpcional;

  /// Número del alumno para el día (bloque 2 → 201, 202…), si ya se asignó.
  final int? numeroOpcional;

  /// `true` llegó, `false` faltó, `null` aún no se pasa lista.
  final bool? presenteOpcional;

  /// Cuándo se le envió la invitación al examen a la familia.
  final String? invitacionEnviadaEnIsoOpcional;

  /// Grupo de examen asignado en esta convocatoria (independiente del grupo de clase).
  final String? grupoExamenIdOpcional;

  const InscripcionExamen({
    required this.id,
    required this.convocatoriaId,
    required this.alumnoId,
    required this.gradoActualId,
    required this.gradoAspiradoId,
    required this.cargoId,
    this.excepcionAutorizada = false,
    this.motivoExcepcionOpcional,
    required this.consentimientoTutorAceptado,
    this.evaluacionOpcional,
    this.bloqueOpcional,
    this.numeroOpcional,
    this.presenteOpcional,
    this.invitacionEnviadaEnIsoOpcional,
    this.grupoExamenIdOpcional,
  });

  bool get falto => presenteOpcional == false;

  /// Copia sin bloque ni número (el alumno vuelve a "por acomodar").
  InscripcionExamen sinBloque() => InscripcionExamen(
        id: id,
        convocatoriaId: convocatoriaId,
        alumnoId: alumnoId,
        gradoActualId: gradoActualId,
        gradoAspiradoId: gradoAspiradoId,
        cargoId: cargoId,
        excepcionAutorizada: excepcionAutorizada,
        motivoExcepcionOpcional: motivoExcepcionOpcional,
        consentimientoTutorAceptado: consentimientoTutorAceptado,
        evaluacionOpcional: evaluacionOpcional,
        presenteOpcional: presenteOpcional,
        invitacionEnviadaEnIsoOpcional: invitacionEnviadaEnIsoOpcional,
        grupoExamenIdOpcional: grupoExamenIdOpcional,
      );

  InscripcionExamen copyWith({
    String? id,
    String? convocatoriaId,
    String? alumnoId,
    String? gradoActualId,
    String? gradoAspiradoId,
    String? cargoId,
    bool? excepcionAutorizada,
    String? motivoExcepcionOpcional,
    bool? consentimientoTutorAceptado,
    EvaluacionExamen? evaluacionOpcional,
    int? bloqueOpcional,
    int? numeroOpcional,
    bool? presenteOpcional,
    String? invitacionEnviadaEnIsoOpcional,
    String? grupoExamenIdOpcional,
    bool limpiarGrupoExamen = false,
    bool limpiarEvaluacion = false,
  }) {
    return InscripcionExamen(
      id: id ?? this.id,
      convocatoriaId: convocatoriaId ?? this.convocatoriaId,
      alumnoId: alumnoId ?? this.alumnoId,
      gradoActualId: gradoActualId ?? this.gradoActualId,
      gradoAspiradoId: gradoAspiradoId ?? this.gradoAspiradoId,
      cargoId: cargoId ?? this.cargoId,
      excepcionAutorizada: excepcionAutorizada ?? this.excepcionAutorizada,
      motivoExcepcionOpcional:
          motivoExcepcionOpcional ?? this.motivoExcepcionOpcional,
      consentimientoTutorAceptado:
          consentimientoTutorAceptado ?? this.consentimientoTutorAceptado,
      evaluacionOpcional: limpiarEvaluacion
          ? null
          : (evaluacionOpcional ?? this.evaluacionOpcional),
      bloqueOpcional: bloqueOpcional ?? this.bloqueOpcional,
      numeroOpcional: numeroOpcional ?? this.numeroOpcional,
      presenteOpcional: presenteOpcional ?? this.presenteOpcional,
      invitacionEnviadaEnIsoOpcional:
          invitacionEnviadaEnIsoOpcional ?? this.invitacionEnviadaEnIsoOpcional,
      grupoExamenIdOpcional: limpiarGrupoExamen
          ? null
          : (grupoExamenIdOpcional ?? this.grupoExamenIdOpcional),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'convocatoriaId': convocatoriaId,
        'alumnoId': alumnoId,
        'gradoActualId': gradoActualId,
        'gradoAspiradoId': gradoAspiradoId,
        'cargoId': cargoId,
        'excepcionAutorizada': excepcionAutorizada,
        'motivoExcepcionOpcional': motivoExcepcionOpcional,
        'consentimientoTutorAceptado': consentimientoTutorAceptado,
        'evaluacionOpcional': evaluacionOpcional?.toJson(),
        'bloque': bloqueOpcional,
        'numero': numeroOpcional,
        'presente': presenteOpcional,
        'invitacionEnviadaEnIsoOpcional': invitacionEnviadaEnIsoOpcional,
        if (grupoExamenIdOpcional != null)
          'grupoExamenIdOpcional': grupoExamenIdOpcional,
      };

  factory InscripcionExamen.fromJson(Map<String, dynamic> json) {
    return InscripcionExamen(
      id: json['id'] as String,
      convocatoriaId: json['convocatoriaId'] as String,
      alumnoId: json['alumnoId'] as String,
      gradoActualId: json['gradoActualId'] as String,
      gradoAspiradoId: json['gradoAspiradoId'] as String,
      cargoId: json['cargoId'] as String,
      excepcionAutorizada: (json['excepcionAutorizada'] as bool?) ?? false,
      motivoExcepcionOpcional: json['motivoExcepcionOpcional'] as String?,
      consentimientoTutorAceptado: json['consentimientoTutorAceptado'] as bool,
      evaluacionOpcional: json['evaluacionOpcional'] == null
          ? null
          : EvaluacionExamen.fromJson(
              Map<String, dynamic>.from(json['evaluacionOpcional'] as Map),
            ),
      bloqueOpcional: (json['bloque'] as num?)?.toInt(),
      numeroOpcional: (json['numero'] as num?)?.toInt(),
      presenteOpcional: json['presente'] as bool?,
      invitacionEnviadaEnIsoOpcional:
          json['invitacionEnviadaEnIsoOpcional'] as String?,
      grupoExamenIdOpcional: json['grupoExamenIdOpcional'] as String?,
    );
  }
}

/// M4 · Registro histórico de ascenso de cinta/grado de un alumno.
class RegistroHistorialGrado {
  final String id;
  final String alumnoId;
  final String gradoId;
  final String obtenidoEnIso;
  final String sinodal;
  final String? convocatoriaIdOpcional;
  final bool esAjusteManual;
  final String? ajustadoPorOpcional;

  const RegistroHistorialGrado({
    required this.id,
    required this.alumnoId,
    required this.gradoId,
    required this.obtenidoEnIso,
    required this.sinodal,
    this.convocatoriaIdOpcional,
    this.esAjusteManual = false,
    this.ajustadoPorOpcional,
  });

  RegistroHistorialGrado copyWith({
    String? id,
    String? alumnoId,
    String? gradoId,
    String? obtenidoEnIso,
    String? sinodal,
    String? convocatoriaIdOpcional,
    bool? esAjusteManual,
    String? ajustadoPorOpcional,
  }) {
    return RegistroHistorialGrado(
      id: id ?? this.id,
      alumnoId: alumnoId ?? this.alumnoId,
      gradoId: gradoId ?? this.gradoId,
      obtenidoEnIso: obtenidoEnIso ?? this.obtenidoEnIso,
      sinodal: sinodal ?? this.sinodal,
      convocatoriaIdOpcional:
          convocatoriaIdOpcional ?? this.convocatoriaIdOpcional,
      esAjusteManual: esAjusteManual ?? this.esAjusteManual,
      ajustadoPorOpcional: ajustadoPorOpcional ?? this.ajustadoPorOpcional,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'alumnoId': alumnoId,
        'gradoId': gradoId,
        'obtenidoEnIso': obtenidoEnIso,
        'sinodal': sinodal,
        'convocatoriaIdOpcional': convocatoriaIdOpcional,
        if (esAjusteManual) 'esAjusteManual': esAjusteManual,
        'ajustadoPorOpcional': ?ajustadoPorOpcional,
      };

  factory RegistroHistorialGrado.fromJson(Map<String, dynamic> json) {
    return RegistroHistorialGrado(
      id: json['id'] as String,
      alumnoId: json['alumnoId'] as String,
      gradoId: json['gradoId'] as String,
      obtenidoEnIso: json['obtenidoEnIso'] as String,
      sinodal: json['sinodal'] as String,
      convocatoriaIdOpcional: json['convocatoriaIdOpcional'] as String?,
      esAjusteManual: (json['esAjusteManual'] as bool?) ?? false,
      ajustadoPorOpcional: json['ajustadoPorOpcional'] as String?,
    );
  }
}

/// Lo que se comparte al terminar un examen (ver `MotorDoyang.resumenDeExamen`).
class ResumenExamen {
  final int presentaron;
  final int primeraVez;
  final GradoCinta? gradoMasAvanzado;
  final int alumnosEnGradoMasAvanzado;

  const ResumenExamen({
    required this.presentaron,
    required this.primeraVez,
    required this.gradoMasAvanzado,
    required this.alumnosEnGradoMasAvanzado,
  });

  /// Texto listo para WhatsApp.
  String textoParaCompartir({required String academia, required String examen}) {
    final lineas = <String>[
      '$academia · $examen',
      'Presentaron examen: $presentaron ${presentaron == 1 ? 'alumno' : 'alumnos'}',
      'Su primer examen: $primeraVez',
      if (gradoMasAvanzado != null)
        'Grado más avanzado: ${gradoMasAvanzado!.nombre} '
            '($alumnosEnGradoMasAvanzado ${alumnosEnGradoMasAvanzado == 1 ? 'alumno' : 'alumnos'})',
    ];
    return lineas.join('\n');
  }
}
