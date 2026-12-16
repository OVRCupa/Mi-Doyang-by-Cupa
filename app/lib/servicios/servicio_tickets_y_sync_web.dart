import 'dart:js_interop';

import 'package:mi_doyang_core/mi_doyang_core.dart';

@JS('window.open')
external JSObject? _jsWindowOpen(JSString url, JSString target);

Future<String> guardarComprobanteHtmlImpl({
  required TicketPago ticket,
  required AcademiaConfig academia,
  String? nombreTutor,
  String? nombreAlumno,
  String? nombreCajero,
}) async {
  final html = generarComprobanteHtmlImprimible(
    ticket: ticket,
    academia: academia,
    nombreTutor: nombreTutor,
    nombreAlumno: nombreAlumno,
    nombreCajero: nombreCajero,
  );
  try {
    final dataUri =
        'data:text/html;charset=utf-8,${Uri.encodeComponent(html)}';
    _jsWindowOpen(dataUri.toJS, '_blank'.toJS);
  } on Object {
    // Entorno sin ventana emergente disponible.
  }
  return '${ticket.folio}.html (abierto para impresión)';
}

Future<String> guardarComprobanteEscPosImpl({
  required TicketPago ticket,
  required AcademiaConfig academia,
  int anchoColumnas = 48,
}) async {
  generarBytesEscPosTicket(
    ticket: ticket,
    academia: academia,
    anchoColumnas: anchoColumnas,
  );
  return '${ticket.folio}_${anchoColumnas}col.escpos.bin (generado en memoria)';
}
