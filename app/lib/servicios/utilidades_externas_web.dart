import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'utilidades_externas.dart' show ArchivoSeleccionado;

@JS('window.open')
external JSObject? _jsWindowOpen(JSString url, JSString target);

@JS('document.createElement')
external _JSElement _jsCreateElement(JSString tag);

@JS('window')
external _JSWindow get _jsWindow;

extension type _JSWindow(JSObject _) implements JSObject {
  external set onfocus(JSFunction? fn);
}

extension type _JSElement(JSObject _) implements JSObject {
  external set href(JSString value);
  external set download(JSString value);
  external set type(JSString value);
  external set accept(JSString value);
  external set onchange(JSFunction? fn);
  external set oncancel(JSFunction? fn);
  external _JSFileList? get files;
  external void click();
}

extension type _JSFileList(JSObject _) implements JSObject {
  external int get length;
  external _JSFile item(int index);
}

extension type _JSFile(JSObject _) implements JSObject {
  external String get name;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

Future<bool> abrirEnlaceExternoImpl(String url) async {
  try {
    _jsWindowOpen(url.toJS, '_blank'.toJS);
    return true;
  } on Object {
    return false;
  }
}

Future<String> descargarTextoHttpImpl(String url) async {
  throw UnsupportedError(
    'En navegador, exporta la hoja como CSV y pégala en el cuadro.',
  );
}

Future<String?> leerArchivoBase64Impl(String ruta) async {
  throw UnsupportedError(
    'En navegador, pega el código Base64 o carga el logo desde la app de Windows/Android.',
  );
}

Future<String> descargarArchivoBinarioImpl(
  String nombreArchivo,
  Uint8List bytes, {
  String mimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
}) async {
  final b64 = base64Encode(bytes);
  final dataUri = 'data:$mimeType;base64,$b64';
  final enlace = _jsCreateElement('a'.toJS);
  enlace.href = dataUri.toJS;
  enlace.download = nombreArchivo.toJS;
  enlace.click();
  return nombreArchivo;
}

Future<ArchivoSeleccionado?> seleccionarArchivoExcelOCsvImpl() async {
  final completer = Completer<ArchivoSeleccionado?>();
  final input = _jsCreateElement('input'.toJS);
  input.type = 'file'.toJS;
  input.accept = '.xlsx,.csv'.toJS;

  void cancelarSiVacio() {
    _jsWindow.onfocus = null;
    if (!completer.isCompleted) completer.complete(null);
  }

  input.oncancel = ((JSAny? _) {
    cancelarSiVacio();
  }).toJS;

  _jsWindow.onfocus = ((JSAny? _) {
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      final files = input.files;
      if ((files == null || files.length == 0) && !completer.isCompleted) {
        cancelarSiVacio();
      }
    });
  }).toJS;

  input.onchange = ((JSAny? _) {
    _jsWindow.onfocus = null;
    final files = input.files;
    if (files == null || files.length == 0) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final file = files.item(0);
    file.arrayBuffer().toDart.then((buf) {
      if (!completer.isCompleted) {
        completer.complete(
          ArchivoSeleccionado(
            nombre: file.name,
            bytes: buf.toDart.asUint8List(),
          ),
        );
      }
    }).catchError((Object e) {
      if (!completer.isCompleted) completer.completeError(e);
    });
  }).toJS;
  input.click();
  return completer.future;
}
