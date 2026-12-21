import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../pantallas/pantalla_inicio_doyang.dart' show parsearMontoMxnACentavosSeguro;
import '../theme/tema_doyang.dart';
import 'campo_fecha_calendario.dart';

String etiquetaCategoriaEquipo(CategoriaEquipo c) => switch (c) {
      CategoriaEquipo.dobok => 'Dobok',
      CategoriaEquipo.peto => 'Peto',
      CategoriaEquipo.casco => 'Casco',
      CategoriaEquipo.espinilleras => 'Espinilleras',
      CategoriaEquipo.antebraceras => 'Antebraceras',
      CategoriaEquipo.bucal => 'Bucal',
      CategoriaEquipo.cinta => 'Cinta',
      CategoriaEquipo.otro => 'Otro',
    };

String _montoEditable(int centavos) =>
    (centavos / 100).toStringAsFixed(centavos % 100 == 0 ? 0 : 2);

/// El monto escrito en centavos; acepta 0 (artículo o torneo sin costo).
int? _montoOCero(String texto) {
  final limpio = texto.trim().replaceAll(RegExp(r'[\$,\s]'), '');
  return double.tryParse(limpio) == 0 ? 0 : parsearMontoMxnACentavosSeguro(texto);
}

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Agrega un artículo o cambia uno que ya está.
Future<void> mostrarDialogoProducto(
  BuildContext context,
  ControladorDoyang ctrl, {
  ProductoEquipo? producto,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoProducto(ctrl: ctrl, producto: producto),
    );

class _DialogoProducto extends StatefulWidget {
  final ControladorDoyang ctrl;
  final ProductoEquipo? producto;

  const _DialogoProducto({required this.ctrl, this.producto});

  @override
  State<_DialogoProducto> createState() => _DialogoProductoState();
}

class _DialogoProductoState extends State<_DialogoProducto> {
  late final _nombre = TextEditingController(text: widget.producto?.nombre);
  late final _talla = TextEditingController(text: widget.producto?.talla);
  late final _precio = TextEditingController(
    text: widget.producto == null
        ? ''
        : _montoEditable(widget.producto!.precioCentavos),
  );
  late final _existencias =
      TextEditingController(text: widget.producto?.existencias.toString());
  late CategoriaEquipo _categoria =
      widget.producto?.categoria ?? CategoriaEquipo.dobok;
  late bool _activo = widget.producto?.activo ?? true;
  bool _guardado = false;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _talla.dispose();
    _precio.dispose();
    _existencias.dispose();
    super.dispose();
  }

  void _guardar() {
    // Un doble toque no debe guardar dos veces.
    if (_guardado) return;
    final precio = _montoOCero(_precio.text);
    final existencias = int.tryParse(_existencias.text.trim());
    if (precio == null || precio < 0) {
      setState(() => _error = 'Escribe el precio, por ejemplo 850.');
      return;
    }
    if (existencias == null || existencias < 0) {
      setState(() => _error = 'Escribe cuántas piezas tienes, por ejemplo 4.');
      return;
    }
    final error = widget.ctrl.guardarProductoEquipo(
      productoId: widget.producto?.id,
      nombre: _nombre.text,
      categoria: _categoria,
      talla: _talla.text,
      precioCentavos: precio,
      existencias: existencias,
      activo: _activo,
    );
    if (error == null) {
      _guardado = true;
      Navigator.of(context).pop();
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.producto == null ? 'Agregar artículo' : 'Editar artículo'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                key: const Key('producto-nombre'),
                controller: _nombre,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Artículo',
                  hintText: 'Peto reversible',
                ),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              DropdownButtonFormField<CategoriaEquipo>(
                initialValue: _categoria,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: <DropdownMenuItem<CategoriaEquipo>>[
                  for (final c in CategoriaEquipo.values)
                    DropdownMenuItem<CategoriaEquipo>(
                      value: c,
                      child: Text(etiquetaCategoriaEquipo(c)),
                    ),
                ],
                onChanged: (v) => setState(() => _categoria = v ?? _categoria),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('producto-talla'),
                controller: _talla,
                decoration: const InputDecoration(
                  labelText: 'Talla',
                  helperText: 'Una talla por artículo. Vacío queda como "Única".',
                ),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('producto-precio'),
                controller: _precio,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Precio (MXN)',
                  prefixText: '\$ ',
                ),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('producto-existencias'),
                controller: _existencias,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Piezas disponibles'),
              ),
              if (widget.producto != null)
                SwitchListTile(
                  key: const Key('producto-activo'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('A la venta'),
                  value: _activo,
                  onChanged: (v) => setState(() => _activo = v),
                ),
              _Aviso(_error),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('producto-guardar'),
            onPressed: _guardar,
            child: const Text('Guardar artículo'),
          ),
        ],
      );
}

