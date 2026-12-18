import 'familia_alumnos.dart';

/// Nivel técnico de un grupo de clase.
enum NivelGrupo {
  principiante,
  basico,
  intermedio,
  avanzado,
}

extension NivelGrupoEtiqueta on NivelGrupo {
  String get etiqueta {
    switch (this) {
      case NivelGrupo.principiante:
        return 'Principiante';
      case NivelGrupo.basico:
        return 'Básico';
      case NivelGrupo.intermedio:
        return 'Intermedio';
      case NivelGrupo.avanzado:
        return 'Avanzado';
    }
  }
}

/// Días de la semana (1 = Lunes .. 7 = Domingo).
String nombreDiaSemana(int dia) {
  switch (dia) {
    case DateTime.monday:
      return 'Lunes';
    case DateTime.tuesday:
      return 'Martes';
    case DateTime.wednesday:
      return 'Miércoles';
    case DateTime.thursday:
      return 'Jueves';
    case DateTime.friday:
      return 'Viernes';
    case DateTime.saturday:
      return 'Sábado';
    case DateTime.sunday:
      return 'Domingo';
    default:
      return 'Día $dia';
  }
}

String nombreCortoDiaSemana(int dia) {
  switch (dia) {
    case DateTime.monday:
      return 'Lun';
    case DateTime.tuesday:
      return 'Mar';
    case DateTime.wednesday:
      return 'Mié';
    case DateTime.thursday:
      return 'Jue';
    case DateTime.friday:
      return 'Vie';
    case DateTime.saturday:
      return 'Sáb';
    case DateTime.sunday:
      return 'Dom';
    default:
      return 'D$dia';
  }
}

String inicialDiaSemana(int dia) {
  switch (dia) {
    case DateTime.monday:
      return 'L';
    case DateTime.tuesday:
      return 'M';
    case DateTime.wednesday:
      return 'M';
    case DateTime.thursday:
      return 'J';
    case DateTime.friday:
      return 'V';
    case DateTime.saturday:
      return 'S';
    case DateTime.sunday:
      return 'D';
    default:
      return '?';
  }
}

/// Convierte un texto de hora ("16:30", "4:30 PM", "04:30 pm") a minutos desde medianoche.
int? parsearMinutosHora(String raw) {
  final limpio = raw.trim().toUpperCase();
  final match = RegExp(r'^(\d{1,2}):(\d{2})(?:\s*(AM|PM))?$').firstMatch(limpio);
  if (match == null) return null;
  var h = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  final ampm = match.group(3);
  if (ampm == 'PM' && h < 12) h += 12;
  if (ampm == 'AM' && h == 12) h = 0;
  if (h < 0 || h > 23 || m < 0 || m > 59) return null;
  return h * 60 + m;
}

/// Formatea minutos desde medianoche a formato legible 12h ("4:30 PM").
String formatearMinutos12h(int minutos) {
  final h24 = (minutos ~/ 60) % 24;
  final m = minutos % 60;
  final sufijo = h24 >= 12 ? 'PM' : 'AM';
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  return '$h12:${m.toString().padLeft(2, '0')} $sufijo';
}

/// Formatea un rango de horas de manera compacta ("4:30 a 5:30 PM" si comparten AM/PM).
String formatearRangoHorario(String inicio, String fin) {
  final mIni = parsearMinutosHora(inicio);
  final mFin = parsearMinutosHora(fin);
  if (mIni == null || mFin == null) {
    return '${inicio.trim()} a ${fin.trim()}';
  }
  final fIni = formatearMinutos12h(mIni);
  final fFin = formatearMinutos12h(mFin);
  final ampmIni = fIni.endsWith('PM') ? 'PM' : 'AM';
  final ampmFin = fFin.endsWith('PM') ? 'PM' : 'AM';
  if (ampmIni == ampmFin) {
    final sinSufijoIni = fIni.substring(0, fIni.length - 3);
    return '$sinSufijoIni a $fFin';
  }
  return '$fIni a $fFin';
}

