import 'caja_tickets.dart';
import 'familia_alumnos.dart';

/// Lo que debe una familia, para dar seguimiento.
class AdeudoFamilia {
  final TutorFamilia tutor;
  final List<CargoCuenta> cargos;
  final int saldoCentavos;
  final int vencidoCentavos;

  /// Vencimiento más antiguo de lo que debe.
  final String desdeIso;

  const AdeudoFamilia({
    required this.tutor,
    required this.cargos,
    required this.saldoCentavos,
    required this.vencidoCentavos,
    required this.desdeIso,
  });

  bool get vencido => vencidoCentavos > 0;
}

/// Cierre del día con el efectivo contado. No se edita: si hubo un error se
/// cierra otra vez y quedan los dos.
class CierreCaja {
  final String id;
  final String academiaId;
  final String fechaDiaIso;
  final int fondoInicialCentavos;
  final int cobradoEfectivoCentavos;
  final int gastadoEfectivoCentavos;
  final int contadoCentavos;
  final int totalCobradoCentavos;
  final String nota;
  final String cerradoPor;
  final String cerradoEnIso;

  CierreCaja({
    required this.id,
    required this.academiaId,
    required this.fechaDiaIso,
    required this.fondoInicialCentavos,
    required this.cobradoEfectivoCentavos,
    required this.gastadoEfectivoCentavos,
    required this.contadoCentavos,
    required this.totalCobradoCentavos,
    this.nota = '',
    required this.cerradoPor,
    required this.cerradoEnIso,
  }) {
    if (fondoInicialCentavos < 0 || contadoCentavos < 0) {
      throw ArgumentError('El fondo y el efectivo contado no pueden ser negativos.');
    }
  }

  int get esperadoCentavos =>
      fondoInicialCentavos + cobradoEfectivoCentavos - gastadoEfectivoCentavos;

  /// Positivo si sobra, negativo si falta.
  int get diferenciaCentavos => contadoCentavos - esperadoCentavos;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'academiaId': academiaId,
        'fechaDiaIso': fechaDiaIso,
        'fondoInicialCentavos': fondoInicialCentavos,
        'cobradoEfectivoCentavos': cobradoEfectivoCentavos,
        'gastadoEfectivoCentavos': gastadoEfectivoCentavos,
        'contadoCentavos': contadoCentavos,
        'totalCobradoCentavos': totalCobradoCentavos,
        'nota': nota,
        'cerradoPor': cerradoPor,
        'cerradoEnIso': cerradoEnIso,
      };

  factory CierreCaja.fromJson(Map<String, dynamic> json) => CierreCaja(
        id: json['id'] as String,
        academiaId: json['academiaId'] as String,
        fechaDiaIso: json['fechaDiaIso'] as String,
        fondoInicialCentavos: json['fondoInicialCentavos'] as int,
        cobradoEfectivoCentavos: json['cobradoEfectivoCentavos'] as int,
        gastadoEfectivoCentavos: json['gastadoEfectivoCentavos'] as int,
        contadoCentavos: json['contadoCentavos'] as int,
        totalCobradoCentavos: json['totalCobradoCentavos'] as int,
        nota: (json['nota'] as String?) ?? '',
        cerradoPor: json['cerradoPor'] as String,
        cerradoEnIso: json['cerradoEnIso'] as String,
      );
}
