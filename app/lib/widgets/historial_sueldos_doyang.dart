import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/tema_doyang.dart';

/// Todos los pagos de una persona, del más nuevo al más viejo. Solo el dueño.
Future<void> mostrarHistorialSueldos(BuildContext context, String personalId) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoHistorial(personalId: personalId),
    );

class _DialogoHistorial extends ConsumerWidget {
  final String personalId;

  const _DialogoHistorial({required this.personalId});

  Future<void> _quitar(BuildContext context, WidgetRef ref, PagoSueldo p) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitar pago'),
        content: Text(
          'Se quita del historial el pago de ${formatearMxn(p.montoCentavos)} del '
          '${fechaLegible(p.fechaIso)}. Queda anotado en la bitácora.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-confirmar-quitar-pago'),
            style: FilledButton.styleFrom(backgroundColor: ColoresDoyang.selloHong),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (si == true) {
      ref
          .read(controladorDoyangProvider.notifier)
          .desmarcarPagoMesPersonal(pagoSueldoId: p.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final motor = ref.watch(controladorDoyangProvider).motor;
    final persona =
        motor.personalAcademia.where((p) => p.id == personalId).firstOrNull;
    final pagos = motor.pagosDePersonal(personalId)
      ..sort((a, b) => b.fechaIso.compareTo(a.fechaIso));
    final total = pagos.fold<int>(0, (s, p) => s + p.montoCentavos);
    return AlertDialog(
      title: Text('Pagos de ${persona?.nombre ?? 'esta persona'}'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              pagos.isEmpty
                  ? 'Todavía no hay pagos registrados.'
                  : '${pagos.length} ${pagos.length == 1 ? 'pago' : 'pagos'} · '
                      '${formatearMxn(total)} en total',
              style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (pagos.isNotEmpty)
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: pagos.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: ColoresDoyang.bordePiedra),
                  itemBuilder: (context, i) {
                    final p = pagos[i];
                    final mes = p.mesIsoOpcional;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  formatearMxn(p.montoCentavos),
                                  style: TipografiaDoyang.dinero(tamano: 15),
                                ),
                                Text(
                                  '${fechaLegible(p.fechaIso)} · '
                                  '${mes == null ? 'Pago extra' : 'Sueldo de $mes'}'
                                  ' · ${p.puestoSnapshot}',
                                  style: TipografiaDoyang.metadato(),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: Key('btn-quitar-pago-${p.id}'),
                            tooltip: 'Quitar pago',
                            onPressed: () => _quitar(context, ref, p),
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
