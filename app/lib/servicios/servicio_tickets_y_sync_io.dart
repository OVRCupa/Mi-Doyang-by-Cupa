import 'dart:convert';
import 'dart:io';

import 'package:mi_doyang_core/mi_doyang_core.dart';

import 'servicio_tickets_y_sync.dart';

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
          'Modo local offline: ${pendientes.length} operación(es) resguardadas en disco.',
    );
  }

  final idsCorte = pendientes.map((e) => e.id).toSet();
  final baseUrl = config.apiUrl.trim().replaceAll(RegExp(r'/+$'), '');
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 4);

  try {
    var token = (config.tokenJwt ?? '').trim();
    if (token.isEmpty) {
      final loginReq =
          await cliente.postUrl(Uri.parse('$baseUrl/api/v1/auth/login'));
      loginReq.headers.set('Content-Type', 'application/json; charset=utf-8');
      loginReq.add(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'correo': config.correo,
            'password': config.password,
          }),
        ),
      );
      final loginRes = await loginReq.close();
      final loginTexto = await loginRes.transform(utf8.decoder).join();
      if (loginRes.statusCode < 200 || loginRes.statusCode >= 300) {
        return ResultadoSyncBackend(
          sincronizados: 0,
          pendientes: motor.colaOutbox.where((e) => !e.sincronizado).length,
          servidorAlcanzado: true,
          huboErrorServidor: true,
          mensaje:
              'Autenticación rechazada en servidor (${loginRes.statusCode}). La cola local sigue protegida.',
        );
      }
      final loginJson = jsonDecode(loginTexto) as Map<String, dynamic>;
      token = (loginJson['token'] as String?) ?? '';
    }

    final syncReq =
        await cliente.postUrl(Uri.parse('$baseUrl/api/v1/sync/outbox'));
    syncReq.headers.set('Content-Type', 'application/json; charset=utf-8');
    syncReq.headers.set('Authorization', 'Bearer $token');
    syncReq.add(
      utf8.encode(
        jsonEncode(<String, dynamic>{
          'academiaId': motor.academia.id,
          'eventos': pendientes.map((e) => e.toJson()).toList(),
          'snapshot': motor.toJson(),
        }),
      ),
    );
    final syncRes = await syncReq.close();
    final syncTexto = await syncRes.transform(utf8.decoder).join();
    if (syncRes.statusCode >= 200 && syncRes.statusCode < 300) {
      final syncJson = jsonDecode(syncTexto) as Map<String, dynamic>;
      final nuevos =
          (syncJson['procesadosNuevos'] as int?) ?? pendientes.length;
      // BUG-008: Solo marcar los IDs efectivamente enviados en este corte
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
          'El servidor rechazó el lote (${syncRes.statusCode}). Los eventos siguen seguros en la cola local.',
    );
  } on Object {
    return ResultadoSyncBackend(
      sincronizados: 0,
      pendientes: motor.colaOutbox.where((e) => !e.sincronizado).length,
      servidorAlcanzado: false,
      mensaje:
          'Servidor fuera de línea: ${pendientes.length} operación(es) seguras en disco local.',
    );
  } finally {
    cliente.close();
  }
}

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
