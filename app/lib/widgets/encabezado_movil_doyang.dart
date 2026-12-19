import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';

/// 14 · Encabezado común en celular (`< 600 px`) para Inicio, Recepción,
/// Integrantes, Tatami y Sinodal:
/// - Azul marino `#031D38`, alto mínimo 64 px
/// - Izquierda: logo cuadrado de la academia (40 px) o iniciales sobre blanco
/// - Centro: nombre completo en Oswald 18 px (baja a 16 px en hasta 2 líneas)
///   y debajo "Sesión de ..." en 12 px `#B8C4DA` con punto de sincronización
/// - Derecha: logo de Mi Doyang by Cupa como imagen (26 px de alto) e iconos
///   de QR y Ajustes (40 px cada uno). Debajo del nombre va solo el rol.
class EncabezadoComunMovilDoyang extends StatelessWidget {
  final String nombreAcademia;
  final String? logoBase64Opcional;
  final String etiquetaSesion;
  final bool sincronizadoOk;
  final bool mostrarQr;
  final Key? qrButtonKey;
  final String qrTooltip;
  final VoidCallback? alTocarQr;
  final bool mostrarAjustes;
  final Key? ajustesButtonKey;
  final VoidCallback? alTocarAjustes;
  final VoidCallback? alRegresar;
  final Key? regresarKey;
  final VoidCallback? alCerrarSesion;

  const EncabezadoComunMovilDoyang({
    super.key,
    required this.nombreAcademia,
    this.logoBase64Opcional,
    required this.etiquetaSesion,
    this.sincronizadoOk = true,
    this.mostrarQr = true,
    this.qrButtonKey,
    this.qrTooltip = 'Enlazar QR',
    this.alTocarQr,
    this.mostrarAjustes = true,
    this.ajustesButtonKey,
    this.alTocarAjustes,
    this.alRegresar,
    this.regresarKey,
    this.alCerrarSesion,
  });

  Uint8List? _decodificarLogo() {
    final b64 = logoBase64Opcional?.trim();
    if (b64 == null || b64.isEmpty) return null;
    try {
      final limpio = b64.contains(',') ? b64.split(',').last : b64;
      return base64Decode(limpio);
    } catch (_) {
      return null;
    }
  }

  String _iniciales() {
    final partes = nombreAcademia
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    return partes.isEmpty ? 'MD' : partes;
  }

  @override
  Widget build(BuildContext context) {
    final logoBytes = _decodificarLogo();

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (alRegresar != null) ...<Widget>[
            IconButton(
              key: regresarKey,
              tooltip: 'Regresar',
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: EdgeInsets.zero,
              color: Colors.white,
              onPressed: alRegresar,
              icon: const Icon(Icons.arrow_back_rounded, size: 22),
            ),
            const SizedBox(width: 4),
          ],
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: logoBytes != null
                ? Image.memory(
                    logoBytes,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                  )
                : Text(
                    _iniciales(),
                    style: const TextStyle(
                      fontFamily: 'Oswald',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF031D38),
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                LayoutBuilder(
                  builder: (context, c) {
                    const estilo18 = TextStyle(
                      fontFamily: 'Oswald',
                      fontSize: 18,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    );
                    final tp = TextPainter(
                      text: TextSpan(text: nombreAcademia, style: estilo18),
                      maxLines: 1,
                      textDirection: TextDirection.ltr,
                    )..layout(maxWidth: c.maxWidth);
                    final cabeEn18 = !tp.didExceedMaxLines;
                    return Text(
                      nombreAcademia,
                      maxLines: cabeEn18 ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: cabeEn18
                          ? estilo18
                          : estilo18.copyWith(fontSize: 16),
                    );
                  },
                ),
                const SizedBox(height: 2),
                Row(
                  children: <Widget>[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: sincronizadoOk
                            ? ColoresDoyang.jadeAprobado
                            : ColoresDoyang.ambarTatami,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        // 14 · Solo el rol: "Dueño", "Recepción"…
                        etiquetaSesion.replaceFirst('Sesión de ', ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          height: 1.15,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFB8C4DA),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // 14 · Logo de Mi Doyang by Cupa como imagen, más chico que el de la
          // academia pero legible.
          const SizedBox(width: 8),
          const LogoMiDoyangImagen(alto: 26),
          const SizedBox(width: 2),
          if (mostrarQr && alTocarQr != null)
            IconButton(
              key: qrButtonKey,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: EdgeInsets.zero,
              tooltip: qrTooltip,
              color: Colors.white,
              onPressed: alTocarQr,
              icon: const Icon(Icons.qr_code_2_rounded, size: 22),
            ),
          if (mostrarAjustes && alTocarAjustes != null)
            IconButton(
              key: ajustesButtonKey,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: EdgeInsets.zero,
              tooltip: 'Ajustes',
              color: Colors.white,
              onPressed: alTocarAjustes,
              icon: const Icon(Icons.settings_outlined, size: 22),
            ),
          if (alCerrarSesion != null)
            IconButton(
              key: const Key('selector-cerrar-sesion'),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: EdgeInsets.zero,
              tooltip: 'Cambiar de usuario',
              color: Colors.white,
              onPressed: alCerrarSesion,
              icon: const Icon(Icons.logout_rounded, size: 20),
            ),
        ],
      ),
    );
  }
}
