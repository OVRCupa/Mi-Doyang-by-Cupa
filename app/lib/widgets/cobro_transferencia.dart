import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../theme/tema_doyang.dart';

/// Pide la referencia de una transferencia ya recibida. Regresa `null` si se
/// cancela y texto vacío si se cobra sin referencia.
Future<String?> pedirReferenciaTransferencia(
  BuildContext context, {
  required String titulo,
  required int montoCentavos,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _DialogoTransferencia(
        titulo: titulo,
        montoCentavos: montoCentavos,
      ),
    );

class _DialogoTransferencia extends StatefulWidget {
  final String titulo;
  final int montoCentavos;

  const _DialogoTransferencia({required this.titulo, required this.montoCentavos});

  @override
  State<_DialogoTransferencia> createState() => _DialogoTransferenciaState();
}

class _DialogoTransferenciaState extends State<_DialogoTransferencia> {
  final _referencia = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _referencia.dispose();
    super.dispose();
  }

  void _cobrar() {
    try {
      validarReferenciaPagoSegura(_referencia.text);
    } on ViolacionPrivacidadException {
      setState(() => _error = 'No escribas números de tarjeta. Usa la referencia del banco.');
      return;
    }
    Navigator.of(context).pop(_referencia.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Cobro por transferencia'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(widget.titulo, style: TipografiaDoyang.cuerpo()),
              Text(
                formatearMxn(widget.montoCentavos),
                style: TipografiaDoyang.cifraKpi(),
              ),
              const SizedBox(height: DimensionesDoyang.espacioSm),
              Text(
                'Confirma en tu banco que ya llegó antes de cobrar.',
                style: TipografiaDoyang.metadato(),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('input-referencia-transferencia'),
                controller: _referencia,
                autofocus: true,
                onSubmitted: (_) => _cobrar(),
                decoration: InputDecoration(
                  labelText: 'Referencia (opcional)',
                  errorText: _error,
                  errorMaxLines: 3,
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-confirmar-transferencia'),
            onPressed: _cobrar,
            child: const Text('Cobrar'),
          ),
        ],
      );
}
