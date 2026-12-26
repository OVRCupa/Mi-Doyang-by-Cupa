import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/cliente_red_doyang.dart';
import '../servicios/servicio_tickets_y_sync.dart';
import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';
import 'codigo_qr.dart';
import 'cuentas_doyang.dart';

Future<void> mostrarDialogoConexion(BuildContext context) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => const DialogoConexion(),
      ),
    );

Future<void> mostrarDialogoEnlazarDispositivo(BuildContext context) =>
    showDialog<void>(
      context: context,
      builder: (context) => const DialogoEnlazarDispositivo(),
    );

/// Inicio de sesión con correo/contraseña o con código QR, con el servidor
/// central de la academia preconfigurado por defecto.
class DialogoConexion extends ConsumerStatefulWidget {
  const DialogoConexion({super.key});

  @override
  ConsumerState<DialogoConexion> createState() => _DialogoConexionState();
}

class _DialogoConexionState extends ConsumerState<DialogoConexion> {
  late final TextEditingController _direccion;
  late final TextEditingController _correo;
  final _password = TextEditingController();
  final _enlaceQr = TextEditingController();
  bool _probando = false;
  bool _mostrarDireccion = false;
  bool _mostrarPassword = false;
  bool _modoQr = false;
  bool _mantenerSesion = true;
  MobileScannerController? _camara;
  String? _error;

