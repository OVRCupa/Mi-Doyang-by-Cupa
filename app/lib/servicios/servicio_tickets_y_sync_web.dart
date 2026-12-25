import 'dart:js_interop';
import 'dart:typed_data';

import 'package:mi_doyang_core/mi_doyang_core.dart';

import 'utilidades_externas.dart' show descargarArchivoBinario;

@JS('window.open')
external JSObject? _jsWindowOpen(JSString url, JSString target);

@JS('Blob')
extension type _JSBlob._(JSObject _) implements JSObject {
  external _JSBlob(JSArray<JSString> partes, _OpcionesBlob opciones);
}

extension type _OpcionesBlob._(JSObject _) implements JSObject {
  external _OpcionesBlob({String type});
}

@JS('URL.createObjectURL')
external JSString _jsCrearUrl(_JSBlob blob);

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
  // Con `data:` el navegador y Electron abren la ventana en blanco.
  final url = _jsCrearUrl(
    _JSBlob(
      <JSString>[html.toJS].toJS,
      _OpcionesBlob(type: 'text/html;charset=utf-8'),
    ),
  );
  if (_jsWindowOpen(url, '_blank'.toJS) == null) {
    throw StateError('el navegador bloqueó la ventana del comprobante');
  }
  return 'Se abrió el comprobante ${ticket.folio}. Desde esa ventana imprímelo o '
      'guárdalo como PDF.';
}

Future<String> guardarComprobanteEscPosImpl({
  required TicketPago ticket,
  required AcademiaConfig academia,
  int anchoColumnas = 48,
}) async {
  final nombre =
      '${ticket.folio.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}_${anchoColumnas}col.escpos.bin';
  await descargarArchivoBinario(
    nombre,
    Uint8List.fromList(
      generarBytesEscPosTicket(
        ticket: ticket,
        academia: academia,
        anchoColumnas: anchoColumnas,
      ),
    ),
    mimeType: 'application/octet-stream',
  );
  return 'Se descarga el archivo para impresora térmica: $nombre';
}
