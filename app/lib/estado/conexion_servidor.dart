import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../servicios/puente_local.dart';
import '../servicios/servicio_tickets_y_sync.dart';
import 'almacen_doyang.dart';

/// Lo que se dio al compilar (desarrollo). En la app instalada viene vacío.
final configBackendDoyangProvider = Provider<ConfigBackendDoyang>(
  (ref) => ConfigBackendDoyang.desdeEntorno(),
);

final puenteLocalProvider =
    Provider<PuenteLocal?>((ref) => obtenerPuenteLocal());

final almacenConexionProvider = Provider<AlmacenDoyang>(
  (ref) => AlmacenArchivoDoyang(nombreArchivo: 'mi_doyang_conexion.json'),
);

final conexionServidorProvider =
    NotifierProvider<ConexionServidor, ConfigBackendDoyang>(
  ConexionServidor.new,
);

/// Con qué servidor habla esta computadora.
///
/// - App instalada en Windows: Electron da la dirección y las credenciales de su
///   propio servidor, distintas en cada computadora.
/// - Otro servidor: se escribe en "Conectar servidor". Se recuerda la dirección
///   y el correo; la contraseña vive solo mientras la app está abierta.
class ConexionServidor extends Notifier<ConfigBackendDoyang> {
  late Future<void> _lista;

  /// Termina cuando ya se sabe con qué servidor hablar.
  Future<void> get lista => _lista;

  @override
  ConfigBackendDoyang build() {
    final inicial = ref.watch(configBackendDoyangProvider);
    _lista = _preparar(inicial);
    return inicial;
  }

  RolUsuario? _rolDeSesionGuardado;
  String? _tutorIdGuardado;

  RolUsuario? get rolDeSesionGuardado => _rolDeSesionGuardado;
  String? get tutorIdGuardado => _tutorIdGuardado;

  Future<void> _preparar(ConfigBackendDoyang inicial) async {
    // Da tiempo a que el proveedor termine de crearse antes de tocar `state`.
    await Future<void>.value();
    try {
      if (!inicial.tieneDireccion) {
        final local = await ref.read(puenteLocalProvider)?.conexion();
        if (!ref.mounted) return;
        if (local != null) {
          state = ConfigBackendDoyang(
            apiUrl: local.apiUrl,
            correo: local.correo,
            password: local.password,
          );
          return;
        }
      }
      final guardada = await ref.read(almacenConexionProvider).leer();
      if (!ref.mounted || guardada == null) return;
      final apiGuardada = '${guardada['apiUrl'] ?? ''}'.trim();
      final correoGuardado = '${guardada['correo'] ?? ''}'.trim();
      final tokenGuardado = (guardada['tokenJwt'] as String?)?.trim();
      final rolRaw = guardada['rolDeSesion'] as String?;
      if (rolRaw != null && rolRaw.isNotEmpty) {
        _rolDeSesionGuardado = RolUsuario.values
            .where((r) => r.name == rolRaw)
            .firstOrNull;
      }
      _tutorIdGuardado = guardada['tutorId'] as String?;
      state = ConfigBackendDoyang(
        apiUrl: apiGuardada.isNotEmpty ? apiGuardada : inicial.apiUrl,
        correo: correoGuardado.isNotEmpty ? correoGuardado : inicial.correo,
        password: inicial.password,
        tokenJwt: (tokenGuardado != null && tokenGuardado.isNotEmpty)
            ? tokenGuardado
            : inicial.tokenJwt,
      );
    } on Object {
      // Sin conexión guardada: la app trabaja sola hasta que alguien conecte.
    }
  }

  /// Regresa qué está mal, o `null` si quedó lista para probarse.
  String? conectar({
    required String direccion,
    required String correo,
    required String password,
  }) {
    final apiUrl = normalizarDireccion(direccion);
    if (apiUrl == null) {
      return 'Escribe la dirección como aparece en la computadora del servidor, '
          'por ejemplo 192.168.1.20:8097.';
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(correo.trim())) {
      return 'Escribe el correo con el que entras a Mi Doyang.';
    }
    if (password.isEmpty) return 'Escribe tu contraseña.';
    state = ConfigBackendDoyang(
      apiUrl: apiUrl,
      correo: correo.trim(),
      password: password,
    );
    ref.read(almacenConexionProvider).guardar(<String, dynamic>{
      'apiUrl': apiUrl,
      'correo': correo.trim(),
    }).catchError((Object _) {});
    return null;
  }

