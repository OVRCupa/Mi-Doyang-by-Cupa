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
  final String? mesIsoOpcional;
  final int? indiceCasillaOpcional;
  final String? marcadoPorNombreOpcional;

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
    this.mesIsoOpcional,
    this.indiceCasillaOpcional,
    this.marcadoPorNombreOpcional,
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
        if (mesIsoOpcional != null) 'mesIsoOpcional': mesIsoOpcional,
        if (indiceCasillaOpcional != null)
          'indiceCasillaOpcional': indiceCasillaOpcional,
        if (marcadoPorNombreOpcional != null)
          'marcadoPorNombreOpcional': marcadoPorNombreOpcional,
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
      mesIsoOpcional: json['mesIsoOpcional'] as String?,
      indiceCasillaOpcional: json['indiceCasillaOpcional'] as int?,
      marcadoPorNombreOpcional: json['marcadoPorNombreOpcional'] as String?,
    );
  }
}

/// Calcula las fechas de pago esperadas en un mes calendario (`YYYY-MM-DD`):
/// - `mensual`: 1 fecha (último día del mes)
/// - `quincenal`: 2 fechas (día 15 y último día del mes)
/// - `semanal`: cada viernes del mes (4 o 5 semanas)
List<String> fechasDePagoDelMes(int anio, int mes, PeriodoSueldo periodo) {
  final ultimoDia = DateTime(anio, mes + 1, 0).day;
  String fmt(int dia) =>
      '${anio.toString().padLeft(4, '0')}-${mes.toString().padLeft(2, '0')}-${dia.toString().padLeft(2, '0')}';

  switch (periodo) {
    case PeriodoSueldo.mensual:
      return <String>[fmt(ultimoDia)];
    case PeriodoSueldo.quincenal:
      return <String>[fmt(15), fmt(ultimoDia)];
    case PeriodoSueldo.semanal:
      final viernes = <String>[];
      for (var d = 1; d <= ultimoDia; d++) {
        if (DateTime(anio, mes, d).weekday == DateTime.friday) {
          viernes.add(fmt(d));
        }
      }
      return viernes;
  }
}

/// Casilla individual de pago esperado en el mes para un integrante del personal.
class CasillaPagoMes {
  final int indice;
  final String fechaIso;
  final PagoSueldo? pagoExistente;

  const CasillaPagoMes({
    required this.indice,
    required this.fechaIso,
    this.pagoExistente,
  });

  bool get entregado => pagoExistente != null;
}

/// Resumen mensual de entregas de sueldo para un integrante del personal.
class ResumenPagosMesPersonal {
  final String mesIso;
  final List<CasillaPagoMes> casillas;

  const ResumenPagosMesPersonal({
    required this.mesIso,
    required this.casillas,
  });

  int get totalEsperados => casillas.length;
  int get entregados => casillas.where((c) => c.entregado).length;
}

/// Verifica que solo el jefe general (dueño) pueda consultar o modificar la nómina.
void exigirPermisoNominaDueno(RolUsuario rolActor) {
  if (rolActor != RolUsuario.dueno) {
    throw StateError(
      'Acceso denegado: solo el jefe general puede ver o administrar la nómina.',
    );
  }
}
