import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../theme/tema_doyang.dart';
import 'lector_qr.dart';

typedef LecturaPase = ({String texto, bool bien});

/// Lee un QR tras otro sin cerrar. [alLeer] marca al alumno y regresa qué pasó.
///
/// En tablet y celular usa la cámara. En la computadora, un lector USB (escribe
/// el código y Enter) o el teclado.
Future<void> mostrarPaseConQr(
  BuildContext context, {
  required LecturaPase Function(String codigo) alLeer,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoPaseQr(alLeer: alLeer),
    );

class _DialogoPaseQr extends StatefulWidget {
  final LecturaPase Function(String codigo) alLeer;

  const _DialogoPaseQr({required this.alLeer});

  @override
  State<_DialogoPaseQr> createState() => _DialogoPaseQrState();
}

class _DialogoPaseQrState extends State<_DialogoPaseQr> {
  late final MobileScannerController? _camara = hayLectorQr
      ? MobileScannerController(
          detectionSpeed: DetectionSpeed.normal,
          formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
        )
      : null;
  final _codigo = TextEditingController();
  final _foco = FocusNode();
  final _lecturas = <LecturaPase>[];
  final _vistos = <String>{};

  @override
  void dispose() {
    _camara?.dispose();
    _codigo.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _leer(String codigo) {
    if (codigo.trim().isEmpty) return;
    final lectura = widget.alLeer(codigo);
    setState(() => _lecturas.insert(0, lectura));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Pase de lista con QR'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_camara != null)
                SizedBox(
                  height: 260,
                  child: MobileScanner(
                    controller: _camara,
                    onDetect: (captura) {
                      final texto = captura.barcodes.firstOrNull?.rawValue;
                      // La cámara ve el mismo QR muchas veces por segundo.
                      if (texto != null && _vistos.add(texto)) _leer(texto);
                    },
                  ),
                )
              else
                TextField(
                  key: const Key('input-pase-qr'),
                  controller: _codigo,
                  focusNode: _foco,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Código de la credencial',
                    helperText: 'Pasa el lector USB o escríbelo y presiona Enter.',
                  ),
                  onSubmitted: (texto) {
                    _codigo.clear();
                    _foco.requestFocus();
                    _leer(texto);
                  },
                ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_lecturas.isEmpty)
                      Text(
                        'Aquí aparece cada alumno que pase.',
                        style: TipografiaDoyang.metadato(),
                      ),
                    for (final l in _lecturas.take(5))
                      Text(
                        l.texto,
                        style: TipografiaDoyang.cuerpo(
                          color: l.bien
                              ? ColoresDoyang.jadeAprobado
                              : ColoresDoyang.selloHong,
                          peso: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          FilledButton(
            key: const Key('btn-terminar-pase-qr'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Terminar'),
          ),
        ],
      );
}