/// Parsea una cadena descriptiva de días ("Lun, Mié y Vie") a lista de días 1..7.
List<int> parsearDiasSemanaTexto(String texto) {
  final t = texto
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');
  final resultado = <int>[];
  if (t.contains('lun')) resultado.add(DateTime.monday);
  if (t.contains('mar')) resultado.add(DateTime.tuesday);
  if (t.contains('mie')) resultado.add(DateTime.wednesday);
  if (t.contains('jue')) resultado.add(DateTime.thursday);
  if (t.contains('vie')) resultado.add(DateTime.friday);
  if (t.contains('sab')) resultado.add(DateTime.saturday);
  if (t.contains('dom')) resultado.add(DateTime.sunday);
  return resultado;
}

String unirDiasLegible(List<int> diasOrdenados) {
  final unicos = diasOrdenados.toSet().toList()..sort();
  if (unicos.isEmpty) return '';
  final nombres = unicos.map(nombreCortoDiaSemana).toList();
  if (nombres.length == 1) return nombres.first;
  if (nombres.length == 2) return '${nombres[0]} y ${nombres[1]}';
  return '${nombres.sublist(0, nombres.length - 1).join(', ')} y ${nombres.last}';
}

/// Horario específico de un día de entrenamiento para un grupo.
class HorarioDiaGrupo {
  final int diaSemana;
  final String horaInicio;
  final String horaFin;

  const HorarioDiaGrupo({
    required this.diaSemana,
    required this.horaInicio,
    required this.horaFin,
  });

  String get rangoLegible => formatearRangoHorario(horaInicio, horaFin);

  bool coincideHorario(HorarioDiaGrupo otro) {
    final aIni = parsearMinutosHora(horaInicio);
    final aFin = parsearMinutosHora(horaFin);
    final bIni = parsearMinutosHora(otro.horaInicio);
    final bFin = parsearMinutosHora(otro.horaFin);
    if (aIni != null && aFin != null && bIni != null && bFin != null) {
      return aIni == bIni && aFin == bFin;
    }
    return horaInicio.trim().toLowerCase() ==
            otro.horaInicio.trim().toLowerCase() &&
        horaFin.trim().toLowerCase() == otro.horaFin.trim().toLowerCase();
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'diaSemana': diaSemana,
        'horaInicio': horaInicio,
        'horaFin': horaFin,
      };

  factory HorarioDiaGrupo.fromJson(Map<String, dynamic> json) {
    return HorarioDiaGrupo(
      diaSemana: json['diaSemana'] as int,
      horaInicio: json['horaInicio'] as String,
      horaFin: json['horaFin'] as String,
    );
  }
}

/// Grupo u horario de clase de la academia, asignado a uno o más instructores
/// y con alumnos inscritos.
class GrupoAcademia {
  final String id;
  final String academiaId;
  final String nombre;
  final NivelGrupo nivel;
  final SexoRama? ramaOpcional;
  final String diasTexto;
  final String horaInicio;
  final String horaFin;
  final Map<int, HorarioDiaGrupo> horarioPorDia;
  final String instructorId;
  final List<String> instructoresIds;
  final List<String> alumnosIds;
  final bool activo;

  GrupoAcademia._construir({
    required this.id,
    required this.academiaId,
    required this.nombre,
    required this.nivel,
    required this.ramaOpcional,
    required this.diasTexto,
    required this.horaInicio,
    required this.horaFin,
    required Map<int, HorarioDiaGrupo> horarioPorDia,
    required this.instructorId,
    required List<String> instructoresIds,
    required List<String> alumnosIds,
    required this.activo,
  })  : horarioPorDia = Map<int, HorarioDiaGrupo>.unmodifiable(horarioPorDia),
        instructoresIds = List<String>.unmodifiable(instructoresIds),
        alumnosIds = List<String>.unmodifiable(alumnosIds) {
    if (nombre.trim().isEmpty) {
      throw ArgumentError('El nombre del grupo no puede estar vacío.');
    }
    if (diasTexto.trim().isEmpty && this.horarioPorDia.isEmpty) {
      throw ArgumentError('Los días del grupo son obligatorios.');
    }
    if ((horaInicio.trim().isEmpty || horaFin.trim().isEmpty) &&
        this.horarioPorDia.isEmpty) {
      throw ArgumentError('La hora de inicio y fin son obligatorias.');
    }
    if (instructorId.trim().isEmpty && this.instructoresIds.isEmpty) {
      throw ArgumentError('Debe asignar al menos un instructor a cargo.');
    }
  }

