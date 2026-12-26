import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/cliente_red_doyang.dart';
import '../theme/tema_doyang.dart';
import 'codigo_qr.dart';

/// Quién puede entrar a la academia y desde qué cuenta. Solo la abre el dueño.
Future<void> mostrarCuentas(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _DialogoCuentas(),
    );

class _DialogoCuentas extends ConsumerStatefulWidget {
  const _DialogoCuentas();

  @override
  ConsumerState<_DialogoCuentas> createState() => _DialogoCuentasState();
}

class _DialogoCuentasState extends ConsumerState<_DialogoCuentas> {
  List<CuentaAcademia>? _cuentas;
  List<AparatoEnlazado> _aparatos = const <AparatoEnlazado>[];
  String? _error;
  String? _aviso;
  bool _trabajando = true;

  ControladorDoyang get _ctrl => ref.read(controladorDoyangProvider.notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _hacer(() async {}));
  }

  Future<void> _hacer(Future<void> Function() accion, {String? aviso}) async {
    setState(() {
      _trabajando = true;
      _error = null;
      _aviso = null;
    });
    try {
      await accion();
      if (!mounted) return;
      setState(() => _aviso = aviso);
      // Van aparte: el servidor de la computadora tiene aparatos y no cuentas.
      try {
        final aparatos = await _ctrl.traerAparatos();
        if (mounted) setState(() => _aparatos = aparatos);
      } on ErrorRedDoyang catch (e) {
        if (e.estado != 404) rethrow;
      }
      final lista = await _ctrl.traerCuentas();
      if (!mounted) return;
      setState(() => _cuentas = lista);
    } on Object catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e is ErrorRedDoyang && e.estado == 404
            ? 'Este servidor todavía no maneja cuentas desde la app.'
            : mensajeDeError(e),
      );
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  Future<void> _nueva() async {
    final creada = await showDialog<bool>(
      context: context,
      builder: (_) => const _DialogoNuevaCuenta(),
    );
    if (creada == true && mounted) {
      await _hacer(() async {}, aviso: 'Cuenta creada. Ya puede iniciar sesión.');
    }
  }

  Future<bool> _confirmar(String titulo, String texto, String accion) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(titulo),
          content: Text(texto),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('btn-confirmar-cuenta'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(accion),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _cerrarSesiones(CuentaAcademia c) async {
    final esDueno = c.rol == 'dueno';
    final si = await _confirmar(
      'Cerrar sesión en los aparatos',
      esDueno
          ? 'Todos los aparatos que entraron con tu cuenta o con un QR hecho desde ella '
              'saldrán, menos este. Úsalo si perdiste una tablet o un celular.'
          : 'Todos los aparatos de ${c.nombre} saldrán y tendrá que entrar otra vez.',
      'Cerrar sesiones',
    );
    if (si && mounted) {
      await _hacer(() => _ctrl.cambiarCuenta(c.id), aviso: 'Sesiones cerradas.');
    }
  }

  Future<void> _cambiarActivo(CuentaAcademia c) async {
    if (c.activo) {
      final si = await _confirmar(
        'Desactivar a ${c.nombre}',
        'Ya no podrá entrar y sus aparatos salen de la academia. Lo que registró se conserva.',
        'Desactivar',
      );
      if (!si) return;
    }
    if (!mounted) return;
    await _hacer(
      () => _ctrl.cambiarCuenta(c.id, activo: !c.activo),
      aviso: c.activo ? 'Cuenta desactivada.' : 'Cuenta activa otra vez.',
    );
  }

  Future<void> _password(CuentaAcademia c) async {
    final nueva = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoPassword(nombre: c.nombre),
    );
    if (nueva == null || !mounted) return;
    await _hacer(
      () => _ctrl.cambiarCuenta(c.id, password: nueva),
      aviso: 'Contraseña cambiada. ${c.nombre} tiene que entrar otra vez.',
    );
  }

  Future<void> _desvincular(AparatoEnlazado a) async {
    final si = await _confirmar(
      'Desvincular aparato',
      '${a.nombre} de ${a.titular} deja de ver y mandar datos a la academia. '
          'Lo que ya tenía guardado sigue en ese aparato. Para volver a entrar '
          'necesita un QR nuevo.',
      'Desvincular',
    );
    if (si && mounted) {
      await _hacer(
        () => _ctrl.desvincularAparato(a.id),
        aviso: 'Aparato desvinculado.',
      );
    }
  }

  Future<void> _passwordPropia() async {
    final listo = await showDialog<bool>(
      context: context,
      builder: (_) => const _DialogoPasswordPropia(),
    );
    if (listo == true && mounted) {
      await _hacer(
        () async {},
        aviso: 'Contraseña cambiada. Tus otros aparatos tienen que entrar otra vez.',
      );
    }
  }

  Future<void> _codigoRecuperacion() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _DialogoCodigoRecuperacion(),
    );
    if (mounted) await _hacer(() async {});
  }

  Widget _aparato(AparatoEnlazado a) {
    final rol = switch (a.rol) {
      'dueno' => 'Dueño',
      'recepcion' => 'Recepción',
      'instructor' => 'Instructor',
      'sinodal' => 'Sinodal',
      _ => 'Familia',
    };
    return Padding(
      key: Key('aparato-${a.id}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(a.titular, style: TipografiaDoyang.cuerpo(peso: FontWeight.w700)),
          Text(
            '$rol · ${a.nombre}\nEnlazado el ${fechaLegible(a.vinculadoEnIso)}',
            style: TipografiaDoyang.metadato(),
          ),
          if (a.esEste)
            Text('Es este aparato.', style: TipografiaDoyang.metadato())
          else
            TextButton(
              key: Key('btn-desvincular-${a.id}'),
              onPressed: _trabajando ? null : () => _desvincular(a),
              child: const Text('Desvincular'),
            ),
        ],
      ),
    );
  }

  Widget _cuenta(CuentaAcademia c) => Padding(
        key: Key('cuenta-${c.id}'),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(c.nombre, style: TipografiaDoyang.cuerpo(peso: FontWeight.w700)),
            Text(
              '${c.rolLegible}${c.activo ? "" : " · Desactivada"}\n${c.correo}',
              style: TipografiaDoyang.metadato(),
            ),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: <Widget>[
                if (c.activo && c.rol == 'instructor')
                  TextButton(
                    key: Key('btn-qr-cuenta-${c.id}'),
                    onPressed: _trabajando
                        ? null
                        : () => showDialog<void>(
                              context: context,
                              builder: (_) => _DialogoQrInstructor(cuenta: c),
                            ),
                    child: const Text('QR para su celular'),
                  ),
                if (c.activo)
                  TextButton(
                    key: Key('btn-cerrar-sesiones-${c.id}'),
                    onPressed: _trabajando ? null : () => _cerrarSesiones(c),
                    child: const Text('Cerrar sesiones'),
                  ),
                if (c.propia && c.rol == 'dueno') ...<Widget>[
                  TextButton(
                    key: const Key('btn-password-propia'),
                    onPressed: _trabajando ? null : _passwordPropia,
                    child: const Text('Cambiar mi contraseña'),
                  ),
                  TextButton(
                    key: const Key('btn-codigo-recuperacion'),
                    onPressed: _trabajando ? null : _codigoRecuperacion,
                    child: Text(
                      c.conRecuperacion
                          ? 'Nuevo código de recuperación'
                          : 'Crear código de recuperación',
                    ),
                  ),
                ],
                if (c.rol != 'dueno') ...<Widget>[
                  if (c.activo)
                    TextButton(
                      key: Key('btn-password-${c.id}'),
                      onPressed: _trabajando ? null : () => _password(c),
                      child: const Text('Cambiar contraseña'),
                    ),
                  TextButton(
                    key: Key('btn-activo-cuenta-${c.id}'),
                    onPressed: _trabajando ? null : () => _cambiarActivo(c),
                    child: Text(c.activo ? 'Desactivar' : 'Activar'),
                  ),
                ],
              ],
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final enlazados = _aparatos.where((a) => !a.revocado).toList();
    return AlertDialog(
        scrollable: true,
        title: const Text('Cuentas y aparatos'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Cada persona entra con su propia cuenta y ve solo lo que le toca.',
                style: TipografiaDoyang.cuerpo(),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _error!,
                    style: TipografiaDoyang.cuerpo(color: ColoresDoyang.selloHong),
                  ),
                ),
              if (_aviso != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _aviso!,
                    style: TipografiaDoyang.cuerpo(color: ColoresDoyang.jadeAprobado),
                  ),
                ),
              if (_trabajando)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(),
                ),
              for (final c in _cuentas ?? const <CuentaAcademia>[]) ...<Widget>[
                _cuenta(c),
                if (c.propia && c.rol == 'dueno' && !c.conRecuperacion)
                  Text(
                    'Crea tu código de recuperación y guárdalo en papel: si olvidas '
                    'tu contraseña, es la forma de volver a entrar.',
                    style: TipografiaDoyang.cuerpo(color: ColoresDoyang.selloHong),
                  ),
              ],
              if (enlazados.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Text(
                  'Aparatos enlazados con QR',
                  style: TipografiaDoyang.subtituloSeccion(),
                ),
                Text(
                  'Los que entraron con correo y contraseña salen con "Cerrar sesiones".',
                  style: TipografiaDoyang.metadato(),
                ),
                for (final a in enlazados) _aparato(a),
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
            key: const Key('btn-nueva-cuenta'),
            onPressed: _trabajando || _cuentas == null ? null : _nueva,
            child: const Text('Nueva cuenta'),
          ),
        ],
      );
  }
}