  /// Guarda una sesión obtenida al escanear un código QR de enlace.
  String? establecerSesionPorQr({
    required String direccion,
    required String tokenJwt,
    String correo = '',
  }) {
    final apiUrl = normalizarDireccion(direccion);
    if (apiUrl == null) {
      return 'La dirección del servidor en el QR no es válida.';
    }
    if (tokenJwt.trim().isEmpty) {
      return 'El servidor no regresó una sesión válida.';
    }
    state = ConfigBackendDoyang(
      apiUrl: apiUrl,
      correo: correo.trim(),
      tokenJwt: tokenJwt.trim(),
    );
    ref.read(almacenConexionProvider).guardar(<String, dynamic>{
      'apiUrl': apiUrl,
      'correo': correo.trim(),
      'tokenJwt': tokenJwt.trim(),
    }).catchError((Object _) {});
    return null;
  }

  /// Guarda el token JWT de sesión en disco para mantener la sesión abierta
  /// al reiniciar la app (sin guardar nunca la contraseña).
  void guardarTokenSesion(
    String tokenJwt, {
    RolUsuario? rolDeSesion,
    String? tutorId,
  }) {
    final limpio = tokenJwt.trim();
    if (limpio.isEmpty) return;
    if (rolDeSesion != null) _rolDeSesionGuardado = rolDeSesion;
    if (tutorId != null) _tutorIdGuardado = tutorId;
    state = ConfigBackendDoyang(
      apiUrl: state.apiUrl,
      correo: state.correo,
      password: state.password,
      tokenJwt: limpio,
    );
    ref.read(almacenConexionProvider).guardar(<String, dynamic>{
      'apiUrl': state.apiUrl,
      'correo': state.correo,
      'tokenJwt': limpio,
      if (_rolDeSesionGuardado != null)
        'rolDeSesion': _rolDeSesionGuardado!.name,
      if (_tutorIdGuardado != null) 'tutorId': _tutorIdGuardado,
    }).catchError((Object _) {});
  }

  /// Cierra la sesión guardada en este dispositivo conservando servidor y correo.
  void limpiarSesion() {
    _rolDeSesionGuardado = null;
    _tutorIdGuardado = null;
    state = ConfigBackendDoyang(
      apiUrl: state.apiUrl,
      correo: state.correo,
    );
    ref.read(almacenConexionProvider).guardar(<String, dynamic>{
      'apiUrl': state.apiUrl,
      'correo': state.correo,
    }).catchError((Object _) {});
  }

  /// La conexión nueva no funcionó: se queda la que había.
  void regresarA(ConfigBackendDoyang anterior) {
    state = anterior;
    ref.read(almacenConexionProvider).guardar(<String, dynamic>{
      'apiUrl': anterior.apiUrl,
      'correo': anterior.correo,
    }).catchError((Object _) {});
  }

  /// `http` solo dentro de la red de la academia; hacia internet, `https`.
  static String? normalizarDireccion(String texto) {
    var t = texto.trim().replaceAll(RegExp(r'/+$'), '');
    if (t.isEmpty) return null;
    if (!t.contains('://')) t = 'http://$t';
    final uri = Uri.tryParse(t);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    if (uri.path.isNotEmpty || uri.hasQuery || uri.hasFragment) return null;
    if (uri.port < 1 || uri.port > 65535) return null;
    if (uri.scheme == 'https') return t;
    if (uri.scheme != 'http') return null;
    final privada = EnlaceEntrada.servidorSoloLocal(t) ||
        RegExp(r'^(10|192\.168|172\.(1[6-9]|2\d|3[01]))(\.\d{1,3}){2,3}$')
            .hasMatch(uri.host) ||
        uri.host.endsWith('.local') ||
        !uri.host.contains('.');
    return privada ? t : null;
  }
}

/// Quita a un error lo técnico, para mostrarlo tal cual en pantalla.
String mensajeDeError(Object e) {
  if (e is StateError) return e.message;
  if (e is ArgumentError && e.message != null) return '${e.message}';
  return e.toString().replaceFirst(RegExp(r'^\w*Exception: '), '');
}
