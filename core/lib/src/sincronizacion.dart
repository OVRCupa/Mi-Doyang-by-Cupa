// Datos compartidos entre la computadora de la academia y las tablets.
//
// Cómo viajan los datos (todo pasa por el servidor de la academia):
//  1. La computadora sube su estado completo (como siempre).
//  2. Cada tablet o celular manda solo sus cambios (calificaciones, firmas,
//     asistencias) y baja lo que le toca ver (`/mi-vista`).
//  3. La computadora trae esos cambios (`/sync/cambios?desde=N`), los aplica
//     con sus propias reglas y vuelve a subir su estado.
//
// La computadora es la única que decide: un cambio que no cumple las reglas
// (bloque ya firmado, alumno ausente…) se omite y se avisa.

import 'dart:math';

import 'academia.dart';
import 'caja_tickets.dart';
import 'dia_examen.dart';
import 'examenes.dart';
import 'motor_doyang.dart';

/// Lo que va dentro del QR que muestra la computadora: a qué servidor
/// conectarse y el código de un solo uso.
///
/// Ejemplo: `midoyang://entrar?servidor=http%3A%2F%2F192.168.1.50%3A8097&codigo=…`
class EnlaceEntrada {
  static const String esquema = 'midoyang';
  static const String accion = 'entrar';
  static final RegExp _patronCodigo = RegExp(r'^[A-Za-z0-9_-]{16,200}$');

  /// Dirección del servidor de la academia, sin `/` al final.
  final String servidor;
  final String codigo;

  EnlaceEntrada._(this.servidor, this.codigo);

  /// Arma el enlace. Lanza [ArgumentError] si el servidor o el código no sirven.
  factory EnlaceEntrada({required String servidor, required String codigo}) {
    final base = normalizarServidor(servidor);
    if (base == null) {
      throw ArgumentError('La dirección del servidor no es válida: $servidor');
    }
    if (!_patronCodigo.hasMatch(codigo)) {
      throw ArgumentError('El código del QR no es válido.');
    }
    return EnlaceEntrada._(base, codigo);
  }

  /// Lee lo que escaneó la cámara. Devuelve `null` si no es un QR de Mi Doyang.
  static EnlaceEntrada? leer(String texto) {
    final Uri uri;
    final Map<String, String> datos;
    try {
      uri = Uri.parse(texto.trim());
      datos = uri.queryParameters;
    } on Object {
      // La cámara puede leer cualquier cosa, también texto mal formado.
      return null;
    }
    final deFamilia = _datosDeFamilia(uri);
    if (deFamilia == null && (uri.scheme != esquema || uri.host != accion)) {
      return null;
    }
    final servidor = (deFamilia ?? datos)['servidor'];
    final codigo = deFamilia?['entrada'] ?? datos['codigo'];
    if (servidor == null || codigo == null) return null;
    final base = normalizarServidor(servidor);
    if (base == null || !_patronCodigo.hasMatch(codigo)) return null;
    return EnlaceEntrada._(base, codigo);
  }

  static Map<String, String>? _datosDeFamilia(Uri uri) {
    if (uri.scheme != 'https' || !uri.fragment.startsWith('entrada=')) return null;
    try {
      return Uri.splitQueryString(uri.fragment);
    } on Object {
      return null;
    }
  }

  /// `true` si es la invitación de una familia (se abre con cualquier celular).
  static bool esDeFamilia(String texto) {
    final uri = Uri.tryParse(texto.trim());
    return uri != null && _datosDeFamilia(uri) != null;
  }

  /// La invitación de una familia: abre su portal en el navegador y también la
  /// lee la app Mi Doyang Familia. El código va después de `#` para que no
  /// quede en los registros de ningún servidor.
  String aEnlaceFamilia(String portal) =>
      '$portal/#entrada=${Uri.encodeQueryComponent(codigo)}'
      '&servidor=${Uri.encodeQueryComponent(servidor)}';

