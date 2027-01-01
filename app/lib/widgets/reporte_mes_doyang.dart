import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/generador_reporte_mes.dart';
import '../servicios/pdf_comun.dart';
import '../theme/tema_doyang.dart';

/// Cómo le fue a la academia en un mes. Solo el dueño.
Future<void> mostrarReporteMes(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _DialogoReporteMes(),
    );

class _DialogoReporteMes extends ConsumerStatefulWidget {
  const _DialogoReporteMes();

  @override
  ConsumerState<_DialogoReporteMes> createState() => _DialogoReporteMesState();
}

class _DialogoReporteMesState extends ConsumerState<_DialogoReporteMes> {
  String _periodo = periodoActual();

  void _mover(int meses) {
    final p = _periodo.split('-').map(int.parse).toList();
    final d = DateTime.utc(p[0], p[1] + meses);
    setState(() => _periodo = '${d.year}-${d.month.toString().padLeft(2, '0')}');
  }

  @override
  Widget build(BuildContext context) {
    final motor = ref.watch(controladorDoyangProvider).motor;
    final r = motor.reporteMes(_periodo);
    final nombre = 'Reporte-$_periodo';
    return AlertDialog(
      scrollable: true,
      title: Row(
        children: <Widget>[
          IconButton(
            key: const Key('btn-mes-anterior'),
            tooltip: 'Mes anterior',
            onPressed: () => _mover(-1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Text(
              nombreDelMes(_periodo),
              key: const Key('titulo-reporte-mes'),
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            key: const Key('btn-mes-siguiente'),
            tooltip: 'Mes siguiente',
            onPressed: _periodo == periodoActual() ? null : () => _mover(1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              r.quedoCentavos < 0 ? 'Se gastó más de lo cobrado' : 'Quedó en el mes',
              style: TipografiaDoyang.metadato(),
            ),
            Text(
              formatearMxn(r.quedoCentavos),
              key: const Key('reporte-quedo'),
              style: TipografiaDoyang.cifraKpi(
                color: r.quedoCentavos < 0
                    ? ColoresDoyang.selloHong
                    : ColoresDoyang.tintaCinturonNegro,
              ),
            ),
            for (final s in seccionesDelReporte(r)) ...<Widget>[
              const SizedBox(height: DimensionesDoyang.espacioLg),
              Text(s.titulo, style: TipografiaDoyang.etiqueta()),
              const Divider(color: ColoresDoyang.bordePiedra),
              for (final x in s.renglones)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: DimensionesDoyang.espacioXs,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(child: Text(x.concepto, style: TipografiaDoyang.celda())),
                      const SizedBox(width: DimensionesDoyang.espacioMd),
                      Text(
                        x.valor,
                        style: TipografiaDoyang.celda(peso: FontWeight.w700),
                      ),
                    ],
                  ),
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
        OutlinedButton(
          key: const Key('btn-reporte-excel'),
          onPressed: () => entregarArchivo(
            context,
            nombre: '$nombre.xlsx',
            generar: () async => generarExcelReporteMes(r),
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
          child: const Text('Excel'),
        ),
        FilledButton(
          key: const Key('btn-reporte-pdf'),
          onPressed: () => entregarArchivo(
            context,
            nombre: '$nombre.pdf',
            generar: () => generarPdfReporteMes(motor.academia, r),
          ),
          child: const Text('PDF'),
        ),
      ],
    );
  }
}
