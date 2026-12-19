import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';

/// Punto 5 · Barra superior única de 72 px para PC en todas las secciones:
/// Inicio, Recepción, Integrantes, Tatami y Sinodal.
class BarraSuperiorPcDoyang extends StatelessWidget {
  final String colorPrimarioHex;
  final String nombreAcademia;
  final String? logoBase64Opcional;
  final bool sincronizando;
  final bool conectada;
  final int pendientesOutbox;
  final String seccionActiva; // 'inicio' | 'recepcion' | 'tatami' | 'sinodal' | 'integrantes' | 'ajustes'
  final bool mostrarTatami;
  final bool mostrarSinodal;
  final bool mostrarAdmin;
  final VoidCallback alIrAInicio;
  final VoidCallback alIrARecepcion;
  final VoidCallback alIrATatami;
  final VoidCallback alIrASinodal;
  final VoidCallback alIrAIntegrantes;
  final VoidCallback alIrAAjustes;
  final VoidCallback alEnlazarOConectar;
  final VoidCallback? alCerrarSesion;

  const BarraSuperiorPcDoyang({
    super.key,
    required this.colorPrimarioHex,
    required this.nombreAcademia,
    this.logoBase64Opcional,
    required this.sincronizando,
    required this.conectada,
    required this.pendientesOutbox,
    required this.seccionActiva,
    this.mostrarTatami = true,
    this.mostrarSinodal = true,
    this.mostrarAdmin = true,
    required this.alIrAInicio,
    required this.alIrARecepcion,
    required this.alIrATatami,
    required this.alIrASinodal,
    required this.alIrAIntegrantes,
    required this.alIrAAjustes,
    required this.alEnlazarOConectar,
    this.alCerrarSesion,
  });