  /// `http://` o `https://`, con host, sin usuario ni contraseña, sin `?` ni `#`.
  static String? normalizarServidor(String texto) {
    final Uri uri;
    try {
      uri = Uri.parse(texto.trim());
    } on FormatException {
      return null;
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    if (uri.hasQuery || uri.hasFragment) return null;
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return null;
    final ruta = uri.path.replaceAll(RegExp(r'/+$'), '');
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: ruta.isEmpty ? null : ruta,
    ).toString();
  }

  /// `true` si la dirección solo funciona dentro de la misma computadora
  /// (127.0.0.1 o localhost): una tablet no podría llegar a ella.
  bool get soloFuncionaEnEstaComputadora =>
      servidorSoloLocal(servidor);

  static bool servidorSoloLocal(String servidor) {
    final host = Uri.tryParse(servidor)?.host.toLowerCase() ?? '';
    return host == 'localhost' ||
        host == '0.0.0.0' ||
        host == '::1' ||
        host == '::' ||
        host.startsWith('127.');
  }

  String aTexto() => Uri(
        scheme: esquema,
        host: accion,
        queryParameters: <String, String>{'servidor': servidor, 'codigo': codigo},
      ).toString();

  @override
  String toString() => aTexto();
}

/// Quién quedó conectado en esta tablet o celular, según el servidor.
class SesionDispositivo {
  final String servidor;
  final String token;
  final String dispositivoId;
  final String rol;
  final String nombre;
  final String academiaId;
  final String? convocatoriaIdOpcional;
  final String? expiraEnIsoOpcional;

  const SesionDispositivo({
    required this.servidor,
    required this.token,
    required this.dispositivoId,
    required this.rol,
    required this.nombre,
    required this.academiaId,
    this.convocatoriaIdOpcional,
    this.expiraEnIsoOpcional,
  });

  /// Lee la respuesta de `POST /api/v1/dispositivos/vincular`.
  factory SesionDispositivo.desdeVinculacion(
    String servidor,
    Map<String, dynamic> json,
  ) {
    final usuario = Map<String, dynamic>.from(json['usuario'] as Map);
    return SesionDispositivo(
      servidor: servidor,
      token: json['token'] as String,
      dispositivoId: json['dispositivoId'] as String,
      rol: usuario['rol'] as String,
      nombre: (usuario['nombre'] as String?) ?? '',
      academiaId: usuario['academiaId'] as String,
      convocatoriaIdOpcional: usuario['convocatoriaIdOpcional'] as String?,
      expiraEnIsoOpcional: json['expiraEnIso'] as String?,
    );
  }

  /// La misma sesión con otra dirección: la computadora cambió de red o de IP.
  SesionDispositivo conServidor(String nuevo) => SesionDispositivo(
        servidor: nuevo,
        token: token,
        dispositivoId: dispositivoId,
        rol: rol,
        nombre: nombre,
        academiaId: academiaId,
        convocatoriaIdOpcional: convocatoriaIdOpcional,
        expiraEnIsoOpcional: expiraEnIsoOpcional,
      );

  bool vencida(DateTime ahora) {
    final expira = expiraEnIsoOpcional;
    if (expira == null) return false;
    final fecha = DateTime.tryParse(expira);
    return fecha != null && !ahora.toUtc().isBefore(fecha.toUtc());
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'servidor': servidor,
        'token': token,
        'dispositivoId': dispositivoId,
        'rol': rol,
        'nombre': nombre,
        'academiaId': academiaId,
        'convocatoriaIdOpcional': convocatoriaIdOpcional,
        'expiraEnIsoOpcional': expiraEnIsoOpcional,
      };

