import 'dart:io';
import 'dart:typed_data';

import 'package:mi_doyang_core/mi_doyang_core.dart';

import 'generador_pdf_ticket.dart';
import 'utilidades_externas.dart' show descargarArchivoBinario;

Directory _carpetaTickets() {
  final base = Platform.environment['LOCALAPPDATA'] ??
      Platform.environment['APPDATA'] ??
      Directory.systemTemp.path;
  return Directory(
    '$base${Platform.pathSeparator}MiDoyangByCupa${Platform.pathSeparator}tickets',
  );
}

Future<String> guardarComprobanteHtmlImpl({
  required TicketPago ticket,
  required AcademiaConfig academia,
  String? nombreTutor,
  String? nombreAlumno,
  String? nombreCajero,
}) async {
  if (Platform.isAndroid || Platform.isIOS) {
    // En el celular se abre el menú del sistema con el PDF: de ahí se imprime,
    // se guarda o se manda.
    await GeneradorPdfTicket.compartirPdf(
      ticket: ticket,
      academia: academia,
      nombreTutor: nombreTutor ?? '',
      nombreAlumno: nombreAlumno ?? '',
    );
    return 'Comprobante ${ticket.folio} en PDF listo para imprimir o guardar.';
  }
  final dir = _carpetaTickets();
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final nombreSeguro = ticket.folio.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  final archivo =
      File('${dir.path}${Platform.pathSeparator}$nombreSeguro.html');
  final html = generarComprobanteHtmlImprimible(
    ticket: ticket,
    academia: academia,
    nombreTutor: nombreTutor,
    nombreAlumno: nombreAlumno,
    nombreCajero: nombreCajero,
  );
  await archivo.writeAsString(html, flush: true);
  return 'Comprobante guardado: ${archivo.path}';
}

Future<String> guardarComprobanteEscPosImpl({
  required TicketPago ticket,
  required AcademiaConfig academia,
  int anchoColumnas = 48,
}) async {
  final bytes = generarBytesEscPosTicket(
    ticket: ticket,
    academia: academia,
    anchoColumnas: anchoColumnas,
  );
  if (Platform.isAndroid || Platform.isIOS) {
    final nombre =
        '${ticket.folio.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}_${anchoColumnas}col.escpos.bin';
    await descargarArchivoBinario(
      nombre,
      Uint8List.fromList(bytes),
      mimeType: 'application/octet-stream',
    );
    return 'Archivo para impresora térmica listo: $nombre';
  }
  final dir = _carpetaTickets();
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final nombreSeguro = ticket.folio.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  final archivo = File(
    '${dir.path}${Platform.pathSeparator}${nombreSeguro}_${anchoColumnas}col.escpos.bin',
  );
  await archivo.writeAsBytes(bytes, flush: true);
  return 'Archivo para impresora térmica guardado: ${archivo.path}';
}
