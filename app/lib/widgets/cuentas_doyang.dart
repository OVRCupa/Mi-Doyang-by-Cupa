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
      final lista = await _ctrl.traerCuentas();
      if (!mounted) return;
      setState(() {
        _cuentas = lista;
        _aviso = aviso;
      });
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
  Widget build(BuildContext context) => AlertDialog(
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
              for (final c in _cuentas ?? const <CuentaAcademia>[]) _cuenta(c),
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

String? _errorPassword(String p) =>
    p.length < 12 ? 'Usa al menos 12 caracteres.' : null;

class _CampoPassword extends StatefulWidget {
  final TextEditingController controller;
  final String? error;

  const _CampoPassword({required this.controller, this.error});

  @override
  State<_CampoPassword> createState() => _CampoPasswordState();
}

class _CampoPasswordState extends State<_CampoPassword> {
  bool _oculta = true;

  @override
  Widget build(BuildContext context) => TextField(
        key: const Key('input-cuenta-password'),
        controller: widget.controller,
        obscureText: _oculta,
        enableSuggestions: false,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: 'Contraseña',
          helperText: 'Al menos 12 caracteres. Dásela en persona.',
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