  factory SesionDispositivo.fromJson(Map<String, dynamic> json) =>
      SesionDispositivo(
        servidor: json['servidor'] as String,
        token: json['token'] as String,
        dispositivoId: json['dispositivoId'] as String,
        rol: json['rol'] as String,
        nombre: (json['nombre'] as String?) ?? '',
        academiaId: json['academiaId'] as String,
        convocatoriaIdOpcional: json['convocatoriaIdOpcional'] as String?,
        expiraEnIsoOpcional: json['expiraEnIsoOpcional'] as String?,
      );
}

/// Un cambio que mandó una tablet o celular, tal como lo entrega
/// `GET /api/v1/sync/cambios`.
class CambioRemoto {
  final int secuencia;
  final String id;
  final String tipoOperacion;
  final String entidadId;
  final Map<String, dynamic> payload;
  final String rolOrigen;
  final String usuarioOrigen;
  final String creadoEnIso;

  const CambioRemoto({
    required this.secuencia,
    required this.id,
    required this.tipoOperacion,
    required this.entidadId,
    required this.payload,
    required this.rolOrigen,
    required this.usuarioOrigen,
    required this.creadoEnIso,
  });

  factory CambioRemoto.fromJson(Map<String, dynamic> json) => CambioRemoto(
        secuencia: (json['secuencia'] as num).toInt(),
        id: json['id'] as String,
        tipoOperacion: json['tipoOperacion'] as String,
        entidadId: (json['entidadId'] as String?) ?? '',
        payload: json['payload'] is Map
            ? Map<String, dynamic>.from(json['payload'] as Map)
            : <String, dynamic>{},
        rolOrigen: (json['rolOrigen'] as String?) ?? '',
        usuarioOrigen: (json['usuarioOrigen'] as String?) ?? '',
        creadoEnIso: (json['creadoEnIso'] as String?) ?? '',
      );
}

/// Un cambio que la computadora no aplicó, y por qué. La tablet que lo mandó
/// también lo recibe, para que el sinodal se entere.
class CambioOmitido {
  final String id;
  final String tipoOperacion;
  final String motivo;
  final String usuarioOrigen;
  final String entidadId;

  const CambioOmitido({
    required this.id,
    required this.tipoOperacion,
    required this.motivo,
    this.usuarioOrigen = '',
    this.entidadId = '',
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'tipoOperacion': tipoOperacion,
        'motivo': motivo,
        'usuarioOrigen': usuarioOrigen,
        'entidadId': entidadId,
      };

  factory CambioOmitido.fromJson(Map<String, dynamic> json) => CambioOmitido(
        id: (json['id'] as String?) ?? '',
        tipoOperacion: (json['tipoOperacion'] as String?) ?? '',
        motivo: (json['motivo'] as String?) ?? '',
        usuarioOrigen: (json['usuarioOrigen'] as String?) ?? '',
        entidadId: (json['entidadId'] as String?) ?? '',
      );
}

/// Qué pasó al aplicar los cambios de tablets y celulares.
class ResultadoCambiosRemotos {
  final int aplicados;
  final List<CambioOmitido> omitidos;
  final List<ResultadoFirmaBloque> firmas;
  final int ultimaSecuencia;

  /// Cosas que recepción debe revisar aunque el cambio sí se aplicó (por
  /// ejemplo, dos cajas cobraron lo mismo sin internet).
  final List<String> avisos;

  const ResultadoCambiosRemotos({
    required this.aplicados,
    required this.omitidos,
    required this.firmas,
    required this.ultimaSecuencia,
    this.avisos = const <String>[],
  });

  int get promovidos =>
      firmas.fold<int>(0, (suma, f) => suma + f.promovidos.length);

  int _contar(List<String> Function(ResultadoFirmaBloque f) de) =>
      firmas.fold<int>(0, (suma, f) => suma + de(f).length);

  int get pendientesDePago => _contar((f) => f.pendientesDePago);
  int get sinCalificar => _contar((f) => f.sinCalificar);