  bool get _soportaCamara =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    final actual = ref.read(conexionServidorProvider);
    final urlInicial = actual.apiUrl.trim().isNotEmpty
        ? actual.apiUrl
        : ConfigBackendDoyang.servidorFijoPorDefecto;
    _direccion = TextEditingController(text: urlInicial);
    _correo = TextEditingController(text: actual.correo);
  }

  @override
  void dispose() {
    _camara?.dispose();
    _direccion.dispose();
    _correo.dispose();
    _password.dispose();
    _enlaceQr.dispose();
    super.dispose();
  }

  void _alternarModoQr(bool activo) {
    setState(() {
      _modoQr = activo;
      _error = null;
      if (activo && _soportaCamara && _camara == null) {
        _camara = MobileScannerController(
          detectionSpeed: DetectionSpeed.noDuplicates,
          formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
        );
      }
    });
    if (activo && _soportaCamara) {
      _camara?.start().catchError((Object _) {});
    } else {
      _camara?.stop().catchError((Object _) {});
    }
  }

  Future<void> _conectar() async {
    if (_probando) return;
    setState(() {
      _probando = true;
      _error = null;
    });
    final error =
        await ref.read(controladorDoyangProvider.notifier).conectarConServidor(
              direccion: _direccion.text,
              correo: _correo.text,
              password: _password.text,
            );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _probando = false;
      _error = error;
    });
  }

  Future<void> _olvide() async {
    final r = await mostrarRecuperarPassword(
      context,
      direccion: _direccion.text,
      correo: _correo.text.trim(),
    );
    if (r == null || !mounted) return;
    _correo.text = r.correo;
    _password.text = r.password;
    await _conectar();
  }

  Future<void> _conectarConQr([String? codigoLeido]) async {
    if (_probando) return;
    final texto = (codigoLeido ?? _enlaceQr.text).trim();
    setState(() {
      _probando = true;
      _error = null;
    });
    final error = await ref
        .read(controladorDoyangProvider.notifier)
        .conectarConQr(texto);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _probando = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hostCorto = Uri.tryParse(_direccion.text.trim())?.host ?? '';
    final acad = ref.watch(controladorDoyangProvider).motor.academia;
    final logoB64 = acad.logoBase64Opcional;

    Uint8List? logoBytes;
    if (logoB64 != null && logoB64.isNotEmpty) {
      try {
        logoBytes = base64Decode(logoB64);
      } catch (_) {
        logoBytes = null;
      }
    }
    Widget logoGrande;
    if (logoBytes != null) {
      logoGrande = ClipOval(
        child: Image.memory(
          logoBytes,
          width: 120,
          height: 120,
          fit: BoxFit.cover,
        ),
      );
    } else {
      final iniciales = acad.nombre
          .trim()
          .split(RegExp(r'\s+'))
          .where((p) => p.isNotEmpty)
          .take(2)
          .map((p) => p[0].toUpperCase())
          .join();
      logoGrande = Container(
        width: 120,
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        child: Text(
          iniciales.isEmpty ? 'MD' : iniciales,
          style: TipografiaDoyang.granTotal(color: Colors.white),
        ),
      );
    }

    return Scaffold(
      backgroundColor: ColoresDoyang.tintaCinturonNegro,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Cancelar'),
                    ),
                  ),
                  Center(child: logoGrande),
                  const SizedBox(height: 14),
                  Text(
                    acad.nombre,
                    textAlign: TextAlign.center,
                    style: TipografiaDoyang.tituloSeccion(color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Inicia sesión para continuar',
                    textAlign: TextAlign.center,
                    style: TipografiaDoyang.metadato(
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            ChoiceChip(
                              key: const Key('btn-login-con-correo'),
                              label: const Text('Correo y contraseña'),
                              selected: !_modoQr,
                              onSelected: (_) => _alternarModoQr(false),
                            ),
                            ChoiceChip(
                              key: const Key('btn-login-con-qr'),
                              label: const Text('Código QR'),
                              selected: _modoQr,
                              onSelected: (_) => _alternarModoQr(true),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (!_modoQr) ...<Widget>[
                          TextField(
                            key: const Key('conexion-correo'),
                            controller: _correo,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(labelText: 'Tu correo'),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('conexion-password'),
                            controller: _password,
                            obscureText: !_mostrarPassword,
                            decoration: InputDecoration(
                              labelText: 'Contraseña',
                              suffixIcon: IconButton(
                                key: const Key('conexion-password-toggle'),
                                tooltip: _mostrarPassword
                                    ? 'Ocultar contraseña'
                                    : 'Mostrar contraseña',
                                icon: Icon(
                                  _mostrarPassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                                onPressed: () => setState(
                                  () => _mostrarPassword = !_mostrarPassword,
                                ),
                              ),
                            ),
                            onSubmitted: (_) => _conectar(),
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              key: const Key('btn-olvide-password'),
                              onPressed: _probando ? null : _olvide,
                              child: const Text('Olvidé mi contraseña'),
                            ),
                          ),
                          Row(
                            children: <Widget>[
                              Checkbox(
                                value: _mantenerSesion,
                                onChanged: (v) =>
                                    setState(() => _mantenerSesion = v ?? true),
                              ),
                              const Expanded(
                                child: Text(
                                  'Mantener la sesión abierta en este celular',
                                  style: TextStyle(fontSize: 13.5),
                                ),
                              ),
                            ],
                          ),
                        ] else ...<Widget>[
              if (_soportaCamara && _camara != null) ...<Widget>[
                SizedBox(
                  height: 200,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.all(
                      Radius.circular(DimensionesDoyang.radioBoton),
                    ),
                    child: MobileScanner(
                      controller: _camara!,
                      errorBuilder: (context, error) {
                        return Container(
                          color: ColoresDoyang.superficieAlterna,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(
                                'Se necesita permiso de cámara para escanear el QR.',
                                textAlign: TextAlign.center,
                                style: TipografiaDoyang.celda(
                                  color: ColoresDoyang.selloHong,
                                ),
                              ),
                              const SizedBox(height: 8),
                              FilledButton.icon(
                                onPressed: () => _camara?.start(),
                                icon: const Icon(Icons.camera_alt_outlined, size: 18),
                                label: const Text('Permitir cámara'),
                              ),
                            ],
                          ),
                        );
                      },
                      onDetect: (captura) {
                        for (final b in captura.barcodes) {
                          final v = b.rawValue;
                          if (v != null && v.trim().isNotEmpty) {
                            _conectarConQr(v);
                            break;
                          }
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: DimensionesDoyang.espacioMd),
              ],
              TextField(
                key: const Key('conexion-qr-enlace'),
                controller: _enlaceQr,
                decoration: const InputDecoration(
                  labelText: 'Enlace o código QR de enlace',
                  hintText: 'Pega aquí el enlace generado en el otro dispositivo',
                ),
                onSubmitted: (_) => _conectarConQr(),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: DimensionesDoyang.espacioMd),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TipografiaDoyang.celda(color: ColoresDoyang.selloHong),
                ),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              key: _modoQr
                  ? const Key('btn-confirmar-login-qr')
                  : const Key('conexion-conectar'),
              style: FilledButton.styleFrom(
                backgroundColor: ColoresDoyang.selloHong,
                minimumSize: const Size(double.infinity, 52),
              ),
              onPressed: _probando
                  ? null
                  : () => _modoQr ? _conectarConQr() : _conectar(),
              child: Text(
                _probando
                    ? 'Conectando…'
                    : _modoQr
                        ? 'Vincular con QR'
                        : 'Iniciar sesión',
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Flexible(
            child: Text(
              'MI DOYANG by Cupa · Servidor: ${hostCorto.isEmpty ? ConfigBackendDoyang.servidorFijoPorDefecto : hostCorto}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TipografiaDoyang.metadato(
                color: Colors.white.withValues(alpha: 0.72),
              ),
            ),
          ),
          TextButton(
            key: const Key('btn-cambiar-servidor-login'),
            onPressed: () => setState(
              () => _mostrarDireccion = !_mostrarDireccion,
            ),
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: Text(_mostrarDireccion ? 'Ocultar' : 'Cambiar'),
          ),
        ],
      ),
      if (_mostrarDireccion) ...<Widget>[
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            key: const Key('conexion-direccion'),
            controller: _direccion,
            decoration: const InputDecoration(
              labelText: 'Dirección del servidor',
              hintText: ConfigBackendDoyang.servidorFijoPorDefecto,
            ),
          ),
        ),
      ],
                  // Mi Doyang solo aquí, al entrar (decisión del 19 dic).
                  const SizedBox(height: 20),
                  const Center(child: LogoMiDoyangImagen(alto: 30)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Esta computadora y el servidor tienen datos distintos: con cuáles seguir.
Future<void> mostrarDialogoChoque(
  BuildContext context,
  ControladorDoyang ctrl,
  ChoqueDeDatos choque,
) async {
  String alumnos(int n) => n == 1 ? '1 alumno' : '$n alumnos';
  final usarServidor = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Hay datos distintos en el servidor'),
      content: SizedBox(
        width: 460,
        child: Text(
          'El servidor de la academia tiene ${alumnos(choque.alumnosServidor)} y esta '
          'computadora tiene ${alumnos(choque.alumnosAqui)}. No se pueden juntar: '
          'elige con cuáles seguir.\n\n'
          'Lo que no elijas se guarda en una copia en esta computadora. Esa copia '
          'tiene datos de los alumnos: no la compartas.\n\n'
          'Si sigues con los de aquí, lo que las tablets ya hayan mandado y no se vea '
          'en esta computadora no se agrega.',
          style: TipografiaDoyang.cuerpo(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('choque-despues'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Decidir después'),
        ),
        OutlinedButton(
          key: const Key('choque-estos'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('Seguir con los de aquí (${choque.alumnosAqui})'),
        ),
        FilledButton(
          key: const Key('choque-servidor'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text('Traer los del servidor (${choque.alumnosServidor})'),
        ),
      ],
    ),
  );
  if (usarServidor == null) {
    ctrl.posponerChoque();
  } else {
    await ctrl.resolverChoque(usarLosDelServidor: usarServidor);
  }
}

Future<void> mostrarQrSinodal(
  BuildContext context,
  ConvocatoriaExamen convocatoria,
) =>
    showDialog<void>(
      context: context,
      builder: (context) => DialogoQrSinodal(convocatoria: convocatoria),
    );

/// Pide el nombre del sinodal y muestra el QR con el que su tablet entra a este
/// examen.
class DialogoQrSinodal extends ConsumerStatefulWidget {
  final ConvocatoriaExamen convocatoria;

  const DialogoQrSinodal({super.key, required this.convocatoria});

  @override
  ConsumerState<DialogoQrSinodal> createState() => _DialogoQrSinodalState();
}

class _DialogoQrSinodalState extends ConsumerState<DialogoQrSinodal> {
  late final _nombre = TextEditingController(text: widget.convocatoria.sinodal);
  bool _trabajando = false;
  QrSinodal? _qr;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  ControladorDoyang get _ctrl => ref.read(controladorDoyangProvider.notifier);

  Future<void> _generar({bool abrirWifi = false}) async {
    if (_trabajando) return;
    setState(() {
      _trabajando = true;
      _error = null;
    });
    try {
      if (abrirWifi && (await _ctrl.permitirTablets()).isEmpty) {
        throw const ErrorRedDoyang(
          'Esta computadora no está en ninguna red. Conéctala al Wi-Fi de la '
          'academia y vuelve a intentar.',
        );
      }
      final qr = await _ctrl.generarQrSinodal(
        convocatoriaId: widget.convocatoria.id,
        nombreSinodal: _nombre.text,
      );
      if (mounted) setState(() => _qr = qr);
    } on Object catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final qr = _qr;
    final soloAqui = qr?.enlace.soloFuncionaEnEstaComputadora ?? false;
    final puedeAbrirWifi = ref.watch(puenteLocalProvider) != null;
    final conectada = ref.watch(conexionServidorProvider).estaConfigurado;

    return AlertDialog(
      scrollable: true,
      title: Text(
        qr == null
            ? 'QR del sinodal'
            : soloAqui
                ? 'Falta permitir las tablets'
                : 'Escanéalo con la tablet',
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (qr == null)
              TextField(
                key: const Key('qr-sinodal-nombre'),
                controller: _nombre,
                autofocus: true,
                enabled: !_trabajando,
                decoration: const InputDecoration(
                  labelText: 'Nombre del sinodal',
                  helperText: 'Con este nombre firma los bloques.',
                ),
                onSubmitted: (_) => _generar(),
              )
            else if (soloAqui)
              Text(
                puedeAbrirWifi
                    ? 'Por ahora solo esta computadora puede entrar a los datos. Para '
                        'que la tablet califique, permite las conexiones desde el Wi-Fi '
                        'de la academia. Si Windows pregunta, elige "Redes privadas" y '
                        'toca Permitir. Hazlo solo en el Wi-Fi de la academia, no en '
                        'uno público: los datos viajan sin cifrar.'
                    : 'El servidor al que está conectada esta computadora no recibe '
                        'tablets. Conéctala con la dirección de red del servidor '
                        '(por ejemplo 192.168.1.20:8097).',
                style: TipografiaDoyang.cuerpo(),
              )
            else ...<Widget>[
              Center(
                child: CodigoQrDoyang(
                  key: const Key('qr-sinodal-codigo'),
                  datos: qr.enlace.aTexto(),
                  etiquetaAccesible:
                      'QR del sinodal para ${widget.convocatoria.titulo}',
                ),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              Text(
                'En la tablet: abre Mi Doyang, toca "Sinodal" y apunta la cámara '
                'aquí. Sirve solo el '
                '${fechaLegible(widget.convocatoria.fechaIso)}, para este examen '
                'y para una tablet.',
                style: TipografiaDoyang.cuerpo(),
              ),
              const SizedBox(height: DimensionesDoyang.espacioSm),
              SelectableText(
                qr.enlace.aTexto(),
                style: TipografiaDoyang.metadato(),
              ),
            ],
            if (_trabajando) ...<Widget>[
              const SizedBox(height: DimensionesDoyang.espacioMd),
              const LinearProgressIndicator(),
              const SizedBox(height: DimensionesDoyang.espacioSm),
              Text('Preparando el examen…', style: TipografiaDoyang.metadato()),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: DimensionesDoyang.espacioMd),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  key: const Key('qr-sinodal-error'),
                  style: TipografiaDoyang.celda(color: ColoresDoyang.selloHong),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(qr == null || soloAqui ? 'Cancelar' : 'Listo'),
        ),
        if (qr == null && !conectada && !puedeAbrirWifi)
          OutlinedButton(
            onPressed: () => mostrarDialogoConexion(context),
            child: const Text('Conectar servidor'),
          ),
        if (qr == null)
          FilledButton(
            key: const Key('qr-sinodal-generar'),
            onPressed: _trabajando ? null : _generar,
            child: Text(_error == null ? 'Generar QR' : 'Volver a intentar'),
          )
        else if (soloAqui && puedeAbrirWifi)
          FilledButton(
            key: const Key('qr-sinodal-permitir'),
            onPressed: _trabajando ? null : () => _generar(abrirWifi: true),
            child: const Text('Permitir tablets en este Wi-Fi'),
          ),
      ],
    );
  }
}

/// Permite a una cuenta con sesión iniciada generar un código QR de un solo uso
/// para enlazar otro dispositivo (celular, tablet o computadora).
class DialogoEnlazarDispositivo extends ConsumerStatefulWidget {
  const DialogoEnlazarDispositivo({super.key});

  @override
  ConsumerState<DialogoEnlazarDispositivo> createState() =>
      _DialogoEnlazarDispositivoState();
}

class _DialogoEnlazarDispositivoState
    extends ConsumerState<DialogoEnlazarDispositivo> {
  String _rolDestino = 'recepcion';
  bool _generando = false;
  int _solicitudId = 0;
  String? _error;
  ({EnlaceEntrada enlace, String expiraEnIso, String rol})? _qr;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _generar());
  }

  Future<void> _generar() async {
    final idActual = ++_solicitudId;
    final rolActual = _rolDestino;
    setState(() {
      _generando = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(controladorDoyangProvider.notifier)
          .generarQrDispositivo(rolDestino: rolActual);
      if (!mounted || idActual != _solicitudId) return;
      setState(() {
        _qr = res;
        _generando = false;
      });
    } on Object catch (e) {
      if (!mounted || idActual != _solicitudId) return;
      setState(() {
        _error = mensajeDeError(e);
        _generando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final enlaceTexto = _qr?.enlace.aTexto() ?? '';
    return AlertDialog(
      scrollable: true,
      title: const Text('Enlazar otro dispositivo (QR)'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Escanea este código desde tu otro celular, tablet o computadora '
              'en "Iniciar sesión → Iniciar con QR".',
              style: TipografiaDoyang.cuerpo(),
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: const Text('Recepción / Caja'),
                  selected: _rolDestino == 'recepcion',
                  onSelected: (_) {
                    setState(() => _rolDestino = 'recepcion');
                    _generar();
                  },
                ),
                ChoiceChip(
                  label: const Text('Dueño (acceso total)'),
                  selected: _rolDestino == 'dueno',
                  onSelected: (_) {
                    setState(() => _rolDestino = 'dueno');
                    _generar();
                  },
                ),
              ],
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            if (_generando)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Text(
                _error!,
                style: TipografiaDoyang.celda(color: ColoresDoyang.selloHong),
              )
            else if (_qr != null) ...<Widget>[
              Center(
                child: CodigoQrDoyang(
                  key: const Key('qr-dispositivo-codigo'),
                  datos: enlaceTexto,
                  tamano: 210,
                ),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              SelectableText(
                enlaceTexto,
                style: TipografiaDoyang.metadato(),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: enlaceTexto));
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copiar enlace QR'),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        FilledButton(
          key: const Key('btn-regenerar-qr-dispositivo'),
          onPressed: _generando ? null : _generar,
          child: const Text('Nuevo QR'),
        ),
      ],
    );
  }
}
