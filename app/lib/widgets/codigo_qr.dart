import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../theme/tema_doyang.dart';

/// Dibuja un QR (negro sobre blanco, con margen) para que la cámara de la
/// tablet lo lea fácil desde la pantalla de la computadora.
class CodigoQrDoyang extends StatelessWidget {
  final String datos;
  final double tamano;
  final String etiquetaAccesible;

  const CodigoQrDoyang({
    super.key,
    required this.datos,
    this.tamano = 260,
    this.etiquetaAccesible = 'Código QR',
  });

  @override
  Widget build(BuildContext context) {
    final imagen = QrImage(
      QrCode(
        payload: QrPayload.fromString(datos),
        errorCorrectLevel: QrErrorCorrectLevel.medium,
      ),
    );
    return Semantics(
      label: etiquetaAccesible,
      image: true,
      child: Container(
        width: tamano,
        height: tamano,
        color: ColoresDoyang.superficieTatami,
        padding: EdgeInsets.all(tamano * 0.06),
        child: CustomPaint(painter: _PintorQr(imagen)),
      ),
    );
  }
}

class _PintorQr extends CustomPainter {
  final QrImage imagen;

  _PintorQr(this.imagen);

  @override
  void paint(Canvas canvas, Size size) {
    final n = imagen.moduleCount;
    final lado = size.shortestSide / n;
    final pintura = Paint()
      ..color = ColoresDoyang.logoTextoOscuro
      ..isAntiAlias = false;
    for (var fila = 0; fila < n; fila++) {
      for (var col = 0; col < n; col++) {
        if (imagen.isDark(fila, col)) {
          canvas.drawRect(
            Rect.fromLTWH(col * lado, fila * lado, lado + 0.5, lado + 0.5),
            pintura,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PintorQr viejo) => !identical(viejo.imagen, imagen);
}
