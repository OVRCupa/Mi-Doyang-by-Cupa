import 'package:mi_doyang_core/mi_doyang_core.dart';

import 'cliente_red_doyang_web.dart'
    if (dart.library.io) 'cliente_red_doyang_io.dart' as impl;
import 'servicio_tickets_y_sync.dart';

/// Falla al hablar con el servidor de la academia, con un mensaje que se
/// puede mostrar tal cual.
class ErrorRedDoyang implements Exception {
  final String mensaje;

  /// Código HTTP, o `null` si ni siquiera se alcanzó el servidor.
  final int? estado;

  const ErrorRedDoyang(this.mensaje, {this.estado});

  bool get sinConexion => estado == null;

  @override
  String toString() => mensaje;
}

/// Lo que regresa `GET /api/v1/sync/cambios`.
typedef PaqueteCambios = ({
  List<CambioRemoto> cambios,
  int ultimaSecuencia,
  bool hayMas,
});

/// QR que la computadora le muestra al sinodal.
typedef QrSinodal = ({EnlaceEntrada enlace, String expiraEnIso});

/// Habla con el servidor de la academia (`npm run academia` en la PC).
///
/// - La tablet del sinodal (y luego los celulares) usan su [SesionDispositivo].
/// - La computadora de recepción usa usuario y contraseña de [ConfigBackendDoyang].
class ClienteRedDoyang {
  const ClienteRedDoyang();

  static String _base(String servidor) =>
      servidor.trim().replaceAll(RegExp(r'/+$'), '');

  static Future<Map<String, dynamic>> _pedir(
    String metodo,
    String url, {
    String? token,
    Map<String, dynamic>? cuerpo,
  }) async {
    final ({int estado, Map<String, dynamic> json}) r;
    try {
      r = await impl.pedirJson(metodo, url, token: token, cuerpo: cuerpo);
    } on UnsupportedError {
      rethrow;
    } on Object {
      throw const ErrorRedDoyang(
        'No encontré el servidor de la academia. Revisa que la tablet esté en el '
        'mismo Wi-Fi que la computadora y que el servidor esté encendido.',
      );
    }
    if (r.estado >= 200 && r.estado < 300) return r.json;
    final mensaje = r.json['error'];
    throw ErrorRedDoyang(
      mensaje is String && mensaje.isNotEmpty
          ? mensaje
          : 'El servidor respondió con un error (${r.estado}).',
      estado: r.estado,
    );
  }

  // ── Celular o tablet ─────────────────────────────────────────────────────

  /// Canjea el código del QR por la sesión del dispositivo.
  Future<SesionDispositivo> vincular(
    EnlaceEntrada enlace, {
    required String nombreDispositivo,
  }) async {
    final json = await _pedir(
      'POST',
      '${_base(enlace.servidor)}/api/v1/dispositivos/vincular',
      cuerpo: <String, dynamic>{
        'codigo': enlace.codigo,
        'nombreDispositivo': nombreDispositivo,
      },
    );
    return SesionDispositivo.desdeVinculacion(enlace.servidor, json);
  }

  /// Lo que le toca ver a esta sesión (para el sinodal: solo su examen).
  Future<Map<String, dynamic>> miVista(SesionDispositivo sesion) async {
    final json = await _pedir(
      'GET',
      '${_base(sesion.servidor)}/api/v1/academias/'
      '${Uri.encodeComponent(sesion.academiaId)}/mi-vista',
      token: sesion.token,
    );
    final snapshot = json['snapshot'];
    if (snapshot is! Map) {
      throw const ErrorRedDoyang(
        'El servidor todavía no tiene los datos de la academia. '
        'Pide en la computadora que sincronicen.',
      );
    }
    return Map<String, dynamic>.from(snapshot);
  }

  /// Manda los cambios hechos en el dispositivo. Regresa los ids que el
  /// servidor aceptó (todos, o ninguno si lanza).
  Future<Set<String>> enviarEventos(
    SesionDispositivo sesion,
    List<EventoOutbox> eventos,
  ) async {
    if (eventos.isEmpty) return <String>{};
    await _pedir(
      'POST',
      '${_base(sesion.servidor)}/api/v1/sync/outbox',
      token: sesion.token,
      cuerpo: <String, dynamic>{
        'academiaId': sesion.academiaId,
        'eventos': eventos.map((e) => e.toJson()).toList(),
      },
    );
    return eventos.map((e) => e.id).toSet();
  }

  // ── Computadora de recepción ─────────────────────────────────────────────

  Future<String> iniciarSesionComputadora(ConfigBackendDoyang config) async {
    final fijo = (config.tokenJwt ?? '').trim();
    if (fijo.isNotEmpty) return fijo;
    final json = await _pedir(
      'POST',
      '${_base(config.apiUrl)}/api/v1/auth/login',
      cuerpo: <String, dynamic>{
        'correo': config.correo,
        'password': config.password,
      },
    );
    final token = json['token'];
    if (token is! String || token.isEmpty) {
      throw const ErrorRedDoyang('El servidor no regresó la sesión.');
    }
    return token;
  }

  /// Sube el estado completo aunque no haya operaciones pendientes, para que
  /// el sinodal y los celulares vean lo último (alumnos, bloques, números).
  Future<void> subirEstado(
    ConfigBackendDoyang config,
    String token,
    MotorDoyang motor,
  ) async {
    final pendientes = motor.colaOutbox.where((e) => !e.sincronizado).toList();
    await _pedir(
      'POST',
      '${_base(config.apiUrl)}/api/v1/sync/outbox',
      token: token,
      cuerpo: <String, dynamic>{
        'academiaId': motor.academia.id,
        'eventos': pendientes.map((e) => e.toJson()).toList(),
        'snapshot': motor.toJson(),
      },
    );
    motor.marcarOutboxSincronizado(
      idsEventos: pendientes.map((e) => e.id).toSet(),
    );
  }

  /// Lo que mandaron tablets y celulares desde la última vez.
  Future<PaqueteCambios> traerCambios(
    ConfigBackendDoyang config,
    String token, {
    required int desde,
  }) async {
    final json = await _pedir(
      'GET',
      '${_base(config.apiUrl)}/api/v1/sync/cambios?desde=$desde',
      token: token,
    );
    final lista = json['cambios'] is List ? json['cambios'] as List : const <Object?>[];
    return (
      cambios: lista
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => CambioRemoto.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      ultimaSecuencia: (json['ultimaSecuencia'] as num?)?.toInt() ?? desde,
      hayMas: json['hayMas'] == true,
    );
  }

  /// Pide el código del sinodal. La computadora arma el QR con la dirección
  /// que las tablets usan para llegar al servidor.
  Future<QrSinodal> pedirQrSinodal(
    ConfigBackendDoyang config,
    String token, {
    required String convocatoriaId,
    required String nombreSinodal,
  }) async {
    final json = await _pedir(
      'POST',
      '${_base(config.apiUrl)}/api/v1/dispositivos/codigo',
      token: token,
      cuerpo: <String, dynamic>{
        'sinodalConvocatoriaId': convocatoriaId,
        'nombreSinodal': nombreSinodal,
      },
    );
    return (
      enlace: EnlaceEntrada(servidor: config.apiUrl, codigo: json['codigo'] as String),
      expiraEnIso: (json['expiraEnIso'] as String?) ?? '',
    );
  }
}
