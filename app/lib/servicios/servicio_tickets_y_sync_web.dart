import 'dart:convert';
import 'dart:js_interop';

import 'package:mi_doyang_core/mi_doyang_core.dart';

import 'servicio_tickets_y_sync.dart';

@JS('fetch')
external JSPromise<_JsResponse> _jsFetch(JSString url, _JsRequestInit init);

extension type _JsRequestInit._(JSObject _) implements JSObject {
  external factory _JsRequestInit({
    JSString method,
    JSObject headers,
    JSString body,
  });
}

extension type _JsResponse._(JSObject _) implements JSObject {
  external int get status;
  external JSPromise<JSString> text();
}

@JS('JSON.parse')
external JSObject _jsJsonParse(JSString json);

@JS('window.open')
external JSObject? _jsWindowOpen(JSString url, JSString target);

Future<ResultadoSyncBackend> sincronizarOutboxImpl(
  ConfigBackendDoyang config,
  MotorDoyang motor,
) async {
  final pendientes = motor.colaOutbox.where((e) => !e.sincronizado).toList();
  if (pendientes.isEmpty) {
    return const ResultadoSyncBackend(
      sincronizados: 0,
      pendientes: 0,
      servidorAlcanzado: true,
      mensaje: 'Todo está al día: no hay operaciones pendientes en la cola.',
    );
  }
  if (!config.estaConfigurado) {
    return ResultadoSyncBackend(
      sincronizados: 0,
      pendientes: pendientes.length,
      servidorAlcanzado: false,
      mensaje:
          'Modo local offline: ${pendientes.length} operación(es) resguardadas localmente.',
    );
  }

  final idsCorte = pendientes.map((e) => e.id).toSet();
  final baseUrl = config.apiUrl.trim().replaceAll(RegExp(r'/+$'), '');
  try {
    var token = (config.tokenJwt ?? '').trim();
    if (token.isEmpty) {
      final headersLogin = _jsJsonParse(
        '{"Content-Type":"application/json"}'.toJS,
      );
      final loginRes = await _jsFetch(
        '$baseUrl/api/v1/auth/login'.toJS,
        _JsRequestInit(
          method: 'POST'.toJS,
          headers: headersLogin,
          body: jsonEncode(<String, dynamic>{
            'correo': config.correo,
            'password': config.password,
          }).toJS,
        ),
      ).toDart;
      if (loginRes.status < 200 || loginRes.status >= 300) {
        return ResultadoSyncBackend(
          sincronizados: 0,
          pendientes: motor.colaOutbox.where((e) => !e.sincronizado).length,
          servidorAlcanzado: true,
          huboErrorServidor: true,
          mensaje:
              'Autenticación rechazada (${loginRes.status}). La cola local sigue protegida.',
        );
      }
      final textoLogin = (await loginRes.text().toDart).toDart;
      final mapaLogin = jsonDecode(textoLogin) as Map<String, dynamic>;
      token = (mapaLogin['token'] as String?) ?? '';
    }

    final headersSync = _jsJsonParse(
      jsonEncode(<String, String>{
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      }).toJS,
    );
    final syncRes = await _jsFetch(
      '$baseUrl/api/v1/sync/outbox'.toJS,
      _JsRequestInit(
        method: 'POST'.toJS,
        headers: headersSync,
        body: jsonEncode(<String, dynamic>{
          'academiaId': motor.academia.id,
          'eventos': pendientes.map((e) => e.toJson()).toList(),
          'snapshot': motor.toJson(),
        }).toJS,
      ),
    ).toDart;

    if (syncRes.status >= 200 && syncRes.status < 300) {
      final textoSync = (await syncRes.text().toDart).toDart;
      final mapaSync = jsonDecode(textoSync) as Map<String, dynamic>;
      final nuevos =
          (mapaSync['procesadosNuevos'] as int?) ?? pendientes.length;
      motor.marcarOutboxSincronizado(idsEventos: idsCorte);
      final restantes = motor.colaOutbox.where((e) => !e.sincronizado).length;
      return ResultadoSyncBackend(
        sincronizados: nuevos,
        pendientes: restantes,
        servidorAlcanzado: true,
        mensaje:
            'Sincronizado con servidor SQL: $nuevos operación(es) aplicadas.',
      );
    }

    return ResultadoSyncBackend(
      sincronizados: 0,
      pendientes: motor.colaOutbox.where((e) => !e.sincronizado).length,
      servidorAlcanzado: true,
      huboErrorServidor: true,
      mensaje:
          'Servidor respondió con código ${syncRes.status}. La cola local sigue protegida.',
    );
  } on Object {
    // BUG-008: Ante caída de red NUNCA marcar la cola como sincronizada; se conserva para reintento.
    final restantes = motor.colaOutbox.where((e) => !e.sincronizado).length;
    return ResultadoSyncBackend(
      sincronizados: 0,
      pendientes: restantes,
      servidorAlcanzado: false,
      mensaje:
          'Servidor fuera de línea: $restantes operación(es) seguras en almacenamiento local.',
    );
  }
}

Future<String> guardarComprobanteHtmlImpl({
  required TicketPago ticket,
  required AcademiaConfig academia,
}) async {
  final html = generarComprobanteHtmlImprimible(
    ticket: ticket,
    academia: academia,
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
