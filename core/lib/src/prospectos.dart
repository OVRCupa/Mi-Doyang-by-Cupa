import 'caja_tickets.dart' show validarSinDatosTarjeta;

/// En qué va alguien que preguntó por clases.
enum EstadoProspecto {
  nuevo('Por contactar'),
  citado('Con clase muestra'),
  asistio('Vino a la clase'),
  inscrito('Se inscribió'),
  descartado('No se inscribió');

  final String etiqueta;
  const EstadoProspecto(this.etiqueta);

  bool get cerrado => this == inscrito || this == descartado;
}

/// Por dónde se enteró de la academia.
enum OrigenProspecto {
  recomendacion('Recomendación'),
  redes('Redes sociales'),
  pasoPorAqui('Pasó por aquí'),
  evento('Evento o exhibición'),
  otro('Otro');

  final String etiqueta;
  const OrigenProspecto(this.etiqueta);
}

/// Alguien que preguntó por clases y todavía no es alumno.
///
/// Solo lo necesario para llamarle y darle su clase muestra. Al cerrarlo se
/// borran nombre, teléfono y notas: quedan las fechas y el origen para contar
/// cuántos se inscriben.
class Prospecto {
  final String id;
  final String creadoEnIso;

  /// El adulto con quien se habla.
  final String nombreContacto;
  final String whatsapp;

  /// Quien tomaría la clase; vacío si es el mismo contacto.
  final String nombreInteresado;
  final int? edadOpcional;
  final OrigenProspecto origen;
  final EstadoProspecto estado;
  final String? fechaClaseIsoOpcional;
  final String? grupoIdOpcional;
  final String notas;
  final bool conocioAviso;
  final String? cerradoEnIsoOpcional;

  Prospecto({
    required this.id,
    required this.creadoEnIso,
    required this.nombreContacto,
    required this.whatsapp,
    this.nombreInteresado = '',
    this.edadOpcional,
    this.origen = OrigenProspecto.otro,
    this.estado = EstadoProspecto.nuevo,
    this.fechaClaseIsoOpcional,
    this.grupoIdOpcional,
    this.notas = '',
    required this.conocioAviso,
    this.cerradoEnIsoOpcional,
  }) {
    validarSinDatosTarjeta(notas, campo: 'las notas del prospecto');
  }

  String get quienTomaClase =>
      nombreInteresado.isEmpty ? nombreContacto : nombreInteresado;

  Prospecto conEstado(EstadoProspecto nuevo) => Prospecto.fromJson(
        <String, dynamic>{...toJson(), 'estado': nuevo.name},
      );

  /// Cerrado y sin datos personales.
  Prospecto cerrar({required bool inscrito, required String cuandoIso}) => Prospecto(
        id: id,
        creadoEnIso: creadoEnIso,
        nombreContacto: '',
        whatsapp: '',
        origen: origen,
        estado: inscrito ? EstadoProspecto.inscrito : EstadoProspecto.descartado,
        fechaClaseIsoOpcional: fechaClaseIsoOpcional,
        conocioAviso: conocioAviso,
        cerradoEnIsoOpcional: cuandoIso,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'creadoEnIso': creadoEnIso,
        'nombreContacto': nombreContacto,
        'whatsapp': whatsapp,
        'nombreInteresado': nombreInteresado,
        'edadOpcional': edadOpcional,
        'origen': origen.name,
        'estado': estado.name,
        'fechaClaseIsoOpcional': fechaClaseIsoOpcional,
        'grupoIdOpcional': grupoIdOpcional,
        'notas': notas,
        'conocioAviso': conocioAviso,
        'cerradoEnIsoOpcional': cerradoEnIsoOpcional,
      };

  factory Prospecto.fromJson(Map<String, dynamic> json) => Prospecto(
        id: json['id'] as String,
        creadoEnIso: json['creadoEnIso'] as String,
        nombreContacto: (json['nombreContacto'] as String?) ?? '',
        whatsapp: (json['whatsapp'] as String?) ?? '',
        nombreInteresado: (json['nombreInteresado'] as String?) ?? '',
        edadOpcional: (json['edadOpcional'] as num?)?.toInt(),
        origen: OrigenProspecto.values.asNameMap()[json['origen']] ??
            OrigenProspecto.otro,
        estado: EstadoProspecto.values.asNameMap()[json['estado']] ??
            EstadoProspecto.nuevo,
        fechaClaseIsoOpcional: json['fechaClaseIsoOpcional'] as String?,
        grupoIdOpcional: json['grupoIdOpcional'] as String?,
        notas: (json['notas'] as String?) ?? '',
        conocioAviso: json['conocioAviso'] == true,
        cerradoEnIsoOpcional: json['cerradoEnIsoOpcional'] as String?,
      );
}