String? _errorPassword(String p) =>
    p.length < 12 ? 'Usa al menos 12 caracteres.' : null;

class _CampoPassword extends StatefulWidget {
  final TextEditingController controller;
  final String? error;
  final String llave;
  final String etiqueta;
  final String? ayuda;

  const _CampoPassword({
    required this.controller,
    this.error,
    this.llave = 'input-cuenta-password',
    this.etiqueta = 'Contraseña',
    this.ayuda = 'Al menos 12 caracteres. Dásela en persona.',
  });

  @override
  State<_CampoPassword> createState() => _CampoPasswordState();
}

class _CampoPasswordState extends State<_CampoPassword> {
  bool _oculta = true;

  @override
  Widget build(BuildContext context) => TextField(
        key: Key(widget.llave),
        controller: widget.controller,
        obscureText: _oculta,
        enableSuggestions: false,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: widget.etiqueta,
          helperText: widget.ayuda,
          errorMaxLines: 2,
          errorText: widget.error,
          suffixIcon: IconButton(
            tooltip: _oculta ? 'Mostrar contraseña' : 'Ocultar contraseña',
            onPressed: () => setState(() => _oculta = !_oculta),
            icon: Icon(
              _oculta ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            ),
          ),
        ),
      );
}

class _DialogoPassword extends StatefulWidget {
  final String nombre;

