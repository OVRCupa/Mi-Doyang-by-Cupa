import 'familia_alumnos.dart';

/// Periodicidad del sueldo asignado a una persona del personal de la academia.
enum PeriodoSueldo {
  semanal,
  quincenal,
  mensual,
}

extension PeriodoSueldoEtiqueta on PeriodoSueldo {
  String get etiqueta {
    switch (this) {
      case PeriodoSueldo.semanal:
        return 'Semanal';
      case PeriodoSueldo.quincenal:
        return 'Quincenal';
      case PeriodoSueldo.mensual:
        return 'Mensual';
    }
  }
}

/// Puesto configurable por el jefe general (instructor, asistente, recepción, etc.).
class PuestoPersonal {
  final String id;
  final String academiaId;
  final String nombre;
  final bool activo;

  PuestoPersonal({
    required this.id,
    required this.academiaId,
    required this.nombre,
    this.activo = true,
  }) {
    if (nombre.trim().isEmpty) {
      throw ArgumentError('El nombre del puesto no puede estar vacío.');
    }
  }

  PuestoPersonal copyWith({
    String? nombre,
    bool? activo,
  }) {
    return PuestoPersonal(
      id: id,
      academiaId: academiaId,
      nombre: nombre ?? this.nombre,
      activo: activo ?? this.activo,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'academiaId': academiaId,
        'nombre': nombre,
        'activo': activo,
      };

  factory PuestoPersonal.fromJson(Map<String, dynamic> json) {
    return PuestoPersonal(
      id: json['id'] as String,
      academiaId: json['academiaId'] as String,
      nombre: json['nombre'] as String,
      activo: (json['activo'] as bool?) ?? true,
    );
  }
}

/// Persona del personal de la academia con su puesto y configuración de sueldo.
class PersonalAcademia {
  final String id;
  final String academiaId;
  final String nombre;
  final String puestoId;
  final int montoSueldoCentavos;
  final PeriodoSueldo periodoSueldo;
  final bool activo;

  PersonalAcademia({
    required this.id,
    required this.academiaId,
    required this.nombre,
    required this.puestoId,
    required this.montoSueldoCentavos,
    required this.periodoSueldo,
    this.activo = true,
  }) {
    if (nombre.trim().isEmpty) {
      throw ArgumentError('El nombre de la persona no puede estar vacío.');
    }
    if (montoSueldoCentavos < 0) {
      throw ArgumentError('El monto de sueldo no puede ser negativo.');
    }
  }

  PersonalAcademia copyWith({
    String? nombre,
    String? puestoId,
    int? montoSueldoCentavos,
    PeriodoSueldo? periodoSueldo,
    bool? activo,
  }) {
    return PersonalAcademia(
      id: id,
      academiaId: academiaId,
      nombre: nombre ?? this.nombre,
      puestoId: puestoId ?? this.puestoId,
      montoSueldoCentavos: montoSueldoCentavos ?? this.montoSueldoCentavos,
      periodoSueldo: periodoSueldo ?? this.periodoSueldo,
      activo: activo ?? this.activo,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'academiaId': academiaId,
        'nombre': nombre,
        'puestoId': puestoId,
        'montoSueldoCentavos': montoSueldoCentavos,
        'periodoSueldo': periodoSueldo.name,
        'activo': activo,
      };

  factory PersonalAcademia.fromJson(Map<String, dynamic> json) {
    return PersonalAcademia(
      id: json['id'] as String,
      academiaId: json['academiaId'] as String,
      nombre: json['nombre'] as String,
      puestoId: json['puestoId'] as String,
      montoSueldoCentavos: (json['montoSueldoCentavos'] as int?) ?? 0,
      periodoSueldo: PeriodoSueldo.values.byName(
        (json['periodoSueldo'] as String?) ?? 'semanal',
      ),
      activo: (json['activo'] as bool?) ?? true,
    );
  }
}

/// Registro histórico de un pago de sueldo realizado a un integrante del personal.
class PagoSueldo {
  final String id;
  final String academiaId;
  final String personalId;
  final String nombrePersonalSnapshot;
  final String puestoSnapshot;
  final int montoCentavos;
  final PeriodoSueldo periodoSueldo;
  final String fechaIso;
  final String notas;
  final String registradoPorUsuarioId;

  PagoSueldo({
    required this.id,
    required this.academiaId,
    required this.personalId,
    required this.nombrePersonalSnapshot,
    required this.puestoSnapshot,
    required this.montoCentavos,
    required this.periodoSueldo,
    required this.fechaIso,
    this.notas = '',
    required this.registradoPorUsuarioId,
  }) {
    if (montoCentavos <= 0) {
      throw ArgumentError('El monto del pago de sueldo debe ser mayor a cero.');
    }
    if (fechaIso.trim().isEmpty) {
      throw ArgumentError('La fecha del pago de sueldo es obligatoria.');
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'academiaId': academiaId,
        'personalId': personalId,
        'nombrePersonalSnapshot': nombrePersonalSnapshot,
        'puestoSnapshot': puestoSnapshot,
        'montoCentavos': montoCentavos,
        'periodoSueldo': periodoSueldo.name,
        'fechaIso': fechaIso,
        'notas': notas,
        'registradoPorUsuarioId': registradoPorUsuarioId,
      };

  factory PagoSueldo.fromJson(Map<String, dynamic> json) {
    return PagoSueldo(
      id: json['id'] as String,
      academiaId: json['academiaId'] as String,
      personalId: json['personalId'] as String,
      nombrePersonalSnapshot:
          (json['nombrePersonalSnapshot'] as String?) ?? '',
      puestoSnapshot: (json['puestoSnapshot'] as String?) ?? '',
      montoCentavos: json['montoCentavos'] as int,
      periodoSueldo: PeriodoSueldo.values.byName(
        (json['periodoSueldo'] as String?) ?? 'semanal',
      ),
      fechaIso: json['fechaIso'] as String,
      notas: (json['notas'] as String?) ?? '',
      registradoPorUsuarioId:
          (json['registradoPorUsuarioId'] as String?) ?? 'dueno-1',
    );
  }
}

/// Verifica que solo el jefe general (dueño) pueda consultar o modificar la nómina.
void exigirPermisoNominaDueno(RolUsuario rolActor) {
  if (rolActor != RolUsuario.dueno) {
    throw StateError(
      'Acceso denegado: solo el jefe general puede ver o administrar la nómina.',
    );
  }
}