  factory GrupoAcademia({
    required String id,
    required String academiaId,
    required String nombre,
    NivelGrupo nivel = NivelGrupo.principiante,
    SexoRama? ramaOpcional,
    String diasTexto = '',
    String horaInicio = '',
    String horaFin = '',
    Map<int, HorarioDiaGrupo>? horarioPorDia,
    required String instructorId,
    List<String>? instructoresIds,
    List<String>? alumnosIds,
    bool activo = true,
  }) {
    final mapaHorarios = <int, HorarioDiaGrupo>{};
    if (horarioPorDia != null && horarioPorDia.isNotEmpty) {
      final claves = horarioPorDia.keys.toList()..sort();
      for (final d in claves) {
        mapaHorarios[d] = horarioPorDia[d]!;
      }
    } else if (diasTexto.trim().isNotEmpty &&
        horaInicio.trim().isNotEmpty &&
        horaFin.trim().isNotEmpty) {
      final dias = parsearDiasSemanaTexto(diasTexto);
      for (final d in dias) {
        mapaHorarios[d] = HorarioDiaGrupo(
          diaSemana: d,
          horaInicio: horaInicio,
          horaFin: horaFin,
        );
      }
    }

    final diasFinal = diasTexto.trim().isNotEmpty
        ? diasTexto
        : unirDiasLegible(mapaHorarios.keys.toList());
    final horaIniFinal = horaInicio.trim().isNotEmpty
        ? horaInicio
        : (mapaHorarios.isNotEmpty ? mapaHorarios.values.first.horaInicio : '');
    final horaFinFinal = horaFin.trim().isNotEmpty
        ? horaFin
        : (mapaHorarios.isNotEmpty ? mapaHorarios.values.first.horaFin : '');

    final listaInstr = (instructoresIds == null || instructoresIds.isEmpty)
        ? <String>[instructorId]
        : instructoresIds;

    return GrupoAcademia._construir(
      id: id,
      academiaId: academiaId,
      nombre: nombre,
      nivel: nivel,
      ramaOpcional: ramaOpcional,
      diasTexto: diasFinal,
      horaInicio: horaIniFinal,
      horaFin: horaFinFinal,
      horarioPorDia: mapaHorarios,
      instructorId: instructorId,
      instructoresIds: listaInstr,
      alumnosIds: alumnosIds ?? const <String>[],
      activo: activo,
    );
  }

  bool tieneInstructor(String id) {
    final limpio = id.trim();
    return instructorId == limpio || instructoresIds.contains(limpio);
  }

  bool entrenaElDia(int diaSemana) => horarioPorDia.containsKey(diaSemana);

  HorarioDiaGrupo? horarioDelDia(int diaSemana) => horarioPorDia[diaSemana];

  bool coincideCon(GrupoAcademia otro, int diaSemana) {
    final a = horarioPorDia[diaSemana];
    final b = otro.horarioPorDia[diaSemana];
    if (a == null || b == null) return false;
    return a.coincideHorario(b);
  }

  /// Agrupa los días que comparten la misma hora de inicio y fin:
  /// ej. `["Lun, Mié y Vie · 4:30 a 5:30 PM"]` o `["Mar y Jue · 5:00 a 6:00 PM", "Vie · 4:30 a 5:30 PM"]`.
  List<String> resumenHorariosAgrupados() {
    if (horarioPorDia.isEmpty) {
      if (diasTexto.trim().isEmpty) return const <String>[];
      return <String>['$diasTexto · ${formatearRangoHorario(horaInicio, horaFin)}'];
    }
    final grupos = <String, List<int>>{};
    final ordenClaves = <String>[];
    final diasOrdenados = horarioPorDia.keys.toList()..sort();
    for (final d in diasOrdenados) {
      final h = horarioPorDia[d]!;
      final clave = h.rangoLegible;
      if (!grupos.containsKey(clave)) {
        grupos[clave] = <int>[];
        ordenClaves.add(clave);
      }
      grupos[clave]!.add(d);
    }
    return <String>[
      for (final clave in ordenClaves)
        '${unirDiasLegible(grupos[clave]!)} · $clave',
    ];
  }

