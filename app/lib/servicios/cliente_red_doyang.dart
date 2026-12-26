import 'dart:convert';

import 'package:mi_doyang_core/mi_doyang_core.dart';

import 'cliente_red_doyang_web.dart'
    if (dart.library.io) 'cliente_red_doyang_io.dart' as impl;
import 'servicio_tickets_y_sync.dart';

/// Falla al hablar con el servidor de la academia, con un mensaje que se
/// puede mostrar tal cual.
const mensajeSesionVencida =
    'Tu sesión venció. Vuelve a iniciar sesión con tu correo y contraseña.';

class ErrorRedDoyang implements Exception {
  final String mensaje;

  /// Código HTTP, o `null` si ni siquiera se alcanzó el servidor.
  final int? estado;

  const ErrorRedDoyang(this.mensaje, {this.estado});

  bool get sinConexion => estado == null;

  @override
  String toString() => mensaje;
}

/// Quién entró, según el token que dio el servidor. Solo sirve para elegir la
/// pantalla: los permisos los revisa el servidor.
({String rol, String usuarioId, String academiaId}) datosDeSesion(String token) {
  try {
    final partes = token.split('.');
    final json = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(partes[1]))),
    ) as Map<String, dynamic>;
    return (
      rol: '${json['rol'] ?? ''}',
      usuarioId: '${json['sub'] ?? ''}',
      academiaId: '${json['academiaId'] ?? ''}',
    );
  } on Object {
    return (rol: '', usuarioId: '', academiaId: '');
  }
}

/// Lo que regresa `GET /api/v1/sync/cambios`.
typedef PaqueteCambios = ({
  List<CambioRemoto> cambios,
  int ultimaSecuencia,
  bool hayMas,
  String identidadServidor,

  /// Hasta dónde va la cuenta del servidor. `null` si es de una versión anterior.
  int? secuenciaActual,

  /// Id del cambio que el servidor tiene en la secuencia que se pidió.
  String? idEnDesde,
});

/// Lo que el servidor no aceptó de un envío, con su motivo en español.
typedef RechazoEnvio = ({String id, String codigo, String motivo});

/// Qué pasó con un lote mandado desde una tablet.
typedef ResultadoEnvio = ({Set<String> aceptados, List<RechazoEnvio> rechazados});

/// QR que la computadora le muestra al sinodal.
///
/// [direcciones]: con cuáles llegan las tablets a esta computadora. Vacía si el
/// servidor solo atiende a la propia computadora.
typedef QrSinodal = ({
  EnlaceEntrada enlace,
  String expiraEnIso,
  List<String> direcciones,
});

/// Sesión de la tablet y, junto con ella, lo que le toca ver.
typedef EntradaSinodal = ({SesionDispositivo sesion, Map<String, dynamic>? vista});

/// Una cuenta con correo de la academia.
class CuentaAcademia {
  final String id;
  final String nombre;
  final String correo;
  final String rol;
  final bool activo;

  /// La cuenta con la que se está entrando.
  final bool propia;

  /// Ya tiene guardado un código para recuperar su contraseña.
  final bool conRecuperacion;

  const CuentaAcademia({
    required this.id,
    required this.nombre,
    required this.correo,
    required this.rol,
    required this.activo,
    this.propia = false,
    this.conRecuperacion = false,
  });

  factory CuentaAcademia.fromJson(Map<String, dynamic> json) => CuentaAcademia(
        id: '${json['id']}',
        nombre: '${json['nombre'] ?? ''}',
        correo: '${json['correo'] ?? ''}',
        rol: '${json['rol'] ?? ''}',
        activo: json['activo'] != false,
        propia: json['propia'] == true,
        conRecuperacion: json['conRecuperacion'] == true,
      );

  String get rolLegible => switch (rol) {
        'dueno' => 'Dueño',
        'recepcion' => 'Recepción',
        _ => 'Instructor',
      };
}

