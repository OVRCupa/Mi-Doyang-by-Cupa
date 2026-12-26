import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../pantallas/pantalla_inicio_doyang.dart'
    show parsearMontoMxnACentavosSeguro;
import '../theme/belt_widget.dart';
import '../theme/tema_doyang.dart';

/// Punto 4 · Recepción > Exámenes:
/// Permite configurar un precio único para cualquier examen o un precio por
/// cada grado que recibe el alumno al aprobar (Kup / Poom / Dan).
class SeccionPrecioExamenesDoyang extends StatefulWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;

  const SeccionPrecioExamenesDoyang({
    super.key,
    required this.estado,
    required this.ctrl,
  });

  @override
  State<SeccionPrecioExamenesDoyang> createState() =>
      _SeccionPrecioExamenesDoyangState();
}

class _SeccionPrecioExamenesDoyangState
    extends State<SeccionPrecioExamenesDoyang> {
  late bool _porGrado;
  late TextEditingController _precioUnicoCtrl;
  String _categoria = 'kup';
  bool _verTodosGrados = false;
  late Map<String, int> _preciosEditados;
  String? _error;

  @override
  void initState() {
    super.initState();
    final acad = widget.estado.motor.academia;
    _porGrado = acad.precioUnicoExamenCentavosOpcional == null;
    final unico = acad.precioUnicoExamenCentavosOpcional ?? 45000;
    _precioUnicoCtrl = TextEditingController(
      text: (unico / 100).toStringAsFixed(2),
    );
    _preciosEditados = <String, int>{
      for (final g in widget.estado.motor.grados) g.id: g.costoExamenCentavos,
    };
  }

  @override
  void didUpdateWidget(covariant SeccionPrecioExamenesDoyang oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldAcad = oldWidget.estado.motor.academia;
    final newAcad = widget.estado.motor.academia;
    if (oldAcad.precioUnicoExamenCentavosOpcional !=
        newAcad.precioUnicoExamenCentavosOpcional) {
      _porGrado = newAcad.precioUnicoExamenCentavosOpcional == null;
      if (newAcad.precioUnicoExamenCentavosOpcional != null) {
        _precioUnicoCtrl.text =
            (newAcad.precioUnicoExamenCentavosOpcional! / 100)
                .toStringAsFixed(2);
      }
    }
    if (oldWidget.estado.motor.grados != widget.estado.motor.grados) {
      _preciosEditados = <String, int>{
        for (final g in widget.estado.motor.grados) g.id: g.costoExamenCentavos,
      };
    }
  }

  @override
  void dispose() {
    _precioUnicoCtrl.dispose();
    super.dispose();
  }

  List<GradoCinta> _gradosDeCategoria(List<GradoCinta> todos) {
    return todos.where((g) {
      final c = g.codigo.toLowerCase();
      if (_categoria == 'poom') return c.contains('poom');
      if (_categoria == 'dan') return c.contains('dan');
      return !c.contains('poom') && !c.contains('dan');
    }).toList();
  }

  Future<void> _editarPrecioGrado(GradoCinta grado) async {
    final actual = _preciosEditados[grado.id] ?? grado.costoExamenCentavos;
    final ctrlMonto = TextEditingController(
      text: (actual / 100).toStringAsFixed(2),
    );
    var aplicarTodosKups = false;
    final esKup = !grado.codigo.toLowerCase().contains('poom') &&
        !grado.codigo.toLowerCase().contains('dan');

    final guardado = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Container(
          margin: const EdgeInsets.only(top: 24),
          padding: EdgeInsets.fromLTRB(
            18,
            16,
            18,
            18 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          decoration: const BoxDecoration(
            color: ColoresDoyang.superficieTatami,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'PRECIO DEL GRADO',
                      style: TipografiaDoyang.tituloSeccion(
                        color: ColoresDoyang.tintaCinturonNegro,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  BeltWidget(
                    grado: grado,
                    compacto: true,
                    mostrarEtiqueta: false,
                    minimalista: true,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${grado.nombre} · ${grado.codigo} (lo recibe al aprobar)',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.tintaGrafito,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input-precio-grado-modal'),
                controller: ctrlMonto,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Precio del examen (MXN)',
                  prefixText: '\$ ',
                ),
              ),
              if (esKup) ...<Widget>[
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: aplicarTodosKups,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Usar el mismo precio en todos los kups'),
                  onChanged: (v) =>
                      setModal(() => aplicarTodosKups = v ?? false),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const Key('btn-guardar-precio-grado-modal'),
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Guardar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (guardado == true && mounted) {
      final centavos = parsearMontoMxnACentavosSeguro(ctrlMonto.text);
      if (centavos == null || centavos < 0) {
        setState(() => _error = 'Escribe un monto válido para el examen.');
        return;
      }
      setState(() {
        _error = null;
        if (aplicarTodosKups) {
          for (final g in widget.estado.motor.grados) {
            final c = g.codigo.toLowerCase();
            if (!c.contains('poom') && !c.contains('dan')) {
              _preciosEditados[g.id] = centavos;
            }
          }
        } else {
          _preciosEditados[grado.id] = centavos;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final grados = widget.estado.motor.grados;
    final kups = grados
        .where((g) =>
            !g.codigo.toLowerCase().contains('poom') &&
            !g.codigo.toLowerCase().contains('dan'))
        .toList();
    final pooms =
        grados.where((g) => g.codigo.toLowerCase().contains('poom')).toList();
    final dans =
        grados.where((g) => g.codigo.toLowerCase().contains('dan')).toList();
    final listaCategoria = _gradosDeCategoria(grados);
    final visibles =
        _verTodosGrados ? listaCategoria : listaCategoria.take(6).toList();
    final restantes = listaCategoria.length - visibles.length;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'PRECIO DE EXÁMENES',
            style: TipografiaDoyang.tituloSeccion(
              color: ColoresDoyang.tintaCinturonNegro,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: ChoiceChip(
                  key: const Key('btn-precio-examen-unico'),
                  showCheckmark: false,
                  label: const Center(child: Text('Precio único')),
                  selected: !_porGrado,
                  onSelected: (_) => setState(() => _porGrado = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  key: const Key('btn-precio-examen-por-grado'),
                  showCheckmark: false,
                  label: const Center(child: Text('Por grado')),
                  selected: _porGrado,
                  onSelected: (_) => setState(() => _porGrado = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (!_porGrado) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: ColoresDoyang.bordePiedra),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Precio de cualquier examen',
                    style: TipografiaDoyang.etiqueta(
                      color: ColoresDoyang.tintaCinturonNegro,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('input-precio-unico-examen'),
                    controller: _precioUnicoCtrl,
                    onChanged: (_) => setState(() {}),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      prefixText: '\$ ',
                      hintText: '450.00',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Se cobra igual sin importar el grado que recibe.',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Así se cobra',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.tintaGrafito,
                      peso: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final nombre in const <String>[
                    'Amarilla',
                    'Azul',
                    'Negra 1.er dan',
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Text(nombre, style: TipografiaDoyang.celda()),
                          Text(
                            formatearMxn(
                              parsearMontoMxnACentavosSeguro(
                                    _precioUnicoCtrl.text,
                                  ) ??
                                  0,
                            ),
                            style: TipografiaDoyang.dinero(tamano: 14),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('btn-guardar-precio-unico-examen'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
              ),
              onPressed: () {
                final centavos =
                    parsearMontoMxnACentavosSeguro(_precioUnicoCtrl.text);
                if (centavos == null || centavos < 0) {
                  setState(() => _error = 'Escribe un monto válido.');
                  return;
                }
                setState(() => _error = null);
                widget.ctrl.guardarPrecioUnicoExamen(centavos);
              },
              child: const Text('Guardar precio'),
            ),
          ] else ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: ChoiceChip(
                    label: Center(child: Text('Kup · ${kups.length}')),
                    selected: _categoria == 'kup',
                    onSelected: (_) => setState(() {
                      _categoria = 'kup';
                      _verTodosGrados = false;
                    }),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: ChoiceChip(
                    label: Center(child: Text('Poom · ${pooms.length}')),
                    selected: _categoria == 'poom',
                    onSelected: (_) => setState(() {
                      _categoria = 'poom';
                      _verTodosGrados = false;
                    }),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: ChoiceChip(
                    label: Center(child: Text('Dan · ${dans.length}')),
                    selected: _categoria == 'dan',
                    onSelected: (_) => setState(() {
                      _categoria = 'dan';
                      _verTodosGrados = false;
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: ColoresDoyang.bordePiedra),
              ),
              child: Column(
                children: <Widget>[
                  for (var i = 0; i < visibles.length; i++) ...<Widget>[
                    if (i > 0)
                      const Divider(height: 1, color: ColoresDoyang.bordePiedra),
                    _FilaPrecioGrado(
                      grado: visibles[i],
                      precioCentavos: _preciosEditados[visibles[i].id] ??
                          visibles[i].costoExamenCentavos,
                      onTap: () => _editarPrecioGrado(visibles[i]),
                    ),
                  ],
                  if (restantes > 0) ...<Widget>[
                    const Divider(height: 1, color: ColoresDoyang.bordePiedra),
                    TextButton(
                      onPressed: () => setState(() => _verTodosGrados = true),
                      child: Text('$restantes grados más · Ver todos'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Precios en MXN. Toca un grado para cambiar su precio.',
              style: TipografiaDoyang.metadato(color: ColoresDoyang.tintaGrafito),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('btn-guardar-precios-por-grado'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
              ),
              onPressed: () =>
                  widget.ctrl.guardarPreciosExamenPorGrado(_preciosEditados),
              child: const Text('Guardar precios'),
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TipografiaDoyang.metadato(color: ColoresDoyang.selloHong),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilaPrecioGrado extends StatelessWidget {
  final GradoCinta grado;
  final int precioCentavos;
  final VoidCallback onTap;

  const _FilaPrecioGrado({
    required this.grado,
    required this.precioCentavos,
    required this.onTap,
  });

  Color _hexAColor(String hex) {
    final limpio = hex.replaceFirst('#', '');
    final valor = int.tryParse(limpio, radix: 16);
    if (valor == null) return ColoresDoyang.tintaCinturonNegro;
    return Color(limpio.length <= 6 ? (0xFF000000 | valor) : valor);
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = _hexAColor(grado.colorBaseHex);
    final puntaHex = grado.colorPuntaHex;
    final precioSinMxn =
        formatearMxn(precioCentavos).replaceAll(RegExp(r'\s*MXN$'), '');

    // Con su propio Material el toque se ve; la tarjeta blanca lo tapaba.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              Container(
                width: 30,
                height: 10,
                decoration: BoxDecoration(
                  color: baseColor,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                    color: ColoresDoyang.bordePiedra,
                    width: 0.8,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: puntaHex == null || puntaHex.isEmpty
                    ? null
                    : Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          width: 9,
                          height: 10,
                          color: _hexAColor(puntaHex),
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      grado.codigo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.celda(peso: FontWeight.w700),
                    ),
                    Text(
                      grado.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.tintaGrafito,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                precioSinMxn,
                style: TipografiaDoyang.dinero(tamano: 14),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: ColoresDoyang.tintaGrafito,
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