  @override
  Widget build(BuildContext context) {
    Widget logoCuadrado;
    final crudo = logoBase64Opcional?.trim() ?? '';
    Uint8List? bytesLogo;
    if (crudo.isNotEmpty) {
      try {
        // Acepta también "data:image/png;base64,...".
        bytesLogo = base64Decode(crudo.contains(',') ? crudo.split(',').last : crudo);
      } on FormatException {
        bytesLogo = null;
      }
    }
    if (bytesLogo != null && bytesLogo.isNotEmpty) {
      logoCuadrado = Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.memory(
          bytesLogo,
          width: 44,
          height: 44,
          fit: BoxFit.cover,
        ),
      );
    } else {
      final iniciales = nombreAcademia
          .trim()
          .split(RegExp(r'\s+'))
          .where((p) => p.isNotEmpty)
          .take(2)
          .map((p) => p[0].toUpperCase())
          .join();
      logoCuadrado = Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          iniciales.isEmpty ? 'MD' : iniciales,
          style: TipografiaDoyang.etiqueta(color: Colors.white),
        ),
      );
    }

    final estadoTexto = sincronizando
        ? 'Sincronizando'
        : !conectada
            ? 'Sin servidor'
            : pendientesOutbox == 0
                ? 'Sincronizado'
                : 'Cola ($pendientesOutbox)';

    return Container(
      height: 72,
      decoration: BoxDecoration(
        gradient: ColoresDoyang.gradienteEncabezado(colorPrimarioHex),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          // Izquierda: logo cuadrado 44px + nombre + "Sincronizado · Mi Doyang by Cupa"
          logoCuadrado,
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 175),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  nombreAcademia,
                  key: seccionActiva == 'inicio'
                      ? const Key('titulo-dashboard-academia')
                      : null,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TipografiaDoyang.etiqueta(color: Colors.white),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: conectada && pendientesOutbox == 0
                            ? ColoresDoyang.fondoJadeSuave
                            : ColoresDoyang.fondoAmbarSuave,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        estadoTexto,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.metadato(
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Línea fina y logo de Mi Doyang by Cupa como imagen (40 px de alto).
          Container(
            width: 1,
            height: 40,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: Colors.white.withValues(alpha: 0.28),
          ),
          const LogoMiDoyangImagen(alto: 40),

          // Centro: pestañas de texto del mismo tamaño; activa con fondo claro y línea roja abajo
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (mostrarAdmin)
                      _PestanaBarraPc(
                        llave: seccionActiva == 'inicio'
                            ? const Key('nav-inicio-activo')
                            : const Key('selector-vista-inicio'),
                        etiqueta: 'Inicio',
                        activo: seccionActiva == 'inicio',
                        alTocar: alIrAInicio,
                      ),
                    if (mostrarAdmin)
                      _PestanaBarraPc(
                        llave: seccionActiva == 'inicio'
                            ? const Key('nav-inicio-caja')
                            : const Key('selector-vista-recepcion'),
                        etiqueta: 'Recepción',
                        activo: seccionActiva == 'recepcion',
                        alTocar: alIrARecepcion,
                      ),
                    if (mostrarAdmin)
                      _PestanaBarraPc(
                        llave: seccionActiva == 'inicio'
                            ? const Key('nav-inicio-integrantes')
                            : const Key('selector-vista-integrantes'),
                        etiqueta: 'Integrantes',
                        activo: seccionActiva == 'integrantes',
                        alTocar: alIrAIntegrantes,
                      ),
                    if (mostrarTatami)
                      _PestanaBarraPc(
                        llave: seccionActiva == 'inicio'
                            ? const Key('inicio-entrar-instructor')
                            : const Key('selector-vista-instructor'),
                        etiqueta: 'Tatami',
                        activo: seccionActiva == 'tatami',
                        alTocar: alIrATatami,
                      ),
                    if (mostrarSinodal)
                      _PestanaBarraPc(
                        llave: seccionActiva == 'inicio'
                            ? const Key('inicio-entrar-sinodal')
                            : const Key('selector-vista-sinodal'),
                        etiqueta: 'Sinodal',
                        activo: seccionActiva == 'sinodal',
                        alTocar: alIrASinodal,
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Derecha: Enlazar QR y Ajustes siempre en el mismo lugar
          if (mostrarAdmin) ...<Widget>[
            OutlinedButton.icon(
              key: seccionActiva == 'inicio'
                  ? const Key('inicio-sesion-o-qr')
                  : conectada
                      ? const Key('btn-enlazar-dispositivo-qr')
                      : const Key('btn-abrir-login-servidor'),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.12),
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: alEnlazarOConectar,
              icon: Icon(
                conectada ? Icons.qr_code_2_rounded : Icons.login_rounded,
                size: 16,
              ),
              label: Text(conectada ? 'Enlazar QR' : 'Iniciar sesión'),
            ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              key: seccionActiva == 'inicio'
                  ? const Key('nav-inicio-ajustes')
                  : const Key('selector-vista-ajustes'),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.10),
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: alIrAAjustes,
              icon: const Icon(Icons.settings_outlined, size: 16),
              label: const Text('Ajustes'),
            ),
          ],
          if (alCerrarSesion != null) ...<Widget>[
            const SizedBox(width: 4),
            IconButton(
              key: const Key('selector-cerrar-sesion'),
              tooltip: 'Cambiar de usuario',
              color: Colors.white,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: alCerrarSesion,
              icon: const Icon(Icons.logout_rounded, size: 18),
            ),
          ],
        ],
      ),
    );
  }
}

class _PestanaBarraPc extends StatelessWidget {
  final Key? llave;
  final String etiqueta;
  final bool activo;
  final VoidCallback alTocar;

  const _PestanaBarraPc({
    this.llave,
    required this.etiqueta,
    required this.activo,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: llave,
          onTap: alTocar,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: activo
                  ? Colors.white.withValues(alpha: 0.15)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: activo
                  ? const Border(
                      bottom: BorderSide(
                        color: ColoresDoyang.selloHong,
                        width: 2.5,
                      ),
                    )
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(
              etiqueta,
              style: TipografiaDoyang.celda(
                color: activo
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.78),
                peso: activo ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
