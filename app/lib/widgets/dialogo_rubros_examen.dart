import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../theme/tema_doyang.dart';

/// 13 · Ventana "Rubros que se califican" + "Promedio mínimo para aprobar".
Future<({List<SeccionExamen> rubrosActivos, double minima})?>
    mostrarDialogoRubrosExamen(
  BuildContext context, {
  required String tituloExamen,
  required List<SeccionExamen> rubrosIniciales,
  required double minimaInicial,
  Set<SeccionExamen> rubrosConCalificaciones = const <SeccionExamen>{},
}) =>
        showDialog<({List<SeccionExamen> rubrosActivos, double minima})>(
          context: context,
          builder: (_) => _DialogoRubrosExamen(
            tituloExamen: tituloExamen,
            rubrosIniciales: rubrosIniciales,
            minimaInicial: minimaInicial,
            rubrosConCalificaciones: rubrosConCalificaciones,
          ),
        );

class _DialogoRubrosExamen extends StatefulWidget {
  final String tituloExamen;
  final List<SeccionExamen> rubrosIniciales;
  final double minimaInicial;
  final Set<SeccionExamen> rubrosConCalificaciones;

  const _DialogoRubrosExamen({
    required this.tituloExamen,
    required this.rubrosIniciales,
    required this.minimaInicial,
    required this.rubrosConCalificaciones,
  });

  @override
  State<_DialogoRubrosExamen> createState() => _DialogoRubrosExamenState();
}

class _DialogoRubrosExamenState extends State<_DialogoRubrosExamen> {
  late final Set<SeccionExamen> _activos = Set<SeccionExamen>.from(
    widget.rubrosIniciales.isEmpty
        ? SeccionExamen.values
        : widget.rubrosIniciales,
  );
  late final _minimaCtrl = TextEditingController(
    text: widget.minimaInicial.toStringAsFixed(1),
  );
  String? _error;

  @override
  void dispose() {
    _minimaCtrl.dispose();
    super.dispose();
  }

  Future<void> _alternar(SeccionExamen s, bool encender) async {
    if (!encender && _activos.length <= 1 && _activos.contains(s)) {
      setState(() {
        _error = 'No puedes apagar todos los rubros; deja al menos uno activo.';
      });
      return;
    }
    if (!encender && widget.rubrosConCalificaciones.contains(s)) {
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('¿Apagar ${s.nombre}?'),
          content: const Text(
            'Ya hay alumnos calificados en este rubro. Si lo apagas, no contará en el promedio.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Apagar rubro'),
            ),
          ],
        ),
      );
      if (confirmar != true) return;
    }
    setState(() {
      _error = null;
      if (encender) {
        _activos.add(s);
      } else {
        _activos.remove(s);
      }
    });
  }

  void _guardar() {
    if (_activos.isEmpty) {
      setState(() => _error = 'Activa al menos un rubro para calificar.');
      return;
    }
    final min = double.tryParse(_minimaCtrl.text.trim().replaceAll(',', '.'));
    if (min == null || min < 0 || min > 10) {
      setState(() => _error = 'Escribe una mínima válida entre 0 y 10.');
      return;
    }
    final ordenados = <SeccionExamen>[
      for (final s in SeccionExamen.values)
        if (_activos.contains(s)) s,
    ];
    Navigator.of(context).pop((rubrosActivos: ordenados, minima: min));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rubros que se califican'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (widget.tituloExamen.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    widget.tituloExamen,
                    style: TipografiaDoyang.metadato(),
                  ),
                ),
              for (final s in SeccionExamen.values)
                SwitchListTile(
                  key: Key('switch-rubro-${s.clave}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.nombre),
                  subtitle: Text(s.descripcion),
                  value: _activos.contains(s),
                  onChanged: (v) => _alternar(s, v),
                ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('input-minima-rubros'),
                controller: _minimaCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Promedio mínimo para aprobar',
                  helperText: 'Se calcula solo con los rubros activos',
                ),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TipografiaDoyang.metadato(
                    color: ColoresDoyang.selloHong,
                    peso: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn-guardar-rubros'),
          onPressed: _guardar,
          child: const Text('Guardar rubros'),
        ),
      ],
    );
  }
}
