import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/cliente_red_doyang.dart';
import '../theme/tema_doyang.dart';
import 'codigo_qr.dart';

Future<void> mostrarDialogoConexion(BuildContext context) => showDialog<void>(
      context: context,
      builder: (context) => const DialogoConexion(),
    );

/// Dirección, correo y contraseña del servidor de la academia.
class DialogoConexion extends ConsumerStatefulWidget {
  const DialogoConexion({super.key});

  @override
  ConsumerState<DialogoConexion> createState() => _DialogoConexionState();
}

class _DialogoConexionState extends ConsumerState<DialogoConexion> {
  late final TextEditingController _direccion;
  late final TextEditingController _correo;
  final _password = TextEditingController();
  bool _probando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final actual = ref.read(conexionServidorProvider);
    _direccion = TextEditingController(text: actual.apiUrl);
    _correo = TextEditingController(text: actual.correo);
  }

  @override
  void dispose() {
    _direccion.dispose();
    _correo.dispose();
    _password.dispose();
    super.dispose();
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

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Conectar con el servidor'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'La dirección aparece en la computadora donde está prendido el '
                'servidor de la academia.',
                style: TipografiaDoyang.cuerpo(),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('conexion-direccion'),
                controller: _direccion,
                decoration: const InputDecoration(
                  labelText: 'Dirección',
                  hintText: '192.168.1.20:8097',
                ),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('conexion-correo'),
                controller: _correo,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Tu correo'),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('conexion-password'),
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Contraseña',
                  helperText: 'No se guarda: se pide cada vez que abres la app.',
                ),
                onSubmitted: (_) => _conectar(),
              ),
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
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('conexion-conectar'),
            onPressed: _probando ? null : _conectar,
            child: Text(_probando ? 'Conectando…' : 'Conectar'),
          ),
        ],
      );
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
