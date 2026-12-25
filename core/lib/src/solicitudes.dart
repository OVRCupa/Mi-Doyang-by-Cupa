import 'familia_alumnos.dart';

/// Lo que llenó una familia para inscribir a un alumno. No es alumno todavía:
/// recepción la revisa, y al inscribirlo o descartarla se borra de aquí.
class SolicitudInscripcion {
  final String id;
  final String creadaEnIso;

  /// Solo si la mandó una familia que ya está en la academia.
  final String? tutorIdOpcional;
  final String nombreTutor;
  final String whatsappTutor;
  final String correoTutor;
  final String parentesco;
  final String nombre;
  final String apellidos;
  final String fechaNacimientoIso;
  final SexoRama rama;
  final String? gradoIdOpcional;
  final String? grupoIdOpcional;
  final bool declaracionPatriaPotestad;
  final bool aceptoAviso;
  final bool consentimientoSalud;
  final String? tipoSangreOpcional;
  final String? alergiasOpcional;
  final String? diagnosticoOpcional;
  final String? infoImportanteOpcional;

  const SolicitudInscripcion({
    required this.id,
    required this.creadaEnIso,
    this.tutorIdOpcional,
    required this.nombreTutor,
    required this.whatsappTutor,
    this.correoTutor = '',
    this.parentesco = 'Tutor legal',
    required this.nombre,
    required this.apellidos,
    required this.fechaNacimientoIso,
    required this.rama,
    this.gradoIdOpcional,
    this.grupoIdOpcional,
    required this.declaracionPatriaPotestad,
    required this.aceptoAviso,
    this.consentimientoSalud = false,
    this.tipoSangreOpcional,
    this.alergiasOpcional,
    this.diagnosticoOpcional,
    this.infoImportanteOpcional,
  });

  String get nombreCompleto => '$nombre $apellidos'.trim();

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'creadaEnIso': creadaEnIso,
        'tutorIdOpcional': tutorIdOpcional,
        'nombreTutor': nombreTutor,
        'whatsappTutor': whatsappTutor,
        'correoTutor': correoTutor,
        'parentesco': parentesco,
        'nombre': nombre,
        'apellidos': apellidos,
        'fechaNacimientoIso': fechaNacimientoIso,
        'rama': rama.name,
        'gradoIdOpcional': gradoIdOpcional,
        'grupoIdOpcional': grupoIdOpcional,
        'declaracionPatriaPotestad': declaracionPatriaPotestad,
        'aceptoAviso': aceptoAviso,
        'consentimientoSalud': consentimientoSalud,
        // Sin permiso expreso, los datos de salud no se guardan ni viajan.
        if (consentimientoSalud) ...<String, dynamic>{
          'tipoSangreOpcional': tipoSangreOpcional,
          'alergiasOpcional': alergiasOpcional,
          'diagnosticoOpcional': diagnosticoOpcional,
          'infoImportanteOpcional': infoImportanteOpcional,
        },
      };

  factory SolicitudInscripcion.fromJson(Map<String, dynamic> json) {
    String texto(String k, [int max = 200]) {
      final t = '${json[k] ?? ''}'.trim();
      return t.length > max ? t.substring(0, max) : t;
    }

    final salud = json['consentimientoSalud'] == true;
    String? opcional(String k, {bool deSalud = false}) {
      if (deSalud && !salud) return null;
      final t = texto(k, 500);
      return t.isEmpty ? null : t;
    }

    return SolicitudInscripcion(
      id: json['id'] as String,
      creadaEnIso: json['creadaEnIso'] as String,
      tutorIdOpcional: opcional('tutorIdOpcional'),
      nombreTutor: texto('nombreTutor'),
      whatsappTutor: texto('whatsappTutor', 20),
      correoTutor: texto('correoTutor'),
      parentesco: texto('parentesco', 40),
      nombre: texto('nombre'),
      apellidos: texto('apellidos'),
      fechaNacimientoIso: texto('fechaNacimientoIso', 10),
      rama: json['rama'] == 'femenil' ? SexoRama.femenil : SexoRama.varonil,
      gradoIdOpcional: opcional('gradoIdOpcional'),
      grupoIdOpcional: opcional('grupoIdOpcional'),
      declaracionPatriaPotestad: json['declaracionPatriaPotestad'] == true,
      aceptoAviso: json['aceptoAviso'] == true,
      consentimientoSalud: salud,
      tipoSangreOpcional: opcional('tipoSangreOpcional', deSalud: true),
      alergiasOpcional: opcional('alergiasOpcional', deSalud: true),
      diagnosticoOpcional: opcional('diagnosticoOpcional', deSalud: true),
      infoImportanteOpcional: opcional('infoImportanteOpcional', deSalud: true),
    );
  }
}
