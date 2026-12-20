import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/tema_doyang.dart';

/// 9 · Pantalla "Reconocimientos del examen" al firmar el último bloque.
/// Muestra una tarjeta por bloque con el alumno destacado y el comentario
/// general del bloque, con opción de generar imagen y compartir.
class PantallaReconocimientosExamen extends StatefulWidget {
  final AcademiaConfig academia;
  final ConvocatoriaExamen convocatoria;
  final List<InscripcionExamen> inscripciones;
  final Alumno Function(String id) alumnoDe;
  final GradoCinta Function(String id) gradoDe;

  /// Resumen de todo el examen (todos los bloques) para compartir.
  final ResumenExamen? resumen;

  const PantallaReconocimientosExamen({
    super.key,
    required this.academia,
    required this.convocatoria,
    required this.inscripciones,
    required this.alumnoDe,
    required this.gradoDe,
    this.resumen,
  });

  @override
  State<PantallaReconocimientosExamen> createState() =>
      _PantallaReconocimientosExamenState();
}

class _PantallaReconocimientosExamenState
    extends State<PantallaReconocimientosExamen> {
  final GlobalKey _claveCaptura = GlobalKey();
  bool _compartiendo = false;

  Future<void> _compartirResumen(ResumenExamen resumen) async {
    try {
      await Share.share(
        resumen.textoParaCompartir(
          academia: widget.academia.nombre,
          examen: '${widget.convocatoria.titulo} · ${fechaLegible(widget.convocatoria.fechaIso)}',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir el menú de compartir en este equipo.'),
        ),
      );
    }
  }

  Future<void> _compartir() async {
    if (_compartiendo) return;
    setState(() => _compartiendo = true);
    try {
      final boundary = _claveCaptura.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final imagen = await boundary.toImage(pixelRatio: 2.0);
      final bytes = await imagen.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final archivo = XFile.fromData(
        bytes.buffer.asUint8List(),
        mimeType: 'image/png',
        name: 'reconocimientos-${widget.convocatoria.id}.png',
      );
      await Share.shareXFiles(
        <XFile>[archivo],
        text:
            'Reconocimientos · ${widget.academia.nombre} · ${widget.convocatoria.titulo}',
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir el menú de compartir en este equipo.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _compartiendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bloques = List<BloqueExamen>.from(widget.convocatoria.bloques)
      ..sort((a, b) => a.numero.compareTo(b.numero));
    final logoB64 = widget.academia.logoBase64Opcional;

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      appBar: AppBar(
        backgroundColor: ColoresDoyang.tintaCinturonNegro,
        foregroundColor: Colors.white,
        title: const Text('Reconocimientos del examen'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              key: const Key('btn-compartir-reconocimientos'),
              onPressed: _compartiendo || kIsWeb ? null : _compartir,
              icon: const Icon(Icons.share_rounded, size: 18),
              label: Text(_compartiendo ? 'Preparando...' : 'Compartir'),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: RepaintBoundary(
              key: _claveCaptura,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: ColoresDoyang.papelDobok,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: ColoresDoyang.bordePiedra),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        if (logoB64 != null && logoB64.isNotEmpty) ...<Widget>[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(
                              base64Decode(logoB64),
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                widget.academia.nombre,
                                style: TipografiaDoyang.tituloSeccion(),
                              ),
                              Text(
                                '${widget.convocatoria.titulo} · ${fechaLegible(widget.convocatoria.fechaIso)}',
                                style: TipografiaDoyang.metadato(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (widget.resumen != null) ...<Widget>[
                      const SizedBox(height: 16),
                      _ResumenDelExamen(
                        resumen: widget.resumen!,
                        alCompartir: () => _compartirResumen(widget.resumen!),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: <Widget>[
                        for (final b in bloques)
                          SizedBox(
                            width: 420,
                            child: _TarjetaReconocimientoBloque(
                              bloque: b,
                              inscripciones: widget.inscripciones
                                  .where((i) => i.bloqueOpcional == b.numero)
                                  .toList(),
                              rubrosActivos: widget.convocatoria.rubrosActivos,
                              alumnoDe: widget.alumnoDe,
                              gradoDe: widget.gradoDe,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Cuántos presentaron (todos los bloques), cuántos fue su primer examen y el
/// grado más avanzado, con botón para compartirlo por WhatsApp.
class _ResumenDelExamen extends StatelessWidget {
  final ResumenExamen resumen;
  final VoidCallback alCompartir;

  const _ResumenDelExamen({required this.resumen, required this.alCompartir});

  @override
  Widget build(BuildContext context) {
    final grado = resumen.gradoMasAvanzado;
    Widget dato(String llave, String cifra, String etiqueta) => Container(
          key: Key(llave),
          constraints: const BoxConstraints(minWidth: 150),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ColoresDoyang.superficieTatami,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ColoresDoyang.bordePiedra),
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
              onPressed: kIsWeb ? null : alCompartir,
              icon: const Icon(Icons.share_rounded, size: 18),
              label: const Text('Compartir resumen'),
            ),
          ],
        ),
        const SizedBox(height: 10),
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
      ],
    );
  }
}

class _TarjetaReconocimientoBloque extends StatelessWidget {
  final BloqueExamen bloque;
  final List<InscripcionExamen> inscripciones;
  final List<SeccionExamen> rubrosActivos;
  final Alumno Function(String id) alumnoDe;
  final GradoCinta Function(String id) gradoDe;

  const _TarjetaReconocimientoBloque({
    required this.bloque,
    required this.inscripciones,
    this.rubrosActivos = SeccionExamen.values,
    required this.alumnoDe,
    required this.gradoDe,
  });

  @override
  Widget build(BuildContext context) {
    final destId = bloque.destacadoInscripcionIdOpcional;
    final dest = destId == null
        ? null
        : inscripciones.where((i) => i.id == destId).firstOrNull;
    final alumno = dest == null ? null : alumnoDe(dest.alumnoId);
    final grado = dest == null ? null : gradoDe(dest.gradoActualId);
    final promedio = dest?.evaluacionOpcional?.promedioPara(rubrosActivos);
    final comentario = (bloque.comentarioGeneralOpcional ?? '').trim();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Bloque ${bloque.numero} · ${bloque.horaInicio}–${bloque.horaFin}',
            style: TipografiaDoyang.subtituloSeccion(),
          ),
          const SizedBox(height: 8),
          if (alumno != null && grado != null)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ColoresDoyang.fondoAmbarSuave,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: ColoresDoyang.ambarTatami),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.star_rounded,
                    color: ColoresDoyang.ambarTatami,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          alumno.nombreCompleto,
                          style: TipografiaDoyang.celda(peso: FontWeight.w700),
                        ),
                        Text(
                          '${grado.nombre}${promedio != null ? ' · Promedio ${promedio.toStringAsFixed(1)}' : ''}',
                          style: TipografiaDoyang.metadato(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            Text(
              'Sin alumno destacado marcado en este bloque.',
              style: TipografiaDoyang.metadato(),
            ),
          const SizedBox(height: 8),
          Text(
            comentario.isEmpty ? 'Sin comentario.' : '"$comentario"',
            style: TipografiaDoyang.cuerpo(
              color: comentario.isEmpty
                  ? ColoresDoyang.tintaGrafito
                  : ColoresDoyang.tintaCinturonNegro,
            ),
          ),
        ],
      ),
    );
  }
}