/// Un aparato que entró con un QR.
typedef AparatoEnlazado = ({
  String id,
  String rol,
  String titular,
  String nombre,
  String vinculadoEnIso,
  bool revocado,
  bool esEste,
});

/// Habla con el servidor de la academia, que corre en la computadora.
///
/// - La tablet del sinodal (y luego los celulares) usan su [SesionDispositivo].
/// - La computadora de recepción usa usuario y contraseña de [ConfigBackendDoyang].
class ClienteRedDoyang {
  const ClienteRedDoyang();

  static String _base(String servidor) =>
      servidor.trim().replaceAll(RegExp(r'/+$'), '');

  static bool esServidorNube(String url) {
    final lower = url.toLowerCase();
    return lower.startsWith('https://') &&
        !lower.contains('localhost') &&
        !lower.contains('127.0.0.1');
  }

  static Future<Map<String, dynamic>> _pedir(
    String metodo,
    String url, {
    String? token,
    Map<String, dynamic>? cuerpo,
    required String debeTraer,
    Duration? espera,
  }) async {
    final esNube = esServidorNube(url);
    final timeout = espera ??
        (esNube ? const Duration(seconds: 65) : const Duration(seconds: 15));
    final ({int estado, Map<String, dynamic> json}) r;
    try {
      r = await impl.pedirJson(
        metodo,
        url,
        token: token,
        cuerpo: cuerpo,
        espera: timeout,
      );
    } on Object {
      throw ErrorRedDoyang(
        esNube
            ? 'No se pudo conectar al servidor en la nube (si estuvo inactivo, puede tardar hasta 50 segundos en despertar). Intenta de nuevo.'
            : 'No encontré la computadora de la academia. Revisa que los dos equipos '
                'estén en el mismo Wi-Fi y que Mi Doyang esté abierto en la computadora.',
      );
    }
    if (r.estado >= 200 && r.estado < 300) {
      if (r.json.containsKey(debeTraer)) return r.json;
      // Un Wi-Fi con página de bienvenida contesta 200 a todo. Si se tomara por
      // bueno, se marcaría como enviado algo que nunca llegó.
      throw const ErrorRedDoyang(
        'Contestó otro equipo, no Mi Doyang. Revisa que el Wi-Fi sea el de la academia.',
      );
    }
    final mensaje = (r.json['error'] as Object?)
        ?.toString()
        .replaceFirst(RegExp(r'^[A-Z_]+: '), '');
    if (r.estado == 401 && (mensaje == null || mensaje == 'No autorizado.')) {
      // La sesión guardada ya venció: antes solo se veía "No autorizado".
      throw ErrorRedDoyang(mensajeSesionVencida, estado: r.estado);
    }
    throw ErrorRedDoyang(
      mensaje != null && mensaje.isNotEmpty
          ? mensaje
          : 'El servidor respondió con un error (${r.estado}).',
      estado: r.estado,
    );
  }

  // ── Celular o tablet ─────────────────────────────────────────────────────

  /// Canjea el QR del sinodal por la sesión de esta tablet.
  ///
  /// [claveCanje] es al azar y la guarda la tablet: si la respuesta se pierde en
  /// el camino, repetir con la misma clave regresa la misma sesión en vez de un
  /// QR quemado.
  Future<EntradaSinodal> entrarComoSinodal(
    EnlaceEntrada enlace, {
    required String claveCanje,
  }) async {
    final json = await _pedir(
      'POST',
      '${_base(enlace.servidor)}/api/v1/dispositivos/vincular',
      debeTraer: 'token',
      cuerpo: <String, dynamic>{
        'codigo': enlace.codigo,
        'nombreDispositivo': 'Tablet del sinodal',
        'rolEsperado': 'sinodal',
        'claveCanje': claveCanje,
      },
    );
    final vista = json['snapshot'];
    return (
      sesion: SesionDispositivo.desdeVinculacion(enlace.servidor, json),
      vista: vista is Map ? Map<String, dynamic>.from(vista) : null,
    );
  }