  const _DialogoPassword({required this.nombre});

  @override
  State<_DialogoPassword> createState() => _DialogoPasswordState();
}

class _DialogoPasswordState extends State<_DialogoPassword> {
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text('Contraseña de ${widget.nombre}'),
        content: _CampoPassword(controller: _password, error: _error),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-guardar-password'),
            onPressed: () {
              final error = _errorPassword(_password.text);
              if (error != null) {
                setState(() => _error = error);
                return;
              }
              Navigator.of(context).pop(_password.text);
            },
            child: const Text('Cambiar'),
          ),
        ],
      );
}

class _DialogoNuevaCuenta extends ConsumerStatefulWidget {
  const _DialogoNuevaCuenta();

  @override
  ConsumerState<_DialogoNuevaCuenta> createState() => _DialogoNuevaCuentaState();
}

class _DialogoNuevaCuentaState extends ConsumerState<_DialogoNuevaCuenta> {
  final _nombre = TextEditingController();
  final _correo = TextEditingController();
  final _password = TextEditingController();
  String _rol = 'recepcion';
  String? _errorNombre;
  String? _errorCorreo;
  String? _errorPass;
  String? _error;
  bool _guardando = false;

  @override
  void dispose() {
    _nombre.dispose();
    _correo.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() {
      _error = null;
      _errorNombre = _nombre.text.trim().isEmpty ? 'Escribe el nombre.' : null;
      _errorCorreo =
          RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_correo.text.trim())
              ? null
              : 'Escribe un correo válido.';
      _errorPass = _errorPassword(_password.text);
    });
    if (_errorNombre != null || _errorCorreo != null || _errorPass != null) return;
    setState(() => _guardando = true);
    try {
      await ref.read(controladorDoyangProvider.notifier).crearCuenta(
            nombre: _nombre.text.trim(),
            correo: _correo.text.trim(),
            rol: _rol,
            password: _password.text,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Nueva cuenta'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final (rol, texto) in const <(String, String)>[
                    ('recepcion', 'Recepción'),
                    ('instructor', 'Instructor'),
                  ])
                    ChoiceChip(
                      key: Key('cuenta-rol-$rol'),
                      label: Text(texto),
                      selected: _rol == rol,
                      onSelected: (_) => setState(() => _rol = rol),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _rol == 'recepcion'
                    ? 'Cobra, inscribe y organiza. No cambia precios ni nómina.'
                    : 'Pasa lista y califica exámenes. No ve dinero.',
                style: TipografiaDoyang.metadato(),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input-cuenta-nombre'),
                controller: _nombre,
                decoration:
                    InputDecoration(labelText: 'Nombre', errorText: _errorNombre),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input-cuenta-correo'),
                controller: _correo,
                keyboardType: TextInputType.emailAddress,
                decoration:
                    InputDecoration(labelText: 'Correo', errorText: _errorCorreo),
              ),
              const SizedBox(height: 12),
              _CampoPassword(controller: _password, error: _errorPass),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _error!,
                    style: TipografiaDoyang.cuerpo(color: ColoresDoyang.selloHong),
                  ),
                ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _guardando ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-crear-cuenta'),
            onPressed: _guardando ? null : _guardar,
            child: Text(_guardando ? 'Creando…' : 'Crear cuenta'),
          ),
        ],
      );
}

