import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';

/// Resumen del examen (todos los bloques) con botón "Compartir resumen".
///
/// Se comparte como imagen con el logo y el nombre de la academia y, junto,
/// el mismo resumen en texto para WhatsApp. Abajo solo va una firma chica
/// "Hecho con Mi Doyang" (decisión del 19 dic).
class ResumenExamenCompartible extends StatefulWidget {
  final AcademiaConfig academia;
  final ConvocatoriaExamen convocatoria;
  final ResumenExamen resumen;

  const ResumenExamenCompartible({
    super.key,
    required this.academia,
    required this.convocatoria,
    required this.resumen,
  });

  @override
  State<ResumenExamenCompartible> createState() => _ResumenExamenCompartibleState();
}

class _ResumenExamenCompartibleState extends State<ResumenExamenCompartible> {
  final GlobalKey _captura = GlobalKey();
  bool _compartiendo = false;

  String get _texto => widget.resumen.textoParaCompartir(
        academia: widget.academia.nombre,
        examen: '${widget.convocatoria.titulo} · ${fechaLegible(widget.convocatoria.fechaIso)}',
      );

  Future<void> _compartir() async {
    if (_compartiendo) return;
    setState(() => _compartiendo = true);
    try {
      XFile? imagen;
      final boundary = _captura.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null) {
        final img = await boundary.toImage(pixelRatio: 2.5);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        if (bytes != null) {
          imagen = XFile.fromData(
            bytes.buffer.asUint8List(),
            mimeType: 'image/png',
            name: 'resumen-examen-${widget.convocatoria.id}.png',
          );
        }
      }
      if (imagen != null) {
        await Share.shareXFiles(<XFile>[imagen], text: _texto);
      } else {
        await Share.share(_texto);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el menú de compartir en este equipo.')),
      );
    } finally {
      if (mounted) setState(() => _compartiendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: <Widget>[
            Text('Resumen del examen', style: TipografiaDoyang.subtituloSeccion()),
            OutlinedButton.icon(
              key: const Key('btn-compartir-resumen-examen'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: _compartiendo || kIsWeb ? null : _compartir,
              icon: const Icon(Icons.share_rounded, size: 18),
              label: Text(_compartiendo ? 'Preparando...' : 'Compartir resumen'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        RepaintBoundary(
          key: _captura,
          child: TarjetaResumenExamen(
            academia: widget.academia,
            convocatoria: widget.convocatoria,
            resumen: widget.resumen,
          ),
        ),
      ],
    );
  }
}

/// La tarjeta que se ve y que se manda como imagen.
class TarjetaResumenExamen extends StatelessWidget {
  final AcademiaConfig academia;
  final ConvocatoriaExamen convocatoria;
  final ResumenExamen resumen;

  const TarjetaResumenExamen({
    super.key,
    required this.academia,
    required this.convocatoria,
    required this.resumen,
  });

  @override
  Widget build(BuildContext context) {
    final grado = resumen.gradoMasAvanzado;
    Widget dato(String llave, String cifra, String etiqueta) => Container(
          key: Key(llave),
          constraints: const BoxConstraints(minWidth: 140),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ColoresDoyang.superficieAlterna,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(cifra, style: TipografiaDoyang.cifraKpi()),
              const SizedBox(height: 2),
              Text(etiqueta, style: TipografiaDoyang.metadato()),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              LogoAcademia(
                logoBase64Opcional: academia.logoBase64Opcional,
                nombreAcademia: academia.nombre,
                sobreOscuro: false,
                alto: 48,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      academia.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.tituloSeccion(),
                    ),
                    Text(
                      '${convocatoria.titulo} · ${fechaLegible(convocatoria.fechaIso)}',
                      style: TipografiaDoyang.metadato(),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              dato('resumen-presentaron', '${resumen.presentaron}', 'presentaron examen'),
              dato('resumen-primera-vez', '${resumen.primeraVez}', 'su primer examen'),
              if (grado != null)
                dato(
                  'resumen-grado-mas-alto',
                  '${resumen.alumnosEnGradoMasAvanzado}',
                  'en ${grado.nombre}, el grado más avanzado',
                ),
            ],
          ),
          const SizedBox(height: 12),
          const FirmaHechoConMiDoyang(),
        ],
      ),
    );
  }
}

/// Firma chica y gris al pie de lo que sale de la app.
class FirmaHechoConMiDoyang extends StatelessWidget {
  const FirmaHechoConMiDoyang({super.key});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: Text(
          'Hecho con Mi Doyang',
          key: const Key('firma-hecho-con-mi-doyang'),
          style: TipografiaDoyang.metadato(color: ColoresDoyang.tintaGrafito)
              .copyWith(fontSize: 11),
        ),
      );
}