  /// Algo necesita que recepción haga algo (no solo enterarse).
  bool get necesitaAtencion =>
      omitidos.isNotEmpty ||
      avisos.isNotEmpty ||
      pendientesDePago > 0 ||
      sinCalificar > 0;

  /// Frase corta para el aviso en pantalla, o `null` si no llegó nada.
  String? get resumen {
    if (aplicados == 0 && omitidos.isEmpty && avisos.isEmpty) return null;
    final partes = <String>[];
    if (aplicados > 0) {
      partes.add(aplicados == 1
          ? 'Llegó 1 cambio de otro aparato'
          : 'Llegaron $aplicados cambios de otros aparatos');
    }
    if (promovidos > 0) {
      partes.add(promovidos == 1
          ? '1 alumno subió de grado'
          : '$promovidos alumnos subieron de grado');
    }
    if (pendientesDePago > 0) {
      partes.add(pendientesDePago == 1
          ? '1 aprobó y espera el pago de su examen para subir'
          : '$pendientesDePago aprobaron y esperan el pago de su examen para subir');
    }
    if (sinCalificar > 0) {
      partes.add(sinCalificar == 1
          ? '1 quedó sin calificar completo'
          : '$sinCalificar quedaron sin calificar completo');
    }
    if (omitidos.isNotEmpty) {
      partes.add(omitidos.length == 1
          ? '1 no se aplicó: ${omitidos.first.motivo}'
          : '${omitidos.length} no se aplicaron (el primero: ${omitidos.first.motivo})');
    }
    // Ya traen su punto final.
    for (final aviso in avisos) {
      partes.add(aviso.endsWith('.') ? aviso.substring(0, aviso.length - 1) : aviso);
    }
    return '${partes.join('. ')}.';
  }
}

/// Un alumno tal como lo ve el sinodal: nombre y grado, nada más.
class AlumnoParaSinodal {
  final String id;
  final String nombre;
  final String apellidos;
  final String gradoActualId;

  const AlumnoParaSinodal({
    required this.id,
    required this.nombre,
    required this.apellidos,
    required this.gradoActualId,
  });

  String get nombreCompleto => '$nombre $apellidos'.trim();

