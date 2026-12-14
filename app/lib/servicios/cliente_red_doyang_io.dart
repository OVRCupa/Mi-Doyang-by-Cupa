import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<({int estado, Map<String, dynamic> json})> pedirJson(
  String metodo,
  String url, {
  String? token,
  Map<String, dynamic>? cuerpo,
  required Duration espera,
}) async {
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    return await () async {
      final req = await cliente.openUrl(metodo, Uri.parse(url));
      req.headers.set('Accept', 'application/json');
      // La sesión nunca se manda a otra dirección.
      req.followRedirects = false;
      if (token != null && token.isNotEmpty) {
        req.headers.set('Authorization', 'Bearer $token');
      }
      if (cuerpo != null) {
        req.headers.set('Content-Type', 'application/json; charset=utf-8');
        req.add(utf8.encode(jsonEncode(cuerpo)));
      }
      final res = await req.close();
      final texto = await res.transform(utf8.decoder).join();
      return (estado: res.statusCode, json: leerObjetoJson(texto));
    }()
        // Cuenta también la descarga: si la red se queda a medias, no se
        // queda esperando para siempre.
        .timeout(espera);
  } finally {
    cliente.close(force: true);
  }
}

Map<String, dynamic> leerObjetoJson(String texto) {
  try {
    final d = jsonDecode(texto);
    return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
  } on FormatException {
    return <String, dynamic>{};
  }
}
