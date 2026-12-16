import 'package:mi_doyang_core/mi_doyang_core.dart';

import 'servicio_tickets_y_sync_web.dart'
    if (dart.library.io) 'servicio_tickets_y_sync_io.dart' as impl;

/// Configuración de conexión al backend propio **Node.js / TypeScript + SQL**
/// de **Mi Doyang by Cupa** (`D-04`, homologado con `OVR-CUPA-V2`).
class ConfigBackendDoyang {
  /// Dirección fija por defecto del servidor central de la academia en la nube.
  static const String servidorFijoPorDefecto =
      'https://mi-doyang-api.onrender.com';

  final String apiUrl;
  final String correo;
  final String password;
  final String? tokenJwt;

  const ConfigBackendDoyang({
    required this.apiUrl,
    this.correo = '',
    this.password = '',
    this.tokenJwt,
  });

  /// Solo para desarrollo: se dan al compilar con `--dart-define`. No hay
  /// valores por defecto, porque cualquiera los podría leer en el código.
  factory ConfigBackendDoyang.desdeEntorno() => const ConfigBackendDoyang(
        apiUrl: String.fromEnvironment('MI_DOYANG_API_URL'),
        correo: String.fromEnvironment('MI_DOYANG_API_USER'),
        password: String.fromEnvironment('MI_DOYANG_API_PASSWORD'),
        tokenJwt: String.fromEnvironment('MI_DOYANG_JWT_TOKEN'),
      );

  bool get tieneDireccion => apiUrl.trim().isNotEmpty;

  /// Un QR solo puede llevar al servidor central: en la primera conexión la app
  /// sube todos los datos, y otro servidor se quedaría con ellos.
  static bool esServidorConocido(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host == Uri.parse(servidorFijoPorDefecto).host;
  }

  /// `true` si se puede dar un QR para entrar desde otro aparato. Con el
  /// servidor de esta computadora (127.0.0.1) ese QR no serviría.
  bool get puedeEnlazarEquipos =>
      estaConfigurado && !EnlaceEntrada.servidorSoloLocal(apiUrl);

  /// Dirección y con qué entrar. Sin eso la app trabaja sola, sin servidor.
  bool get estaConfigurado =>
      tieneDireccion &&
      ((tokenJwt ?? '').trim().isNotEmpty ||
          (correo.trim().isNotEmpty && password.isNotEmpty));
}

class ExportadorComprobantesLocal {
  static Future<String> guardarComprobanteHtml({
    required TicketPago ticket,
    required AcademiaConfig academia,
    String? nombreTutor,
    String? nombreAlumno,
    String? nombreCajero,
  }) =>
      impl.guardarComprobanteHtmlImpl(
        ticket: ticket,
        academia: academia,
        nombreTutor: nombreTutor,
        nombreAlumno: nombreAlumno,
        nombreCajero: nombreCajero,
      );

  static Future<String> guardarComprobanteEscPos({
    required TicketPago ticket,
    required AcademiaConfig academia,
    int anchoColumnas = 48,
  }) =>
      impl.guardarComprobanteEscPosImpl(
        ticket: ticket,
        academia: academia,
        anchoColumnas: anchoColumnas,
      );
}