  /// Lo que le toca ver a esta sesión (para el sinodal: solo su examen).
  Future<Map<String, dynamic>> miVista(SesionDispositivo sesion) async {
    final json = await _pedir(
      'GET',
      '${_base(sesion.servidor)}/api/v1/academias/'
      '${Uri.encodeComponent(sesion.academiaId)}/mi-vista',
      token: sesion.token,
      debeTraer: 'snapshot',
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

  static List<RechazoEnvio> _rechazos(Map<String, dynamic> json) => <RechazoEnvio>[
        if (json['rechazados'] case final List<dynamic> lista)
          for (final r in lista.whereType<Map<dynamic, dynamic>>())
            (
              id: '${r['id'] ?? ''}',
              codigo: '${r['codigo'] ?? ''}',
              motivo: '${r['motivo'] ?? 'el servidor no lo aceptó'}',
            ),
      ];

  /// Manda los cambios hechos en el dispositivo. Los que el servidor no acepta
  /// regresan aparte, con su motivo, y no frenan a los demás.
  Future<ResultadoEnvio> enviarEventos(
    SesionDispositivo sesion,
    List<EventoOutbox> eventos,
  ) async {
    if (eventos.isEmpty) {
      return (aceptados: <String>{}, rechazados: const <RechazoEnvio>[]);
    }
    final json = await _pedir(
      'POST',
      '${_base(sesion.servidor)}/api/v1/sync/outbox',
      token: sesion.token,
      debeTraer: 'ok',
      cuerpo: <String, dynamic>{
        'academiaId': sesion.academiaId,
        'permitirParcial': true,
        'eventos': eventos.map((e) => e.toJson()).toList(),
      },
    );
    final rechazados = _rechazos(json);
    final ids = rechazados.map((r) => r.id).toSet();
    return (
      aceptados: eventos.map((e) => e.id).where((id) => !ids.contains(id)).toSet(),
      rechazados: rechazados,
    );
  }

  // ── Computadora de recepción ─────────────────────────────────────────────

  Future<String> iniciarSesionComputadora(ConfigBackendDoyang config) async {
    final fijo = (config.tokenJwt ?? '').trim();
    if (fijo.isNotEmpty) return fijo;
    final json = await _pedir(
      'POST',
      '${_base(config.apiUrl)}/api/v1/auth/login',
      debeTraer: 'token',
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

  static const _eventosPorEnvio = 500;
  static const _esperaEstado = Duration(seconds: 60);

  /// Sube lo pendiente y el estado completo, para que el sinodal y los
  /// celulares vean lo último (alumnos, bloques, números). Regresa lo que el
  /// servidor no aceptó, ya apartado de la cola para que no la atore.
  ///
  /// [conEstado] en `false` solo manda lo pendiente: así un aparato de
  /// recepción primero junta lo de los demás y después sube su estado, y no
  /// tapa con datos viejos lo que otra caja acaba de mandar.
  Future<List<RechazoEnvio>> subirEstado(
    ConfigBackendDoyang config,
    String token,
    MotorDoyang motor, {
    bool conEstado = true,
  }) async {
    final fuera = <RechazoEnvio>[];
    final renombrados = <String>{};
    while (true) {
      final pendientes = motor.colaOutbox.where((e) => !e.sincronizado).toList();
      final lote = pendientes.take(_eventosPorEnvio).toList();
      final ultimo = lote.length == pendientes.length;
      final json = await _pedir(
        'POST',
        '${_base(config.apiUrl)}/api/v1/sync/outbox',
        token: token,
        debeTraer: 'ok',
        espera: _esperaEstado,
        cuerpo: <String, dynamic>{
          'academiaId': motor.academia.id,
          'permitirParcial': true,
          'eventos': lote.map((e) => e.toJson()).toList(),
          if (ultimo && conEstado) 'snapshot': motor.aEstadoParaServidor(),
        },
      );
      final rechazados = _rechazos(json);
      final ids = rechazados.map((r) => r.id).toSet();
      var repetir = false;
      for (final r in rechazados) {
        // Otro cambio distinto ya usó ese id: se manda con uno nuevo, una vez.
        final yaRenombrado = renombrados.any((id) => r.id.startsWith('$id-'));
        if (r.codigo == 'CONFLICTO_ID' && !yaRenombrado) {
          renombrados.add(r.id);
          motor.renombrarEventoOutbox(r.id);
          repetir = true;
        } else {
          motor.apartarEventoRechazado(r.id, r.motivo);
          fuera.add(r);
        }
      }
      motor.marcarOutboxSincronizado(
        idsEventos: lote.map((e) => e.id).where((id) => !ids.contains(id)).toSet(),
      );
      if (ultimo && !repetir) break;
    }
    motor.limpiarOutboxConfirmado();
    return fuera;
  }

  /// El estado que tiene guardado el servidor, o `null` si todavía no hay.
  Future<Map<String, dynamic>?> traerEstado(
    ConfigBackendDoyang config,
    String token,
    String academiaId,
  ) async {
    final json = await _pedir(
      'GET',
      '${_base(config.apiUrl)}/api/v1/academias/${Uri.encodeComponent(academiaId)}/estado',
      token: token,
      debeTraer: 'snapshot',
      espera: _esperaEstado,
    );
    final s = json['snapshot'];
    return s is Map ? Map<String, dynamic>.from(s) : null;
  }

  /// Lo que mandaron tablets y celulares desde la última vez.
  ///
  /// [recepcion]: también lo de las otras computadoras y tablets de recepción
  /// (cobros, alumnos, cargos, gastos). Lo propio el motor lo reconoce y no lo
  /// repite.
  Future<PaqueteCambios> traerCambios(
    ConfigBackendDoyang config,
    String token, {
    required int desde,
    bool recepcion = true,
  }) async {
    final json = await _pedir(
      'GET',
      '${_base(config.apiUrl)}/api/v1/sync/cambios?desde=$desde'
          '${recepcion ? '&recepcion=1' : ''}',
      token: token,
      debeTraer: 'cambios',
    );
    final lista = json['cambios'] is List ? json['cambios'] as List : const <Object?>[];
    return (
      cambios: lista
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => CambioRemoto.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      ultimaSecuencia: (json['ultimaSecuencia'] as num?)?.toInt() ?? desde,
      hayMas: json['hayMas'] == true,
      identidadServidor: (json['identidadServidor'] as String?) ?? '',
      secuenciaActual: (json['secuenciaActual'] as num?)?.toInt(),
      idEnDesde: json['idEnDesde'] as String?,
    );
  }

  /// Prefijo de este aparato para sus ids y folios. El servidor no lo repite
  /// en la academia: si [sugerido] ya es de otro, da el siguiente libre.
  ///
  /// [yaLoUsaba]: este aparato ya emitió folios con [sugerido] (la computadora
  /// de siempre); sus propios folios no le impiden quedárselo.
  Future<({String prefijo, bool apartado})> pedirPrefijoAparato(
    ConfigBackendDoyang config,
    String token, {
    required String sugerido,
    required bool yaLoUsaba,
  }) async {
    final json = await _pedir(
      'POST',
      '${_base(config.apiUrl)}/api/v1/aparatos/prefijo',
      token: token,
      debeTraer: 'prefijo',
      cuerpo: <String, dynamic>{'sugerido': sugerido, 'yaLoUsaba': yaLoUsaba},
    );
    final prefijo = json['prefijo'];
    if (prefijo is! String || prefijo.isEmpty) {
      throw const ErrorRedDoyang('El servidor no regresó el prefijo del aparato.');
    }
    return (prefijo: prefijo, apartado: json['apartado'] == true);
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
      debeTraer: 'codigo',
      cuerpo: <String, dynamic>{
        'sinodalConvocatoriaId': convocatoriaId,
        'nombreSinodal': nombreSinodal,
      },
    );
    final direcciones = <String>[
      if (json['direcciones'] case final List<dynamic> lista)
        ...lista.whereType<String>(),
    ];
    // La app le habla a su propio servidor por 127.0.0.1, pero la tablet
    // necesita la dirección de la computadora en el Wi-Fi.
    final local = EnlaceEntrada.servidorSoloLocal(config.apiUrl);
    return (
      enlace: EnlaceEntrada(
        servidor: local && direcciones.isNotEmpty ? direcciones.first : config.apiUrl,
        codigo: json['codigo'] as String,
      ),
      expiraEnIso: (json['expiraEnIso'] as String?) ?? '',
      direcciones: direcciones,
    );
  }

  /// Canjea un código QR generado por una cuenta con sesión iniciada para
  /// enlazar este dispositivo (tablet, celular o PC) sin escribir contraseña.
  Future<({String token, String rol, String nombre, String academiaId})>
      vincularDispositivoConQr(
    EnlaceEntrada enlace, {
    String nombreDispositivo = 'Dispositivo Mi Doyang',
  }) async {
    final json = await _pedir(
      'POST',
      '${_base(enlace.servidor)}/api/v1/dispositivos/vincular',
      debeTraer: 'token',
      cuerpo: <String, dynamic>{
        'codigo': enlace.codigo,
        'nombreDispositivo': nombreDispositivo,
      },
    );
    final usuario = Map<String, dynamic>.from(
      json['usuario'] as Map? ?? const <String, dynamic>{},
    );
    return (
      token: '${json['token'] ?? ''}',
      rol: '${usuario['rol'] ?? 'recepcion'}',
      nombre: '${usuario['nombre'] ?? ''}',
      academiaId: '${usuario['academiaId'] ?? ''}',
    );
  }

  /// Genera un código QR de un solo uso para enlazar otro dispositivo
  /// (tablet, celular o PC) desde una cuenta con sesión iniciada.
  Future<({EnlaceEntrada enlace, String expiraEnIso, String rol})>
      pedirQrDispositivo(
    ConfigBackendDoyang config,
    String token, {
    String rolDestino = 'recepcion',
    String? instructorUsuarioId,
    String? tutorId,
  }) async {
    final json = await _pedir(
      'POST',
      '${_base(config.apiUrl)}/api/v1/dispositivos/codigo',
      token: token,
      debeTraer: 'codigo',
      cuerpo: <String, dynamic>{
        'tipo': 'dispositivo',
        'rolDestino': rolDestino,
        'instructorUsuarioId': ?instructorUsuarioId,
        'tutorId': ?tutorId,
      },
    );
    final codigo = '${json['codigo'] ?? ''}';
    return (
      enlace: EnlaceEntrada(servidor: config.apiUrl, codigo: codigo),
      expiraEnIso: '${json['expiraEnIso'] ?? ''}',
      rol: '${json['rol'] ?? rolDestino}',
    );
  }

  // ── Cuentas de la academia (solo el dueño) ───────────────────────────────

  Future<List<CuentaAcademia>> cuentas(
    ConfigBackendDoyang config,
    String token,
  ) async {
    final json = await _pedir(
      'GET',
      '${_base(config.apiUrl)}/api/v1/cuentas',
      token: token,
      debeTraer: 'cuentas',
    );
    return <CuentaAcademia>[
      for (final c in json['cuentas'] as List<dynamic>)
        CuentaAcademia.fromJson(Map<String, dynamic>.from(c as Map)),
    ];
  }

  Future<void> crearCuenta(
    ConfigBackendDoyang config,
    String token, {
    required String nombre,
    required String correo,
    required String rol,
    required String password,
  }) =>
      _pedir(
        'POST',
        '${_base(config.apiUrl)}/api/v1/cuentas',
        token: token,
        debeTraer: 'cuenta',
        cuerpo: <String, dynamic>{
          'nombre': nombre,
          'correo': correo,
          'rol': rol,
          'password': password,
        },
      );

  /// Sin [activo] ni [password] solo cierra sus sesiones en todos los aparatos.
  /// Si la cuenta es la propia, regresa la sesión nueva de este aparato.
  Future<String?> cambiarCuenta(
    ConfigBackendDoyang config,
    String token, {
    required String cuentaId,
    bool? activo,
    String? password,
  }) async {
    final json = await _pedir(
      'PATCH',
      '${_base(config.apiUrl)}/api/v1/cuentas/${Uri.encodeComponent(cuentaId)}',
      token: token,
      debeTraer: 'cuenta',
      cuerpo: <String, dynamic>{'activo': ?activo, 'password': ?password},
    );
    return json['token'] as String?;
  }

  /// Todos los aparatos que han entrado con QR, también los ya desvinculados.
  Future<List<AparatoEnlazado>> aparatos(
    ConfigBackendDoyang config,
    String token,
  ) async {
    final json = await _pedir(
      'GET',
      '${_base(config.apiUrl)}/api/v1/dispositivos',
      token: token,
      debeTraer: 'dispositivos',
    );
    return <AparatoEnlazado>[
      for (final d in (json['dispositivos'] as List<dynamic>).cast<Map<dynamic, dynamic>>())
        (
          id: '${d['id']}',
          rol: '${d['rol'] ?? ''}',
          titular: '${d['titular'] ?? ''}',
          nombre: '${d['nombre'] ?? ''}',
          vinculadoEnIso: '${d['vinculadoEnIso'] ?? ''}',
          revocado: d['revocado'] == true,
          esEste: d['esEste'] == true,
        ),
    ];
  }

  Future<void> desvincularAparato(
    ConfigBackendDoyang config,
    String token,
    String aparatoId,
  ) =>
      _pedir(
        'POST',
        '${_base(config.apiUrl)}/api/v1/dispositivos/${Uri.encodeComponent(aparatoId)}/desvincular',
        token: token,
        debeTraer: 'ok',
      );

  /// Cambia la contraseña propia y regresa la sesión nueva de este aparato.
  Future<String> cambiarPasswordPropia(
    ConfigBackendDoyang config,
    String token, {
    required String actual,
    required String nueva,
  }) async {
    final json = await _pedir(
      'POST',
      '${_base(config.apiUrl)}/api/v1/cuentas/propia/password',
      token: token,
      debeTraer: 'token',
      cuerpo: <String, dynamic>{'actual': actual, 'nueva': nueva},
    );
    return '${json['token']}';
  }

  /// Crea un código de recuperación. El anterior deja de servir.
  Future<String> crearCodigoRecuperacion(
    ConfigBackendDoyang config,
    String token, {
    required String actual,
  }) async {
    final json = await _pedir(
      'POST',
      '${_base(config.apiUrl)}/api/v1/cuentas/propia/recuperacion',
      token: token,
      debeTraer: 'codigo',
      cuerpo: <String, dynamic>{'actual': actual},
    );
    return '${json['codigo']}';
  }

  /// Pone una contraseña nueva con el código guardado, sin sesión.
  Future<void> recuperarPassword(
    String apiUrl, {
    required String correo,
    required String codigo,
    required String nueva,
  }) =>
      _pedir(
        'POST',
        '${_base(apiUrl)}/api/v1/auth/recuperar',
        debeTraer: 'ok',
        cuerpo: <String, dynamic>{
          'correo': correo,
          'codigo': codigo,
          'nueva': nueva,
        },
      );

  /// Genera o renueva el código QR público de inscripción de la academia.
  /// El mismo código sigue sirviendo hasta que se pide [renovar].
  Future<String> pedirQrInscripcion(
    String apiUrl,
    String token, {
    bool renovar = false,
  }) async {
    final json = await _pedir(
      'POST',
      '${_base(apiUrl)}/api/v1/familia/qr-inscripcion',
      token: token,
      debeTraer: 'codigo',
      cuerpo: <String, dynamic>{'renovar': renovar},
    );
    return '${json['codigo'] ?? ''}';
  }
}
