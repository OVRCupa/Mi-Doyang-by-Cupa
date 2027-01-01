import 'familia_alumnos.dart';

/// Categorías oficiales de eventos en el calendario de la academia.
enum TipoEventoCalendario {
  claseEspecial('clase_especial', 'Clase especial', 0xFF1F4FD1),
  examen('examen', 'Examen', 0xFF031D38),
  torneo('torneo', 'Torneo', 0xFF8A5300),
  convivio('convivio', 'Convivio', 0xFF146C43),
  sinClases('sin_clases', 'Sin clases', 0xFFB20602),

  /// Mensaje a las familias: su fecha de fin es hasta cuándo se muestra.
  aviso('aviso', 'Aviso', 0xFF5B3A8C),
  otro('otro', 'Otro', 0xFF4A5260);

  const TipoEventoCalendario(this.clave, this.etiqueta, this.colorArgb);
  final String clave;
  final String etiqueta;
  final int colorArgb;
}

/// Destinatarios de un evento del calendario.
enum DestinoEventoCalendario {
  general,
  grupos,
  alumnos,
}

/// Evento agendado en el calendario de la academia.
class EventoCalendario {
  final String id;
  final String academiaId;
  final String titulo;
  final TipoEventoCalendario tipo;
  final String fechaInicioIso;
  final String fechaFinIso;
  final bool todoElDia;
  final String? horaInicioOpcional;
  final String? horaFinOpcional;
  final String? lugarOpcional;
  final String? descripcionOpcional;
  final DestinoEventoCalendario destino;
  final List<String> gruposIds;
  final List<String> alumnosIds;
  final bool avisarFamilias;
  final String creadoPorUsuarioId;
  final String creadoPorNombre;
  final String creadoEnIso;

