import 'dart:js_interop';

@JS('window.open')
external JSObject? _jsWindowOpen(JSString url, JSString target);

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
