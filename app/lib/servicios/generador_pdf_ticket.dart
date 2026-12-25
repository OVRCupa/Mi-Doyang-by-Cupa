import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

/// Genera el comprobante de pago en formato PDF angosto (80 mm, Opción A)
/// y permite abrirlo o compartirlo por WhatsApp.
class GeneradorPdfTicket {
  static Future<Uint8List> construirBytes({
    required TicketPago ticket,
    required AcademiaConfig academia,
    required String nombreTutor,
    required String nombreAlumno,
  }) async {
    final doc = pw.Document();
    pw.MemoryImage? logoImg;
    final rawLogo = academia.logoBase64Opcional?.trim();
    if (rawLogo != null && rawLogo.isNotEmpty) {
      try {
        final limpio = rawLogo.contains(',') ? rawLogo.split(',').last : rawLogo;
        logoImg = pw.MemoryImage(base64Decode(limpio));
      } on Object {
        logoImg = null;
      }
    }

    final formato80mm = PdfPageFormat(
      80 * PdfPageFormat.mm,
      double.infinity,
      marginAll: 6 * PdfPageFormat.mm,
    );

    final metodo = ticket.metodoPago == MetodoPago.efectivo
        ? 'EFECTIVO'
        : ticket.metodoPago == MetodoPago.transferencia
            ? 'TRANSFERENCIA'
            : 'TERMINAL';

    doc.addPage(
      pw.Page(
        pageFormat: formato80mm,
        build: (ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: <pw.Widget>[
              if (logoImg != null)
                pw.Center(
                  child: pw.Image(logoImg, height: 42, fit: pw.BoxFit.contain),
                ),
              pw.SizedBox(height: 4),
              pw.Text(
                academia.nombre.toUpperCase(),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (academia.direccion.trim().isNotEmpty ||
                  academia.telefono.trim().isNotEmpty)
                pw.Text(
                  '${academia.direccion.trim()} · Tel. ${academia.telefono.trim()}',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 7.5),
                ),
              pw.SizedBox(height: 6),
              pw.Text(
                'COMPROBANTE DE PAGO',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Divider(thickness: 0.6),
              _fila('Folio', ticket.folio),
              _fila('Fecha', ticket.emitidoEnIso.replaceFirst('T', ' ').substring(0, 16)),
              _fila('Alumno', nombreAlumno),
              _fila('Tutor', nombreTutor),
              pw.Divider(thickness: 0.6),
              for (final linea in ticket.lineas)
                _fila(
                  linea.concepto,
                  formatearMxn(linea.montoAbonadoCentavos),
                ),
              pw.Divider(thickness: 0.8),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  pw.Text(
                    'TOTAL',
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    formatearMxn(ticket.totalPagadoCentavos),
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 4),
              _fila('Método', metodo),
              if (ticket.recibidoCentavosOpcional != null)
                _fila('Recibido', formatearMxn(ticket.recibidoCentavosOpcional!)),
              if (ticket.cambioCentavosOpcional != null)
                _fila('Cambio', formatearMxn(ticket.cambioCentavosOpcional!)),
              if (ticket.referenciaPagoOpcional != null &&
                  ticket.referenciaPagoOpcional!.trim().isNotEmpty)
                _fila('Referencia', ticket.referenciaPagoOpcional!.trim()),
              _fila(
                'Cobró',
                ticket.cobradoPorNombreOpcional?.trim().isNotEmpty == true
                    ? ticket.cobradoPorNombreOpcional!.trim()
                    : ticket.cajeroUsuarioId,
              ),
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(
                      color: ticket.cancelado ? PdfColors.red800 : PdfColors.green800,
                      width: 1.2,
                    ),
                  ),
                  child: pw.Text(
                    ticket.cancelado ? 'CANCELADO' : 'PAGADO',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: ticket.cancelado ? PdfColors.red800 : PdfColors.green800,
                    ),
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Text(
                'Comprobante interno de la academia.\nNo es una factura (CFDI).',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 7),
              ),
            ],
          );
        },
      ),
    );
    return doc.save();
  }

  static pw.Widget _fila(String etiqueta, String valor) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Expanded(
            flex: 4,
            child: pw.Text(etiqueta, style: const pw.TextStyle(fontSize: 8)),
          ),
          pw.Expanded(
            flex: 6,
            child: pw.Text(
              valor,
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  static Future<String?> guardarArchivo({
    required TicketPago ticket,
    required AcademiaConfig academia,
    required String nombreTutor,
    required String nombreAlumno,
  }) async {
    if (kIsWeb) return null;
    final bytes = await construirBytes(
      ticket: ticket,
      academia: academia,
      nombreTutor: nombreTutor,
      nombreAlumno: nombreAlumno,
    );
    final dir = await getTemporaryDirectory();
    final folioSeguro = ticket.folio.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final archivo = File(
      '${dir.path}${Platform.pathSeparator}Comprobante-$folioSeguro.pdf',
    );
    await archivo.writeAsBytes(bytes, flush: true);
    return archivo.path;
  }

  static Future<void> compartirPdfWhatsApp({
    required TicketPago ticket,
    required AcademiaConfig academia,
    required String nombreTutor,
    required String nombreAlumno,
    required String mensaje,
  }) =>
      compartirPdf(
        ticket: ticket,
        academia: academia,
        nombreTutor: nombreTutor,
        nombreAlumno: nombreAlumno,
        mensaje: mensaje,
      );

  static Future<void> compartirPdf({
    required TicketPago ticket,
    required AcademiaConfig academia,
    required String nombreTutor,
    required String nombreAlumno,
    String? mensaje,
  }) async {
    final ruta = await guardarArchivo(
      ticket: ticket,
      academia: academia,
      nombreTutor: nombreTutor,
      nombreAlumno: nombreAlumno,
    );
    if (ruta != null) {
      await Share.shareXFiles(
        <XFile>[XFile(ruta, mimeType: 'application/pdf')],
        text: mensaje,
      );
    }
  }
}
