import 'dart:convert';
import 'dart:io';

Future<({int estado, Map<String, dynamic> json})> pedirJson(
  String metodo,
  String url, {
  String? token,
  Map<String, dynamic>? cuerpo,
}) async {
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    final req = await cliente
        .openUrl(metodo, Uri.parse(url))
        .timeout(const Duration(seconds: 8));
    req.headers.set('Accept', 'application/json');
    if (token != null && token.isNotEmpty) {
      req.headers.set('Authorization', 'Bearer $token');
    }
    if (cuerpo != null) {
      req.headers.set('Content-Type', 'application/json; charset=utf-8');
      req.add(utf8.encode(jsonEncode(cuerpo)));
    }
    final res = await req.close().timeout(const Duration(seconds: 15));
    final texto = await res.transform(utf8.decoder).join();
    Map<String, dynamic> json = <String, dynamic>{};
    if (texto.trim().isNotEmpty) {
      try {
        final d = jsonDecode(texto);
        if (d is Map) json = Map<String, dynamic>.from(d);
      } on FormatException {
        // Respuesta que no es JSON: se trata como error sin mensaje.
      }
    }
    return (estado: res.statusCode, json: json);
  } finally {
    cliente.close(force: true);
  }
}
