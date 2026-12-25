import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

bool get hayLectorQr =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Abre la cámara y regresa el texto del primer QR que lea.
Future<String?> leerQrConCamara(BuildContext context) => showDialog<String>(
      context: context,
      builder: (_) => const _DialogoLectorQr(),
    );

class _DialogoLectorQr extends StatefulWidget {
  const _DialogoLectorQr();

  @override
  State<_DialogoLectorQr> createState() => _DialogoLectorQrState();
}

class _DialogoLectorQrState extends State<_DialogoLectorQr> {
  final _camara = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
  );
  bool _leido = false;

  @override
  void dispose() {
    _camara.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Escanear QR'),
        content: SizedBox(
          width: 320,
          height: 320,
          child: MobileScanner(
            controller: _camara,
            onDetect: (captura) {
              final texto = captura.barcodes.firstOrNull?.rawValue;
              if (texto == null || _leido) return;
              _leido = true;
              Navigator.of(context).pop(texto);
            },
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      );
}