class _DialogoQrInstructor extends ConsumerStatefulWidget {
  final CuentaAcademia cuenta;

  const _DialogoQrInstructor({required this.cuenta});

  @override
  ConsumerState<_DialogoQrInstructor> createState() => _DialogoQrInstructorState();
}

class _DialogoQrInstructorState extends ConsumerState<_DialogoQrInstructor> {
  late Future<({EnlaceEntrada enlace, String expiraEnIso, String rol})> _qr = _pedir();

  Future<({EnlaceEntrada enlace, String expiraEnIso, String rol})> _pedir() => ref
      .read(controladorDoyangProvider.notifier)
      .generarQrDispositivo(instructorUsuarioId: widget.cuenta.id);

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text('QR de ${widget.cuenta.nombre}'),
        content: SizedBox(
          width: 360,
          child: FutureBuilder(
            future: _qr,
            builder: (context, r) {
              if (r.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (r.hasError) {
                return Text(
                  mensajeDeError(r.error!),
                  style: TipografiaDoyang.cuerpo(color: ColoresDoyang.selloHong),
                );
              }
              final texto = r.data!.enlace.aTexto();
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'En su celular: Iniciar sesión, Iniciar con QR. Sirve una vez y '
                    'vence en 5 minutos.',
                    style: TipografiaDoyang.cuerpo(),
                  ),
                  const SizedBox(height: 12),
                  Center(child: CodigoQrDoyang(datos: texto, tamano: 210)),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => Clipboard.setData(ClipboardData(text: texto)),
                    child: const Text('Copiar enlace'),
                  ),
                ],
              );
            },
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            onPressed: () => setState(() => _qr = _pedir()),
            child: const Text('Nuevo QR'),
          ),
        ],
      );
}

