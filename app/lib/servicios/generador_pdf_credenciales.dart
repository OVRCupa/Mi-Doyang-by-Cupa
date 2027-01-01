import 'dart:typed_data';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_comun.dart';

const _porHoja = 10;

/// Credenciales para imprimir y recortar: 10 por hoja carta, tamaño tarjeta.
///
/// Solo llevan nombre, grupo y QR. Sin fecha de nacimiento, teléfono ni salud:
/// una credencial se pierde.
Future<Uint8List> generarPdfCredenciales({
  required AcademiaConfig academia,
  required String grupo,
  required List<Alumno> alumnos,
}) {
  final doc = pw.Document();
  final logo = imagenPdfDesdeBase64(academia.logoBase64Opcional);
  final tinta = PdfColor.fromHex('#031D38');
  final borde = PdfColor.fromHex('#D5D0C5');

  pw.Widget tarjeta(Alumno a) => pw.Container(
        width: 86 * PdfPageFormat.mm,
        height: 49 * PdfPageFormat.mm,
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: borde, width: 0.6)),
        child: pw.Row(
          children: <pw.Widget>[
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  if (logo != null)
                    pw.Image(logo, height: 26, fit: pw.BoxFit.contain),
                  pw.Text(
                    textoPdf(academia.nombre),
                    maxLines: 2,
                    style: pw.TextStyle(fontSize: 8, color: tinta),
                  ),
                  pw.Spacer(),
                  pw.Text(
                    textoPdf(a.nombreCompleto),
                    maxLines: 3,
                    style: pw.TextStyle(
                      fontSize: 11,
                      color: tinta,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    textoPdf(grupo),
                    maxLines: 1,
                    style: pw.TextStyle(fontSize: 8, color: tinta),
                  ),
                ],
              ),
            ),
            pw.SizedBox(width: 6),
            pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: a.codigoQr,
              width: 100,
              height: 100,
            ),
          ],
        ),
      );

  for (var i = 0; i < alumnos.length; i += _porHoja) {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(18 * PdfPageFormat.mm),
        build: (_) => pw.Wrap(
          children: <pw.Widget>[
            for (final a in alumnos.skip(i).take(_porHoja)) tarjeta(a),
          ],
        ),
      ),
    );
  }
  return doc.save();
}
