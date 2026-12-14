import 'dart:convert';
import 'dart:js_interop';

@JS('fetch')
external JSPromise<_Respuesta> _fetch(JSString url, _Opciones opciones);

@JS('AbortSignal.timeout')
external JSObject _avisoDeTiempo(int milisegundos);

extension type _Opciones._(JSObject _) implements JSObject {
  external factory _Opciones({
    JSString method,
    JSObject headers,
    JSString? body,
    JSObject signal,
    JSString redirect,
  });
}

extension type _Respuesta._(JSObject _) implements JSObject {
  external int get status;
  external JSPromise<JSString> text();
}

/// La app instalada en Windows es la versión web dentro de Electron: habla con
/// el servidor de la academia con `fetch`.
Future<({int estado, Map<String, dynamic> json})> pedirJson(
  String metodo,
  String url, {
  String? token,
  Map<String, dynamic>? cuerpo,
  required Duration espera,
}) async {
  final encabezados = <String, String>{
    'Accept': 'application/json',
    if (cuerpo != null) 'Content-Type': 'application/json',
    if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
  };
  final senal = _avisoDeTiempo(espera.inMilliseconds);
  final opciones = cuerpo == null
      ? _Opciones(
          method: metodo.toJS,
          headers: encabezados.jsify()! as JSObject,
          signal: senal,
          redirect: 'error'.toJS,
        )
      : _Opciones(
          method: metodo.toJS,
          headers: encabezados.jsify()! as JSObject,
          body: jsonEncode(cuerpo).toJS,
          signal: senal,
          redirect: 'error'.toJS,
        );
  final res = await _fetch(url.toJS, opciones).toDart;
  final texto = (await res.text().toDart).toDart;
  Map<String, dynamic> json = <String, dynamic>{};
  try {
    final d = jsonDecode(texto);
    if (d is Map) json = Map<String, dynamic>.from(d);
  } on FormatException {
    // No es JSON: quien llama decide qué decir.
  }
  return (estado: res.status, json: json);
}