  GrupoAcademia copyWith({
    String? nombre,
    NivelGrupo? nivel,
    SexoRama? ramaOpcional,
    bool limpiarRama = false,
    String? diasTexto,
    String? horaInicio,
    String? horaFin,
    Map<int, HorarioDiaGrupo>? horarioPorDia,
    String? instructorId,
    List<String>? instructoresIds,
    List<String>? alumnosIds,
    bool? activo,
  }) {
    final nuevaListaInstructores = instructoresIds ?? this.instructoresIds;
    final principal = instructorId ??
        (nuevaListaInstructores.isNotEmpty
            ? nuevaListaInstructores.first
            : this.instructorId);
    final nuevoHorario = horarioPorDia ?? this.horarioPorDia;
    return GrupoAcademia(
      id: id,
      academiaId: academiaId,
      nombre: nombre ?? this.nombre,
      nivel: nivel ?? this.nivel,
      ramaOpcional: limpiarRama ? null : (ramaOpcional ?? this.ramaOpcional),
      diasTexto: horarioPorDia != null
          ? unirDiasLegible(nuevoHorario.keys.toList())
          : (diasTexto ?? this.diasTexto),
      horaInicio: horarioPorDia != null && nuevoHorario.isNotEmpty
          ? nuevoHorario.values.first.horaInicio
          : (horaInicio ?? this.horaInicio),
      horaFin: horarioPorDia != null && nuevoHorario.isNotEmpty
          ? nuevoHorario.values.first.horaFin
          : (horaFin ?? this.horaFin),
      horarioPorDia: nuevoHorario,
      instructorId: principal,
      instructoresIds: nuevaListaInstructores,
      alumnosIds: alumnosIds ?? this.alumnosIds,
      activo: activo ?? this.activo,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'academiaId': academiaId,
        'nombre': nombre,
        'nivel': nivel.name,
        'ramaOpcional': ramaOpcional?.name,
        'diasTexto': diasTexto,
        'horaInicio': horaInicio,
        'horaFin': horaFin,
        'horarioPorDia': <String, dynamic>{
          for (final entry in horarioPorDia.entries)
            entry.key.toString(): entry.value.toJson(),
        },
        'instructorId': instructorId,
        'instructoresIds': instructoresIds,
        'alumnosIds': alumnosIds,
        'activo': activo,
      };

  factory GrupoAcademia.fromJson(Map<String, dynamic> json) {
    final ramaRaw = json['ramaOpcional'] as String?;
    final nivelRaw = json['nivel'] as String?;
    final instrList = (json['instructoresIds'] as List<dynamic>?)
            ?.map((e) => e as String)
            .where((e) => e.trim().isNotEmpty)
            .toList() ??
        const <String>[];
    final instrSingle = (json['instructorId'] as String?) ??
        (instrList.isNotEmpty ? instrList.first : '');
    final rawHorario = json['horarioPorDia'] as Map<String, dynamic>?;
    final horario = <int, HorarioDiaGrupo>{};
    if (rawHorario != null) {
      for (final entry in rawHorario.entries) {
        final dia = int.tryParse(entry.key);
        if (dia != null && entry.value is Map) {
          horario[dia] = HorarioDiaGrupo.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }
    return GrupoAcademia(
      id: json['id'] as String,
      academiaId: json['academiaId'] as String,
      nombre: json['nombre'] as String,
      nivel: nivelRaw == null
          ? NivelGrupo.principiante
          : NivelGrupo.values.firstWhere(
              (n) => n.name == nivelRaw,
              orElse: () => NivelGrupo.principiante,
            ),
      ramaOpcional: ramaRaw == null ? null : SexoRama.values.byName(ramaRaw),
      diasTexto: (json['diasTexto'] as String?) ?? '',
      horaInicio: (json['horaInicio'] as String?) ?? '',
      horaFin: (json['horaFin'] as String?) ?? '',
      horarioPorDia: horario.isNotEmpty ? horario : null,
      instructorId: instrSingle,
      instructoresIds: instrList.isNotEmpty ? instrList : <String>[instrSingle],
      alumnosIds: (json['alumnosIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      activo: (json['activo'] as bool?) ?? true,
    );
  }
}