  factory AlumnoParaSinodal.fromJson(Map<String, dynamic> json) =>
      AlumnoParaSinodal(
        id: json['id'] as String,
        nombre: (json['nombre'] as String?) ?? '',
        apellidos: (json['apellidos'] as String?) ?? '',
        gradoActualId: (json['gradoActualId'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'nombre': nombre,
        'apellidos': apellidos,
        'gradoActualId': gradoActualId,
      };
}

/// Todo lo que la tablet del sinodal necesita para calificar su examen,
/// sin el resto de la academia. Guarda sus cambios para mandarlos al
/// servidor en cuanto haya señal.
class ExamenSinodal {
  SesionDispositivo sesion;
  final String academiaNombre;
  ConvocatoriaExamen convocatoria;
  final List<GradoCinta> grados;
  final Map<String, AlumnoParaSinodal> alumnos;
  final List<InscripcionExamen> inscripciones;

  /// Cambios hechos en esta tablet que el servidor todavía no confirma.
  final List<EventoOutbox> porEnviar;

  /// Lo que la computadora o el servidor no aceptaron, con su motivo. Se queda
  /// hasta que el sinodal lo lee.
  final List<CambioOmitido> rechazados;
  int _secuencia;

  static final Random _azar = Random.secure();

  ExamenSinodal._({
    required this.sesion,
    required this.academiaNombre,
    required this.convocatoria,
    required this.grados,
    required this.alumnos,
    required this.inscripciones,
    required this.porEnviar,
    required this.rechazados,
    required int secuencia,
  }) : _secuencia = secuencia;

  /// Arma el examen a partir de `GET /mi-vista` con la sesión del sinodal.
  /// Lanza [StateError] si la vista no trae el examen.
  ///
  /// [anterior] es lo que esta tablet ya tenía de ese mismo examen: lo que aún
  /// no se manda se conserva y se vuelve a poner encima de lo que llegó.
  factory ExamenSinodal.desdeVista({
    required SesionDispositivo sesion,
    required Map<String, dynamic> snapshot,
    ExamenSinodal? anterior,
  }) {
    final convocatorias = _lista(snapshot['convocatoriasExamen']);
    if (convocatorias.isEmpty) {
      throw StateError(
        'El servidor no tiene ese examen. Pide en la computadora que vuelvan a sincronizar.',
      );
    }
    final convocatoria = ConvocatoriaExamen.fromJson(convocatorias.first);
    if (sesion.convocatoriaIdOpcional != null &&
        convocatoria.id != sesion.convocatoriaIdOpcional) {
      throw StateError('El servidor mandó otro examen.');
    }
    final academia = snapshot['academia'] is Map
        ? Map<String, dynamic>.from(snapshot['academia'] as Map)
        : <String, dynamic>{};
    final grados = <GradoCinta>[];
    for (final g in _lista(snapshot['grados'])) {
      try {
        grados.add(GradoCinta.fromJson(g));
      } on Object {
        // Un grado incompleto no debe impedir calificar: se muestra genérico.
      }
    }
    final alumnos = <String, AlumnoParaSinodal>{
      for (final a in _lista(snapshot['alumnos']))
        (a['id'] as String): AlumnoParaSinodal.fromJson(a),
    };
    final inscripciones = _lista(snapshot['inscripcionesExamen'])
        .where((i) => i['convocatoriaId'] == convocatoria.id)
        .map(_inscripcionDesdeVista)
        .toList();
    final mismo = anterior != null &&
        anterior.sesion.academiaId == sesion.academiaId &&
        anterior.convocatoria.id == convocatoria.id;
    final rechazados = <CambioOmitido>[
      if (mismo) ...anterior.rechazados,
    ];
    final vistos = rechazados.map((r) => r.id).toSet();
    for (final a in _lista(snapshot['avisos'])) {
      final aviso = CambioOmitido.fromJson(a);
      final yaLeido = mismo && anterior._avisosLeidos.contains(aviso.id);
      if (!yaLeido && vistos.add(aviso.id)) rechazados.add(aviso);
    }
    final examen = ExamenSinodal._(
      sesion: sesion,
      academiaNombre: (academia['nombre'] as String?) ?? '',
      convocatoria: convocatoria,
      grados: grados,
      alumnos: alumnos,
      inscripciones: inscripciones,
      porEnviar: <EventoOutbox>[if (mismo) ...anterior.porEnviar],
      rechazados: rechazados,
      secuencia: mismo ? anterior._secuencia : 0,
    );
    if (mismo) examen._avisosLeidos.addAll(anterior._avisosLeidos);
    examen._reponerPendientes();
    return examen;
  }

  final Set<String> _avisosLeidos = <String>{};

  /// El sinodal ya leyó los avisos: no vuelven a salir.
  void marcarAvisosLeidos() {
    _avisosLeidos.addAll(rechazados.map((r) => r.id));
    rechazados.clear();
  }

  /// Vuelve a poner lo que falta por mandar encima de lo que llegó del servidor.
  void _reponerPendientes() {
    for (final e in porEnviar) {
      final datos = e.payload;
      if (e.tipoOperacion == 'FIRMAR_BLOQUE_EXAMEN') {
        _ponerFirma(
          (datos['bloque'] as num).toInt(),
          datos['firmadoPor'] as String,
          datos['firmadoEnIso'] as String,
        );
        continue;
      }
      final idx = inscripciones.indexWhere((i) => i.id == e.entidadId);
      final cambio = datos['cambio'];
      if (idx < 0 || cambio is! Map) continue;
      final insc = inscripciones[idx];
      inscripciones[idx] = insc.copyWith(
        evaluacionOpcional: _evaluacionDe(insc, e.creadoEnIso).conCambio(
          Map<String, dynamic>.from(cambio),
          evaluadoEnIso: e.creadoEnIso,
        ),
      );
    }
  }

  EvaluacionExamen _evaluacionDe(InscripcionExamen insc, String ahoraIso) =>
      (insc.evaluacionOpcional ?? EvaluacionExamen(evaluadoEnIso: ahoraIso))
          .copyWith(calificacionMinima: convocatoria.calificacionMinima);

  /// La vista del sinodal no trae cobros ni consentimientos: aquí no se usan.
  static InscripcionExamen _inscripcionDesdeVista(Map<String, dynamic> json) {
    return InscripcionExamen(
      id: json['id'] as String,
      convocatoriaId: json['convocatoriaId'] as String,
      alumnoId: json['alumnoId'] as String,
      gradoActualId: (json['gradoActualId'] as String?) ?? '',
      gradoAspiradoId: (json['gradoAspiradoId'] as String?) ?? '',
      cargoId: '',
      consentimientoTutorAceptado: true,
      evaluacionOpcional: json['evaluacionOpcional'] is Map
          ? EvaluacionExamen.fromJson(
              Map<String, dynamic>.from(json['evaluacionOpcional'] as Map),
            )
          : null,
      bloqueOpcional: (json['bloque'] as num?)?.toInt(),
      numeroOpcional: (json['numero'] as num?)?.toInt(),
      presenteOpcional: json['presente'] as bool?,
    );
  }

  static List<Map<String, dynamic>> _lista(Object? valor) => valor is List
      ? valor
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList()
      : const <Map<String, dynamic>>[];

  /// Grado por id. Si no llegó, uno genérico para que la tarjeta se pueda dibujar.
  GradoCinta gradoDe(String gradoId) {
    for (final g in grados) {
      if (g.id == gradoId) return g;
    }
    return GradoCinta(
      id: gradoId,
      orden: 0,
      codigo: '',
      nombre: 'Grado',
      colorBaseHex: '#9E9E9E',
      mesesMinimos: 0,
      asistenciasMinimas: 0,
      costoExamenCentavos: 0,
    );
  }

  String nombreDe(String alumnoId) =>
      alumnos[alumnoId]?.nombreCompleto ?? 'Alumno';

  /// Números de bloque que tienen al menos un alumno, en orden.
  List<int> get bloquesConAlumnos {
    final numeros = inscripciones
        .map((i) => i.bloqueOpcional)
        .whereType<int>()
        .toSet()
        .toList()
      ..sort();
    return numeros;
  }

  int get pendientesDeEnviar => porEnviar.length;

  /// Alumnos que todavía no tienen bloque: no se pueden calificar.
  int get alumnosSinBloque =>
      inscripciones.where((i) => i.bloqueOpcional == null).length;

  // ── Lo que hace el sinodal ───────────────────────────────────────────────

  InscripcionExamen calificar({
    required String inscripcionId,
    required SeccionExamen seccion,
    required double calificacion,
    String? nota,
    required String ahoraIso,
  }) {
    final idx = _indice(inscripcionId);
    final insc = inscripciones[idx];
    if (insc.falto) {
      throw StateError('Ese alumno está marcado como ausente.');
    }
    validarSinDatosTarjeta(nota, campo: 'comentario');
    return _guardar(idx, ahoraIso, <String, dynamic>{
      'calificaciones': <String, dynamic>{seccion.clave: calificacion},
      if (nota != null)
        'notasPorSeccion': <String, dynamic>{seccion.clave: nota.trim()},
    });
  }

  /// Comentario del sinodal. Con [seccion] se guarda en esa sección, aunque
  /// todavía no tenga calificación; sin ella es el comentario general.
  InscripcionExamen comentar({
    required String inscripcionId,
    SeccionExamen? seccion,
    String? observaciones,
    String? trazosSPenJson,
    required String ahoraIso,
  }) {
    final idx = _indice(inscripcionId);
    validarSinDatosTarjeta(observaciones, campo: 'comentario');
    return _guardar(idx, ahoraIso, <String, dynamic>{
      if (observaciones != null && seccion != null)
        'notasPorSeccion': <String, dynamic>{seccion.clave: observaciones.trim()},
      if (observaciones != null && seccion == null)
        'observaciones': observaciones.trim(),
      'trazosSPenJsonOpcional': ?trazosSPenJson,
    });
  }

  InscripcionExamen dictaminar({
    required String inscripcionId,
    required bool? aprobado,
    required String ahoraIso,
  }) {
    return _guardar(_indice(inscripcionId), ahoraIso, <String, dynamic>{
      'dictamenManualOpcional': aprobado,
    });
  }

  /// Presentes del bloque a los que les falta calificación, y qué les falta.
  List<FaltanteDeFirma> faltantesDelBloque(int bloque) =>
      faltantesParaFirmar(
        inscripciones,
        bloque,
        rubrosActivos: convocatoria.rubrosActivos,
      );

  /// Firma el bloque en la tablet. Quién sube de grado lo decide la
  /// computadora al recibir la firma (ahí se ve si ya pagaron).
  void firmarBloque({required int bloque, required String ahoraIso}) {
    final datos = convocatoria.bloque(bloque);
    if (datos == null) {
      throw ArgumentError('El bloque $bloque no existe en este examen.');
    }
    if (datos.firmado) {
      throw StateError('El bloque $bloque ya está firmado.');
    }
    _ponerFirma(bloque, sesion.nombre, ahoraIso);
    _encolar(
      tipoOperacion: 'FIRMAR_BLOQUE_EXAMEN',
      entidadId: '${convocatoria.id}:$bloque',
      payload: <String, dynamic>{
        'convocatoriaId': convocatoria.id,
        'bloque': bloque,
        'firmadoPor': sesion.nombre,
        'firmadoEnIso': ahoraIso,
        // A quiénes cubre la firma: si en la computadora cambiaron los datos, no
        // se firma ni sube de grado a otras personas.
        'alumnos': <String, dynamic>{
          for (final i in inscripciones)
            if (i.bloqueOpcional == bloque) i.id: i.alumnoId,
        },
      },
      ahoraIso: ahoraIso,
    );
  }

  void _ponerFirma(int bloque, String firmadoPor, String firmadoEnIso) {
    convocatoria = convocatoria.copyWith(
      bloques: convocatoria.bloques
          .map((b) => b.numero == bloque && !b.firmado
              ? b.copyWith(
                  firmadoPorOpcional: firmadoPor,
                  firmadoEnIsoOpcional: firmadoEnIso,
                )
              : b)
          .toList(),
    );
  }

  /// El servidor confirmó estos cambios: ya no hay que mandarlos.
  void marcarEnviados(Set<String> ids) {
    porEnviar.removeWhere((e) => ids.contains(e.id));
  }

  /// El servidor no aceptó este cambio: se aparta para que no frene a los
  /// demás, y queda el aviso con su motivo.
  void apartarRechazado(String id, String motivo) {
    final idx = porEnviar.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final evento = porEnviar.removeAt(idx);
    rechazados.add(
      CambioOmitido(
        id: evento.id,
        tipoOperacion: evento.tipoOperacion,
        motivo: motivo,
        entidadId: evento.entidadId,
      ),
    );
  }

  int _indice(String inscripcionId) {
    final idx = inscripciones.indexWhere((i) => i.id == inscripcionId);
    if (idx < 0) {
      throw ArgumentError('Ese alumno no está en este examen.');
    }
    return idx;
  }

  InscripcionExamen _guardar(
    int idx,
    String ahoraIso,
    Map<String, dynamic> cambio,
  ) {
    final insc = inscripciones[idx];
    final numeroBloque = insc.bloqueOpcional;
    if (numeroBloque != null &&
        (convocatoria.bloque(numeroBloque)?.firmado ?? false)) {
      throw StateError(
        'El bloque $numeroBloque ya está firmado: sus calificaciones no cambian.',
      );
    }
    final actualizada = insc.copyWith(
      evaluacionOpcional: _evaluacionDe(insc, ahoraIso)
          .conCambio(cambio, evaluadoEnIso: ahoraIso),
    );
    inscripciones[idx] = actualizada;
    // Solo viaja lo que cambió: así dos tablets pueden calificar al mismo
    // alumno sin borrarse una a la otra.
    _encolar(
      tipoOperacion: 'EVALUAR_EXAMEN_GRADO',
      entidadId: actualizada.id,
      payload: <String, dynamic>{
        'convocatoriaId': actualizada.convocatoriaId,
        'inscripcionId': actualizada.id,
        // Si en la computadora cambiaron los datos, el mismo id puede ser de otra
        // persona: con esto no se le pone la calificación.
        'alumnoId': actualizada.alumnoId,
        'cambio': cambio,
      },
      ahoraIso: ahoraIso,
    );
    return actualizada;
  }

  void _encolar({
    required String tipoOperacion,
    required String entidadId,
    required Map<String, dynamic> payload,
    required String ahoraIso,
  }) {
    _secuencia++;
    porEnviar.add(
      EventoOutbox(
        // Único entre todas las tablets: lleva el id de esta tablet. El final al
        // azar evita repetirlo si la tablet se apaga antes de guardar.
        id: 'sin-${sesion.dispositivoId}-$_secuencia-'
            '${_azar.nextInt(0xFFFFFF).toRadixString(16)}',
        academiaId: sesion.academiaId,
        tipoOperacion: tipoOperacion,
        entidadId: entidadId,
        creadoEnIso: ahoraIso,
        payload: payload,
      ),
    );
  }

  // ── Guardar en la tablet ─────────────────────────────────────────────────

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sesion': sesion.toJson(),
        'academiaNombre': academiaNombre,
        'convocatoria': convocatoria.toJson(),
        'grados': grados.map((g) => g.toJson()).toList(),
        'alumnos': alumnos.values.map((a) => a.toJson()).toList(),
        'inscripciones': inscripciones.map((i) => i.toJson()).toList(),
        'porEnviar': porEnviar.map((e) => e.toJson()).toList(),
        'rechazados': rechazados.map((e) => e.toJson()).toList(),
        'avisosLeidos': _avisosLeidos.toList(),
        'secuencia': _secuencia,
      };

  factory ExamenSinodal.fromJson(Map<String, dynamic> json) {
    return ExamenSinodal._(
      sesion: SesionDispositivo.fromJson(
        Map<String, dynamic>.from(json['sesion'] as Map),
      ),
      academiaNombre: (json['academiaNombre'] as String?) ?? '',
      convocatoria: ConvocatoriaExamen.fromJson(
        Map<String, dynamic>.from(json['convocatoria'] as Map),
      ),
      grados: _lista(json['grados']).map(GradoCinta.fromJson).toList(),
      alumnos: <String, AlumnoParaSinodal>{
        for (final a in _lista(json['alumnos']))
          (a['id'] as String): AlumnoParaSinodal.fromJson(a),
      },
      inscripciones: _lista(json['inscripciones'])
          .map(InscripcionExamen.fromJson)
          .toList(),
      porEnviar: _lista(json['porEnviar']).map(EventoOutbox.fromJson).toList(),
      rechazados:
          _lista(json['rechazados']).map(CambioOmitido.fromJson).toList(),
      secuencia: (json['secuencia'] as num?)?.toInt() ?? 0,
    ).._avisosLeidos.addAll(
        (json['avisosLeidos'] as List<dynamic>?)?.whereType<String>() ??
            const <String>[],
      );
  }
}
