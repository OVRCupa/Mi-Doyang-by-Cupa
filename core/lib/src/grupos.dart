import 'familia_alumnos.dart';

/// Grupo u horario de clase de la academia, asignado a un instructor y con
/// alumnos inscritos.
class GrupoAcademia {
  final String id;
  final String academiaId;
  final String nombre;
  final SexoRama? ramaOpcional;
  final String diasTexto;
  final String horaInicio;
  final String horaFin;
  final String instructorId;
  final List<String> alumnosIds;
  final bool activo;

  GrupoAcademia({
    required this.id,
    required this.academiaId,
    required this.nombre,
    this.ramaOpcional,
    required this.diasTexto,
    required this.horaInicio,
    required this.horaFin,
    required this.instructorId,
    List<String>? alumnosIds,
    this.activo = true,
  }) : alumnosIds = List<String>.unmodifiable(alumnosIds ?? const <String>[]) {
    if (nombre.trim().isEmpty) {
      throw ArgumentError('El nombre del grupo no puede estar vacío.');
    }
    if (diasTexto.trim().isEmpty) {
      throw ArgumentError('Los días del grupo son obligatorios.');
    }
    if (horaInicio.trim().isEmpty || horaFin.trim().isEmpty) {
      throw ArgumentError('La hora de inicio y fin son obligatorias.');
    }
    if (instructorId.trim().isEmpty) {
      throw ArgumentError('Debe asignar un instructor a cargo.');
    }
  }

  GrupoAcademia copyWith({
    String? nombre,
    SexoRama? ramaOpcional,
    bool limpiarRama = false,
    String? diasTexto,
    String? horaInicio,
    String? horaFin,
    String? instructorId,
    List<String>? alumnosIds,
    bool? activo,
  }) {
    return GrupoAcademia(
      id: id,
      academiaId: academiaId,
      nombre: nombre ?? this.nombre,
      ramaOpcional: limpiarRama ? null : (ramaOpcional ?? this.ramaOpcional),
      diasTexto: diasTexto ?? this.diasTexto,
      horaInicio: horaInicio ?? this.horaInicio,
      horaFin: horaFin ?? this.horaFin,
      instructorId: instructorId ?? this.instructorId,
      alumnosIds: alumnosIds ?? this.alumnosIds,
      activo: activo ?? this.activo,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'academiaId': academiaId,
        'nombre': nombre,
        'ramaOpcional': ramaOpcional?.name,
        'diasTexto': diasTexto,
        'horaInicio': horaInicio,
        'horaFin': horaFin,
        'instructorId': instructorId,
        'alumnosIds': alumnosIds,
        'activo': activo,
      };

  factory GrupoAcademia.fromJson(Map<String, dynamic> json) {
    final ramaRaw = json['ramaOpcional'] as String?;
    return GrupoAcademia(
      id: json['id'] as String,
      academiaId: json['academiaId'] as String,
      nombre: json['nombre'] as String,
      ramaOpcional: ramaRaw == null ? null : SexoRama.values.byName(ramaRaw),
      diasTexto: json['diasTexto'] as String,
      horaInicio: json['horaInicio'] as String,
      horaFin: json['horaFin'] as String,
      instructorId: json['instructorId'] as String,
      alumnosIds: (json['alumnosIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      activo: (json['activo'] as bool?) ?? true,
    );
  }
}