  EventoCalendario({
    required this.id,
    required this.academiaId,
    required this.titulo,
    required this.tipo,
    required this.fechaInicioIso,
    String? fechaFinIso,
    this.todoElDia = false,
    this.horaInicioOpcional,
    this.horaFinOpcional,
    this.lugarOpcional,
    this.descripcionOpcional,
    required this.destino,
    List<String>? gruposIds,
    List<String>? alumnosIds,
    this.avisarFamilias = true,
    required this.creadoPorUsuarioId,
    required this.creadoPorNombre,
    required this.creadoEnIso,
  })  : fechaFinIso = fechaFinIso ?? fechaInicioIso,
        gruposIds = List<String>.unmodifiable(gruposIds ?? const <String>[]),
        alumnosIds = List<String>.unmodifiable(alumnosIds ?? const <String>[]) {
    if (titulo.trim().isEmpty) {
      throw ArgumentError('El título del evento es obligatorio.');
    }
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(fechaInicioIso) ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(this.fechaFinIso)) {
      throw ArgumentError('La fecha del evento debe tener formato YYYY-MM-DD.');
    }
    if (this.fechaFinIso.compareTo(fechaInicioIso) < 0) {
      throw ArgumentError(
        'La fecha de fin no puede ser anterior a la fecha de inicio.',
      );
    }
    if (!todoElDia) {
      final hi = horaInicioOpcional?.trim() ?? '';
      final hf = horaFinOpcional?.trim() ?? '';
      if (hi.isEmpty || hf.isEmpty) {
        throw ArgumentError('Debes indicar hora de inicio y hora de fin.');
      }
      if (this.fechaFinIso == fechaInicioIso && hf.compareTo(hi) <= 0) {
        throw ArgumentError(
          'La hora de fin debe ser posterior a la hora de inicio.',
        );
      }
    }
  }

  bool get esAviso => tipo == TipoEventoCalendario.aviso;

  /// Indica si el evento ocurre en la fecha ISO dada (`YYYY-MM-DD`).
  bool ocurreEnDia(String fechaIso) {
    // Un aviso dura días a la vista, pero en el calendario va solo el que salió.
    if (esAviso) return fechaIso == fechaInicioIso;
    return fechaIso.compareTo(fechaInicioIso) >= 0 &&
        fechaIso.compareTo(fechaFinIso) <= 0;
  }

  /// Texto listo para copiar y pegar en el grupo de WhatsApp de la academia.
  String textoAvisoWhatsapp() {
    if (esAviso) {
      return <String>['*$titulo*', ?descripcionOpcional].join('\n');
    }
    final buf = StringBuffer()
      ..writeln('*${tipo.etiqueta}: $titulo*')
      ..writeln(
        fechaInicioIso == fechaFinIso
            ? 'Fecha: $fechaInicioIso'
            : 'Fecha: Del $fechaInicioIso al $fechaFinIso',
      )
      ..writeln(
        todoElDia
            ? 'Horario: Todo el día'
            : 'Horario: ${horaInicioOpcional ?? ''} a ${horaFinOpcional ?? ''}',
      );
    if (lugarOpcional != null && lugarOpcional!.trim().isNotEmpty) {
      buf.writeln('Lugar: ${lugarOpcional!.trim()}');
    }
    if (descripcionOpcional != null && descripcionOpcional!.trim().isNotEmpty) {
      buf.writeln(descripcionOpcional!.trim());
    }
    return buf.toString().trim();
  }

  /// Genera un archivo iCalendar (`.ics`) compatible con Android y Safari/iOS.
  String generarIcs({String nombreAcademia = 'Mi Doyang'}) {
    final iniCompact = fechaInicioIso.replaceAll('-', '');
    final finDate = DateTime.parse(fechaFinIso).add(const Duration(days: 1));
    final finCompactAllDay =
        '${finDate.year.toString().padLeft(4, '0')}${finDate.month.toString().padLeft(2, '0')}${finDate.day.toString().padLeft(2, '0')}';

    String dtStart;
    String dtEnd;
    if (todoElDia) {
      dtStart = 'DTSTART;VALUE=DATE:$iniCompact';
      dtEnd = 'DTEND;VALUE=DATE:$finCompactAllDay';
    } else {
      final hi = (horaInicioOpcional ?? '09:00').replaceAll(':', '');
      final hf = (horaFinOpcional ?? '10:00').replaceAll(':', '');
      final finCompact = fechaFinIso.replaceAll('-', '');
      dtStart = 'DTSTART:${iniCompact}T${hi.padRight(4, '0')}00';
      dtEnd = 'DTEND:${finCompact}T${hf.padRight(4, '0')}00';
    }

    final desc = (descripcionOpcional ?? '').replaceAll('\n', '\\n');
    final loc = lugarOpcional ?? nombreAcademia;
    return [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Mi Doyang by Cupa//Calendario//ES',
      'BEGIN:VEVENT',
      'UID:$id@midoyang.cupa',
      dtStart,
      dtEnd,
      'SUMMARY:${tipo.etiqueta}: $titulo',
      'LOCATION:$loc',
      if (desc.isNotEmpty) 'DESCRIPTION:$desc',
      'END:VEVENT',
      'END:VCALENDAR',
    ].join('\r\n');
  }

  EventoCalendario copyWith({
    String? titulo,
    TipoEventoCalendario? tipo,
    String? fechaInicioIso,
    String? fechaFinIso,
    bool? todoElDia,
    String? horaInicioOpcional,
    String? horaFinOpcional,
    String? lugarOpcional,
    String? descripcionOpcional,
    DestinoEventoCalendario? destino,
    List<String>? gruposIds,
    List<String>? alumnosIds,
    bool? avisarFamilias,
  }) {
    return EventoCalendario(
      id: id,
      academiaId: academiaId,
      titulo: titulo ?? this.titulo,
      tipo: tipo ?? this.tipo,
      fechaInicioIso: fechaInicioIso ?? this.fechaInicioIso,
      fechaFinIso: fechaFinIso ?? this.fechaFinIso,
      todoElDia: todoElDia ?? this.todoElDia,
      horaInicioOpcional: horaInicioOpcional ?? this.horaInicioOpcional,
      horaFinOpcional: horaFinOpcional ?? this.horaFinOpcional,
      lugarOpcional: lugarOpcional ?? this.lugarOpcional,
      descripcionOpcional: descripcionOpcional ?? this.descripcionOpcional,
      destino: destino ?? this.destino,
      gruposIds: gruposIds ?? this.gruposIds,
      alumnosIds: alumnosIds ?? this.alumnosIds,
      avisarFamilias: avisarFamilias ?? this.avisarFamilias,
      creadoPorUsuarioId: creadoPorUsuarioId,
      creadoPorNombre: creadoPorNombre,
      creadoEnIso: creadoEnIso,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'academiaId': academiaId,
        'titulo': titulo,
        'tipo': tipo.name,
        'fechaInicioIso': fechaInicioIso,
        'fechaFinIso': fechaFinIso,
        'todoElDia': todoElDia,
        'horaInicioOpcional': horaInicioOpcional,
        'horaFinOpcional': horaFinOpcional,
        'lugarOpcional': lugarOpcional,
        'descripcionOpcional': descripcionOpcional,
        'destino': destino.name,
        'gruposIds': gruposIds,
        'alumnosIds': alumnosIds,
        'avisarFamilias': avisarFamilias,
        'creadoPorUsuarioId': creadoPorUsuarioId,
        'creadoPorNombre': creadoPorNombre,
        'creadoEnIso': creadoEnIso,
      };

  factory EventoCalendario.fromJson(Map<String, dynamic> json) {
    final tipoRaw = json['tipo'] as String?;
    final destinoRaw = json['destino'] as String?;
    return EventoCalendario(
      id: json['id'] as String,
      academiaId: json['academiaId'] as String,
      titulo: json['titulo'] as String,
      tipo: TipoEventoCalendario.values.firstWhere(
        (t) => t.name == tipoRaw,
        orElse: () => TipoEventoCalendario.otro,
      ),
      fechaInicioIso: json['fechaInicioIso'] as String,
      fechaFinIso: json['fechaFinIso'] as String?,
      todoElDia: (json['todoElDia'] as bool?) ?? false,
      horaInicioOpcional: json['horaInicioOpcional'] as String?,
      horaFinOpcional: json['horaFinOpcional'] as String?,
      lugarOpcional: json['lugarOpcional'] as String?,
      descripcionOpcional: json['descripcionOpcional'] as String?,
      destino: DestinoEventoCalendario.values.firstWhere(
        (d) => d.name == destinoRaw,
        orElse: () => DestinoEventoCalendario.general,
      ),
      gruposIds: (json['gruposIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      alumnosIds: (json['alumnosIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      avisarFamilias: (json['avisarFamilias'] as bool?) ?? true,
      creadoPorUsuarioId:
          (json['creadoPorUsuarioId'] as String?) ?? 'dueno-1',
      creadoPorNombre: (json['creadoPorNombre'] as String?) ?? 'Dirección',
      creadoEnIso: (json['creadoEnIso'] as String?) ?? json['fechaInicioIso'] as String,
    );
  }
}

/// Verifica si [rolActor] puede editar o eliminar [evento].
bool puedeModificarEventoCalendario({
  required EventoCalendario evento,
  required RolUsuario rolActor,
  required String actorUsuarioId,
}) {
  if (rolActor == RolUsuario.dueno) return true;
  if (rolActor == RolUsuario.recepcion && evento.esAviso) return true;
  if (rolActor == RolUsuario.instructor &&
      evento.creadoPorUsuarioId == actorUsuarioId) {
    return true;
  }
  return false;
}