class _DialogoPasswordPropia extends ConsumerStatefulWidget {
  const _DialogoPasswordPropia();

  @override
  ConsumerState<_DialogoPasswordPropia> createState() =>
      _DialogoPasswordPropiaState();
}

class _DialogoPasswordPropiaState extends ConsumerState<_DialogoPasswordPropia> {
  final _actual = TextEditingController();
  final _nueva = TextEditingController();
  String? _errorActual;
  String? _errorNueva;
  String? _error;
  bool _guardando = false;

  @override
  void dispose() {
    _actual.dispose();
    _nueva.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() {
      _error = null;
      _errorActual = _actual.text.isEmpty ? 'Escribe tu contraseña actual.' : null;
      _errorNueva = _errorPassword(_nueva.text);
    });
    if (_errorActual != null || _errorNueva != null) return;
    setState(() => _guardando = true);
    try {
      await ref
          .read(controladorDoyangProvider.notifier)
          .cambiarPasswordPropia(actual: _actual.text, nueva: _nueva.text);
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Cambiar mi contraseña'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _CampoPassword(
              controller: _actual,
              error: _errorActual,
              llave: 'input-password-actual',
              etiqueta: 'Contraseña actual',
              ayuda: null,
            ),
            const SizedBox(height: 12),
            _CampoPassword(
              controller: _nueva,
              error: _errorNueva,
              llave: 'input-password-nueva',
              etiqueta: 'Contraseña nueva',
              ayuda: 'Al menos 12 caracteres.',
            ),
            if (_error != null) _TextoError(_error!),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _guardando ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-guardar-password-propia'),
            onPressed: _guardando ? null : _guardar,
            child: Text(_guardando ? 'Cambiando…' : 'Cambiar'),
          ),
        ],
      );
}

class _TextoError extends StatelessWidget {
  final String texto;

  const _TextoError(this.texto);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Semantics(
          liveRegion: true,
          child: Text(
            texto,
            style: TipografiaDoyang.cuerpo(color: ColoresDoyang.selloHong),
          ),
        ),
      );
}

class _DialogoCodigoRecuperacion extends ConsumerStatefulWidget {
  const _DialogoCodigoRecuperacion();

  @override
  ConsumerState<_DialogoCodigoRecuperacion> createState() =>
      _DialogoCodigoRecuperacionState();
}

class _DialogoCodigoRecuperacionState
    extends ConsumerState<_DialogoCodigoRecuperacion> {
  final _actual = TextEditingController();
  String? _codigo;
  String? _error;
  bool _pidiendo = false;

  @override
  void dispose() {
    _actual.dispose();
    super.dispose();
  }

  Future<void> _pedir() async {
    if (_actual.text.isEmpty) {
      setState(() => _error = 'Escribe tu contraseña actual.');
      return;
    }
    setState(() {
      _pidiendo = true;
      _error = null;
    });
    try {
      final codigo = await ref
          .read(controladorDoyangProvider.notifier)
          .crearCodigoRecuperacion(_actual.text);
      if (mounted) setState(() => _codigo = codigo);
    } on Object catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _pidiendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final codigo = _codigo;
    return AlertDialog(
      scrollable: true,
      title: const Text('Código de recuperación'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            codigo == null
                ? 'Sirve una sola vez para poner otra contraseña si olvidas la tuya. '
                    'Si ya tenías uno, el anterior deja de servir.'
                : 'Apúntalo en papel y guárdalo fuera de la academia. '
                    'No se vuelve a mostrar.',
            style: TipografiaDoyang.cuerpo(),
          ),
          const SizedBox(height: 12),
          if (codigo == null)
            _CampoPassword(
              controller: _actual,
              error: _error,
              llave: 'input-password-actual',
              etiqueta: 'Contraseña actual',
              ayuda: null,
            )
          else ...<Widget>[
            SelectableText(
              codigo,
              key: const Key('texto-codigo-recuperacion'),
              textAlign: TextAlign.center,
              style: TipografiaDoyang.dinero(tamano: 18),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: codigo)),
              child: const Text('Copiar'),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        if (codigo == null) ...<Widget>[
          TextButton(
            onPressed: _pidiendo ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-pedir-codigo'),
            onPressed: _pidiendo ? null : _pedir,
            child: Text(_pidiendo ? 'Creando…' : 'Crear código'),
          ),
        ] else
          FilledButton(
            key: const Key('btn-codigo-guardado'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Ya lo guardé'),
          ),
      ],
    );
  }
}

