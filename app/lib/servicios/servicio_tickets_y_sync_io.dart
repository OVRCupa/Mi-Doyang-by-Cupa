import 'dart:io';

import 'package:mi_doyang_core/mi_doyang_core.dart';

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
  return archivo.path;
}

Future<String> guardarComprobanteEscPosImpl({
  required TicketPago ticket,
  required AcademiaConfig academia,
  int anchoColumnas = 48,
}) async {
  final dir = _carpetaTickets();
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final nombreSeguro = ticket.folio.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  final archivo = File(
    '${dir.path}${Platform.pathSeparator}${nombreSeguro}_${anchoColumnas}col.escpos.bin',
  );
  final bytes = generarBytesEscPosTicket(
    ticket: ticket,
    academia: academia,
    anchoColumnas: anchoColumnas,
  );
  await archivo.writeAsBytes(bytes, flush: true);
  return archivo.path;
}