/// Pide confirmar antes de cargarle un artículo a la cuenta de la familia.
Future<bool> confirmarVentaEquipo(
  BuildContext context, {
  required ProductoEquipo producto,
  required Alumno alumno,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Vender a ${alumno.nombreCompleto}?'),
        content: Text(
          '${producto.nombre}, talla ${producto.talla}: '
          '${formatearMxn(producto.precioCentavos)}. '
          'El cargo queda en su cuenta y se cobra en Caja.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirmar-venta-equipo'),
            onPressed: () {
              // Con doble toque, el segundo cerraría la pantalla de atrás.
              if (ModalRoute.of(ctx)?.isCurrent ?? false) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Cargar a su cuenta'),
          ),
        ],
      ),
    ) ??
    false;

/// Agrega un torneo o cambia uno que ya está. Regresa su id, o `null`.
Future<String?> mostrarDialogoTorneo(
  BuildContext context,
  ControladorDoyang ctrl, {
  Torneo? torneo,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _DialogoTorneo(ctrl: ctrl, torneo: torneo),
    );

class _DialogoTorneo extends StatefulWidget {
  final ControladorDoyang ctrl;
  final Torneo? torneo;

  const _DialogoTorneo({required this.ctrl, this.torneo});

  @override
  State<_DialogoTorneo> createState() => _DialogoTorneoState();
}

class _DialogoTorneoState extends State<_DialogoTorneo> {
  late final _nombre = TextEditingController(text: widget.torneo?.nombre);
  late final _sede = TextEditingController(text: widget.torneo?.sede);
  late final _fecha =
      TextEditingController(text: _escribir(widget.torneo?.fechaEventoIso));
  late final _limite = TextEditingController(
    text: _escribir(widget.torneo?.fechaLimiteInscripcionIso),
  );
  late final _cuota = TextEditingController(
    text: widget.torneo == null
        ? ''
        : _montoEditable(widget.torneo!.cuotaCentavos),
  );
  late bool _abierto = widget.torneo?.abierto ?? true;
  bool _guardado = false;
  String? _error;

  /// Con la fecha escrita como la espera el calendario: día/mes/año.
  static String _escribir(String? iso) => iso == null
      ? ''
      : iso.split('T').first.split('-').reversed.join('/');

  @override
  void dispose() {
    _nombre.dispose();
    _sede.dispose();
    _fecha.dispose();
    _limite.dispose();
    _cuota.dispose();
    super.dispose();
  }

  void _guardar() {
    if (_guardado) return;
    final fecha = CampoFechaCalendario.parsearFecha(_fecha.text);
    final limite = CampoFechaCalendario.parsearFecha(_limite.text);
    final cuota = _montoOCero(_cuota.text);
    if (fecha == null || limite == null) {
      setState(() => _error = 'Elige la fecha del torneo y la fecha límite.');
      return;
    }
    if (cuota == null || cuota < 0) {
      setState(() => _error = 'Escribe la cuota, por ejemplo 750.');
      return;
    }
    final r = widget.ctrl.guardarTorneo(
      torneoId: widget.torneo?.id,
      nombre: _nombre.text,
      sede: _sede.text,
      fechaEventoIso: _iso(fecha),
      fechaLimiteInscripcionIso: _iso(limite),
      cuotaCentavos: cuota,
      abierto: _abierto,
    );
    if (r.id != null) {
      _guardado = true;
      Navigator.of(context).pop(r.id);
    } else {
      setState(() => _error = r.error);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.torneo == null ? 'Nuevo torneo' : 'Editar torneo'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                key: const Key('torneo-nombre'),
                controller: _nombre,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nombre del torneo'),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('torneo-sede'),
                controller: _sede,
                decoration: const InputDecoration(labelText: 'Sede'),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              CampoFechaCalendario(
                campoKey: const Key('torneo-fecha'),
                controller: _fecha,
                labelText: 'Fecha del torneo (día/mes/año)',
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              CampoFechaCalendario(
                campoKey: const Key('torneo-limite'),
                controller: _limite,
                labelText: 'Límite para inscribirse (día/mes/año)',
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('torneo-cuota'),
                controller: _cuota,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Cuota por competidor (MXN)',
                  prefixText: '\$ ',
                ),
              ),
              if (widget.torneo != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Inscripciones abiertas'),
                  value: _abierto,
                  onChanged: (v) => setState(() => _abierto = v),
                ),
              _Aviso(_error),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('torneo-guardar'),
            onPressed: _guardar,
            child: const Text('Guardar torneo'),
          ),
        ],
      );
}

class _Aviso extends StatelessWidget {
  final String? texto;

  const _Aviso(this.texto);

  @override
  Widget build(BuildContext context) => texto == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: DimensionesDoyang.espacioMd),
          child: Semantics(
            liveRegion: true,
            child: Text(
              texto!,
              style: TipografiaDoyang.celda(
                color: ColoresDoyang.selloHong,
                peso: FontWeight.w600,
              ),
            ),
          ),
        );
}