/// "Olvidé mi contraseña": regresa la contraseña nueva si quedó cambiada.
Future<({String correo, String password})?> mostrarRecuperarPassword(
  BuildContext context, {
  required String direccion,
  required String correo,
}) =>
    showDialog<({String correo, String password})>(
      context: context,
      builder: (_) => _DialogoRecuperar(direccion: direccion, correo: correo),
    );

class _DialogoRecuperar extends ConsumerStatefulWidget {
  final String direccion;
  final String correo;

  const _DialogoRecuperar({required this.direccion, required this.correo});

  @override
  ConsumerState<_DialogoRecuperar> createState() => _DialogoRecuperarState();
}

class _DialogoRecuperarState extends ConsumerState<_DialogoRecuperar> {
  late final _correo = TextEditingController(text: widget.correo);
  final _codigo = TextEditingController();
  final _nueva = TextEditingController();
  bool _revisado = false;
  bool _guardando = false;
  String? _error;

  String? get _errorCorreo =>
      _correo.text.trim().isEmpty ? 'Escribe tu correo.' : null;
  String? get _errorCodigo =>
      _codigo.text.trim().isEmpty ? 'Escribe el código que guardaste.' : null;

  @override
  void dispose() {
    _correo.dispose();
    _codigo.dispose();
    _nueva.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() {
      _revisado = true;
      _error = null;
    });
    if (_errorCorreo != null ||
        _errorCodigo != null ||
        _errorPassword(_nueva.text) != null) {
      return;
    }
    setState(() => _guardando = true);
    final error =
        await ref.read(controladorDoyangProvider.notifier).recuperarPassword(
              direccion: widget.direccion,
              correo: _correo.text.trim(),
              codigo: _codigo.text.trim(),
              nueva: _nueva.text,
            );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context)
          .pop((correo: _correo.text.trim(), password: _nueva.text));
      return;
    }
    setState(() {
      _guardando = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Olvidé mi contraseña'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Si eres recepción o instructor, pídele al dueño una contraseña nueva. '
              'Si eres el dueño, usa el código de recuperación que guardaste.',
              style: TipografiaDoyang.cuerpo(),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('recuperar-correo'),
              controller: _correo,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'Tu correo',
                errorText: _revisado ? _errorCorreo : null,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('recuperar-codigo'),
              controller: _codigo,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Código de recuperación',
                errorText: _revisado ? _errorCodigo : null,
              ),
            ),
            const SizedBox(height: 12),
            _CampoPassword(
              controller: _nueva,
              error: _revisado ? _errorPassword(_nueva.text) : null,
              llave: 'recuperar-nueva',
              etiqueta: 'Contraseña nueva',
              ayuda: 'Al menos 12 caracteres.',
            ),
            if (_error != null) _TextoError(_error!),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _guardando ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-recuperar'),
            onPressed: _guardando ? null : _guardar,
            child: Text(_guardando ? 'Cambiando…' : 'Cambiar y entrar'),
          ),
        ],
      );
}
