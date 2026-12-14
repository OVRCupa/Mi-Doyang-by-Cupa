import 'dart:js_interop';

import 'puente_local.dart';

@JS('miDoyangLocal')
external _PuenteJs? get _puente;

extension type _PuenteJs._(JSObject _) implements JSObject {
  external JSPromise<JSString?> leer(JSString nombre);
  external JSPromise<JSAny?> guardar(JSString nombre, JSString texto);
  external JSPromise<JSAny?> borrar(JSString nombre);
  external JSPromise<JSAny?> apartarCopia(JSString nombre);
  external JSPromise<_ConexionJs?> conexion();
  external JSPromise<JSArray<JSString>> permitirTablets();
}

extension type _ConexionJs._(JSObject _) implements JSObject {
  external String get apiUrl;
  external String get correo;
  external String get password;
}

PuenteLocal? obtenerPuenteLocal() {
  final p = _puente;
  return p == null ? null : _PuenteElectron(p);
}

class _PuenteElectron implements PuenteLocal {
  final _PuenteJs _js;

  _PuenteElectron(this._js);

  @override
  Future<String?> leer(String nombre) async =>
      (await _js.leer(nombre.toJS).toDart)?.toDart;

  @override
  Future<void> guardar(String nombre, String texto) =>
      _js.guardar(nombre.toJS, texto.toJS).toDart;

  @override
  Future<void> borrar(String nombre) => _js.borrar(nombre.toJS).toDart;

  @override
  Future<void> apartarCopia(String nombre) =>
      _js.apartarCopia(nombre.toJS).toDart;

  @override
  Future<({String apiUrl, String correo, String password})?> conexion() async {
    final c = await _js.conexion().toDart;
    return c == null
        ? null
        : (apiUrl: c.apiUrl, correo: c.correo, password: c.password);
  }

  @override
  Future<List<String>> permitirTablets() async =>
      (await _js.permitirTablets().toDart)
          .toDart
          .map((s) => s.toDart)
          .toList();
}
