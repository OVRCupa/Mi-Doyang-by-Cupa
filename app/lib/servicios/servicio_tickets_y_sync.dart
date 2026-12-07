import 'package:mi_doyang_core/mi_doyang_core.dart';

import 'servicio_tickets_y_sync_web.dart'
    if (dart.library.io) 'servicio_tickets_y_sync_io.dart' as impl;

/// Configuración de conexión al backend propio **Node.js / TypeScript + SQL**
/// de **Mi Doyang by Cupa** (`D-04`, homologado con `OVR-CUPA-V2`).
class ConfigBackendDoyang {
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

  factory ConfigBackendDoyang.desdeEntorno() => const ConfigBackendDoyang(
        apiUrl: String.fromEnvironment(
          'MI_DOYANG_API_URL',
          defaultValue: 'http://127.0.0.1:8097',
        ),
        correo: String.fromEnvironment(
          'MI_DOYANG_API_USER',
          defaultValue: 'sabonim@leones.tkd',
        ),
        password: String.fromEnvironment(
          'MI_DOYANG_API_PASSWORD',
          defaultValue: 'DemoPassword2026!',
        ),
        tokenJwt: String.fromEnvironment('MI_DOYANG_JWT_TOKEN'),
      );

  bool get estaConfigurado => apiUrl.trim().isNotEmpty;
}

class ResultadoSyncBackend {
  final int sincronizados;
  final int pendientes;
  final bool servidorAlcanzado;
  final bool huboErrorServidor;
  final String mensaje;

  const ResultadoSyncBackend({
    required this.sincronizados,
    required this.pendientes,
    required this.servidorAlcanzado,
    this.huboErrorServidor = false,
    required this.mensaje,
  });
}

class SincronizadorBackendDoyang {
  final ConfigBackendDoyang config;

  const SincronizadorBackendDoyang({required this.config});

  Future<ResultadoSyncBackend> sincronizarOutbox(MotorDoyang motor) =>
      impl.sincronizarOutboxImpl(config, motor);
}

class ExportadorComprobantesLocal {
  static Future<String> guardarComprobanteHtml({
    required TicketPago ticket,
    required AcademiaConfig academia,
  }) =>
      impl.guardarComprobanteHtmlImpl(ticket: ticket, academia: academia);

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
