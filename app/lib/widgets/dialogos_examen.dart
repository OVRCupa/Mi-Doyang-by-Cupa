import 'dart:convert';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../theme/tema_doyang.dart';

/// Comentario de una sección, con el teclado o escribiendo con el S Pen en el
/// campo (el teclado de Samsung convierte la letra a texto). `null` = cancelar.
Future<String?> pedirComentarioExamen(
  BuildContext context, {
  required InscripcionExamen insc,
  required String nombreAlumno,
  required SeccionExamen seccion,
}) =>
    showDialog<String>(
      context: context,
      builder: (context) => _DialogoComentario(
        titulo: '${insc.numeroOpcional ?? ''} · $nombreAlumno',
        seccion: seccion,
        inicial: insc.evaluacionOpcional?.notasPorSeccion[seccion] ?? '',
      ),
    );

class _DialogoComentario extends StatefulWidget {
  final String titulo;
  final SeccionExamen seccion;
  final String inicial;

  const _DialogoComentario({
    required this.titulo,
    required this.seccion,
    required this.inicial,
  });

  @override
  State<_DialogoComentario> createState() => _DialogoComentarioState();
}

class _DialogoComentarioState extends State<_DialogoComentario> {
  // Vive con el diálogo: se libera cuando termina su animación de salida.
  late final _campo = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.titulo),
        content: TextField(
          key: const Key('examen-comentario'),
          controller: _campo,
          autofocus: true,
          maxLines: 4,
          minLines: 2,
          decoration: InputDecoration(
            labelText: 'Comentario de ${widget.seccion.descripcion}',
            hintText: 'Escribe con el teclado o con el S Pen',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('examen-comentario-guardar'),
            onPressed: () => Navigator.of(context).pop(_campo.text),
            child: const Text('Guardar comentario'),
          ),
        ],
      );
}

/// Confirma la firma de un bloque: dice a quién le falta calificación y qué.
/// Regresa el nombre de quien firma, o `null` si se canceló.
Future<String?> confirmarFirmaBloque(
  BuildContext context, {
  required int bloque,
  required String firmante,
  required bool puedeCambiarFirmante,
  required List<FaltanteDeFirma> faltantes,
  required String Function(String alumnoId) nombreDe,
  int? calificados,
  int? aprueban,
  String? destacadoNombre,
  List<String> sinodalesOpciones = const <String>[],
}) async {
  final res = await confirmarFirmaBloqueConTrazo(
    context,
    bloque: bloque,
    firmante: firmante,
    puedeCambiarFirmante: puedeCambiarFirmante,
    faltantes: faltantes,
    nombreDe: nombreDe,
    calificados: calificados,
    aprueban: aprueban,
    destacadoNombre: destacadoNombre,
    sinodalesOpciones: sinodalesOpciones,
  );
  return res?.firmante;
}

/// Confirma la firma de un bloque con trazo en pantalla (dedo o pluma).
Future<({String firmante, String firmaPngBase64})?> confirmarFirmaBloqueConTrazo(
  BuildContext context, {
  required int bloque,
  required String firmante,
  required bool puedeCambiarFirmante,
  required List<FaltanteDeFirma> faltantes,
  required String Function(String alumnoId) nombreDe,
  int? calificados,
  int? aprueban,
  String? destacadoNombre,
  List<String> sinodalesOpciones = const <String>[],
  String? tituloBloque,
}) =>
    showDialog<({String firmante, String firmaPngBase64})>(
      context: context,
      builder: (context) => _DialogoFirma(
        bloque: bloque,
        firmante: firmante,
        puedeCambiarFirmante: puedeCambiarFirmante,
        faltantes: faltantes,
        nombreDe: nombreDe,
        calificados: calificados,
        aprueban: aprueban,
        destacadoNombre: destacadoNombre,
        sinodalesOpciones: sinodalesOpciones,
        tituloBloque: tituloBloque,
      ),
    );

class _DialogoFirma extends StatefulWidget {
  final int bloque;
  final String firmante;
  final bool puedeCambiarFirmante;
  final List<FaltanteDeFirma> faltantes;
  final String Function(String alumnoId) nombreDe;
  final int? calificados;
  final int? aprueban;
  final String? destacadoNombre;
  final List<String> sinodalesOpciones;
  final String? tituloBloque;

  const _DialogoFirma({
    required this.bloque,
    required this.firmante,
    required this.puedeCambiarFirmante,
    required this.faltantes,
    required this.nombreDe,
    this.calificados,
    this.aprueban,
    this.destacadoNombre,
    this.sinodalesOpciones = const <String>[],
    this.tituloBloque,
  });

  @override
  State<_DialogoFirma> createState() => _DialogoFirmaState();
}

class _DialogoFirmaState extends State<_DialogoFirma> {
  late final _nombre = TextEditingController(text: widget.firmante);
  final List<List<Offset>> _trazos = <List<Offset>>[];
  bool _sinNombre = false;
  bool _exportando = false;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  bool get _tieneTrazo => _trazos.any((t) => t.isNotEmpty);

  Future<String> _renderizarPngBase64() async {
    const ancho = 480.0;
    const alto = 160.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, ancho, alto));
    final paint = Paint()
      ..color = const Color(0xFF031D38)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final trazo in _trazos) {
      if (trazo.isEmpty) continue;
      if (trazo.length == 1) {
        canvas.drawCircle(trazo.first, 1.6, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
      } else {
        final path = Path()..moveTo(trazo.first.dx, trazo.first.dy);
        for (var i = 1; i < trazo.length; i++) {
          path.lineTo(trazo[i].dx, trazo[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(ancho.toInt(), alto.toInt());
    final bytes = await image
        .toByteData(format: ui.ImageByteFormat.png)
        .timeout(const Duration(milliseconds: 150), onTimeout: () => null);
    if (bytes == null) return '';
    return base64Encode(bytes.buffer.asUint8List());
  }

  Future<void> _firmar() async {
    if (_exportando || !_tieneTrazo) return;
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) {
      setState(() => _sinNombre = true);
      return;
    }
    setState(() => _exportando = true);
    final png = await _renderizarPngBase64();
    if (!mounted) return;
    Navigator.of(context).pop((firmante: nombre, firmaPngBase64: png));
  }

  String _loQueFalta(FaltanteDeFirma f) {
    final alumno =
        '${f.inscripcion.numeroOpcional ?? ''} · ${widget.nombreDe(f.inscripcion.alumnoId)}';
    final faltan = f.seccionesFaltantes;
    return faltan.length == SeccionExamen.values.length
        ? '$alumno: no tiene ninguna calificación'
        : '$alumno: falta ${faltan.map((s) => s.descripcion).join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final faltantes = widget.faltantes;
    final opciones = <String>{
      if (widget.firmante.trim().isNotEmpty) widget.firmante.trim(),
      ...widget.sinodalesOpciones.map((e) => e.trim()).where((e) => e.isNotEmpty),
    }.toList();

    return AlertDialog(
      scrollable: true,
      title: Text(widget.tituloBloque ?? 'Firmar bloque ${widget.bloque}'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (widget.calificados != null || widget.aprueban != null) ...<Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: _TarjetaResumenFirma(
                      valor: '${widget.calificados ?? 0}',
                      etiqueta: 'alumnos calificados',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TarjetaResumenFirma(
                      valor: '${widget.aprueban ?? 0}',
                      etiqueta: 'aprueban',
                    ),
                  ),
                  if (widget.destacadoNombre != null &&
                      widget.destacadoNombre!.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 8),
                    Expanded(
                      child: _TarjetaResumenFirma(
                        valor: '★ ${widget.destacadoNombre}',
                        etiqueta: 'destacado',
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
            ],
            if (faltantes.isNotEmpty) ...<Widget>[
              Container(
                key: const Key('firma-faltantes'),
                padding: const EdgeInsets.all(DimensionesDoyang.espacioMd),
                decoration: const BoxDecoration(
                  color: ColoresDoyang.fondoAmbarSuave,
                  borderRadius: BorderRadius.all(
                    Radius.circular(DimensionesDoyang.radioBoton),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      faltantes.length == 1
                          ? 'A 1 alumno le falta calificación y no subirá de grado:'
                          : 'A ${faltantes.length} alumnos les falta calificación y no '
                              'subirán de grado:',
                      style: TipografiaDoyang.celda(
                        color: ColoresDoyang.ambarTatami,
                        peso: FontWeight.w700,
                      ),
                    ),
                    for (final f in faltantes)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: DimensionesDoyang.espacioXs,
                        ),
                        child: Text(_loQueFalta(f), style: TipografiaDoyang.celda()),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
            ],
            Text(
              'Al firmar, las calificaciones ya no cambian. Sube de grado quien '
              'aprobó y ya pagó su examen; quien deba, sube al pagar.',
              style: TipografiaDoyang.cuerpo(),
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            if (widget.puedeCambiarFirmante) ...<Widget>[
              if (opciones.length > 1)
                DropdownButtonFormField<String>(
                  key: const Key('firma-sinodal-dropdown'),
                  initialValue: opciones.contains(_nombre.text.trim())
                      ? _nombre.text.trim()
                      : opciones.first,
                  decoration: const InputDecoration(labelText: 'Sinodal que firma'),
                  items: <DropdownMenuItem<String>>[
                    for (final op in opciones)
                      DropdownMenuItem<String>(value: op, child: Text(op)),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      _nombre.text = v;
                      _sinNombre = false;
                    });
                  },
                )
              else
                TextField(
                  key: const Key('firma-nombre'),
                  controller: _nombre,
                  decoration: InputDecoration(
                    labelText: 'Sinodal que firma',
                    errorText: _sinNombre ? 'Escribe quién firma el bloque.' : null,
                  ),
                  onSubmitted: (_) => _firmar(),
                ),
            ] else
              Text(
                'Sinodal que firma: ${widget.firmante}',
                style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
              ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Firma aquí con el dedo o con pluma',
                    style: TipografiaDoyang.metadato(peso: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  key: const Key('firma-borrar'),
                  onPressed: _tieneTrazo
                      ? () => setState(() => _trazos.clear())
                      : null,
                  child: const Text('Borrar'),
                ),
              ],
            ),
            Container(
              height: 160,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: ColoresDoyang.bordePiedra,
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: Listener(
                  key: const Key('firma-canvas'),
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (d) => setState(
                    () => _trazos.add(<Offset>[d.localPosition]),
                  ),
                  onPointerMove: (d) => setState(() {
                    if (_trazos.isEmpty) {
                      _trazos.add(<Offset>[d.localPosition]);
                    } else {
                      _trazos.last.add(d.localPosition);
                    }
                  }),
                  child: CustomPaint(
                    painter: _PintorFirma(_trazos),
                    child: Stack(
                      children: <Widget>[
                        Positioned(
                          left: 16,
                          right: 16,
                          bottom: 28,
                          child: Container(
                            height: 1,
                            color: ColoresDoyang.bordePiedra,
                          ),
                        ),
                        if (!_tieneTrazo)
                          Positioned(
                            left: 16,
                            bottom: 8,
                            child: Text(
                              'Firma aquí con el dedo o con pluma',
                              style: TipografiaDoyang.metadato(
                                color: ColoresDoyang.tintaGrafito,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(faltantes.isEmpty ? 'Cancelar' : 'Seguir calificando'),
        ),
        FilledButton(
          key: const Key('sinodal-confirmar-firma'),
          style: EstilosBotonDoyang.confirmacionJade(),
          onPressed: (_tieneTrazo && !_exportando) ? _firmar : null,
          child: Text(faltantes.isEmpty ? 'Firmar bloque' : 'Firmar así'),
        ),
      ],
    );
  }
}

class _TarjetaResumenFirma extends StatelessWidget {
  final String valor;
  final String etiqueta;

  const _TarjetaResumenFirma({required this.valor, required this.etiqueta});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: ColoresDoyang.papelDobok,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              valor,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TipografiaDoyang.celda(peso: FontWeight.w700),
            ),
            Text(
              etiqueta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TipografiaDoyang.metadato(),
            ),
          ],
        ),
      );
}

class _PintorFirma extends CustomPainter {
  final List<List<Offset>> trazos;

  const _PintorFirma(this.trazos);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ColoresDoyang.tintaCinturonNegro
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final trazo in trazos) {
      if (trazo.isEmpty) continue;
      if (trazo.length == 1) {
        canvas.drawCircle(trazo.first, 1.5, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
      } else {
        final path = Path()..moveTo(trazo.first.dx, trazo.first.dy);
        for (var i = 1; i < trazo.length; i++) {
          path.lineTo(trazo[i].dx, trazo[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PintorFirma oldDelegate) => true;
}

/// Botón para firmar. Solo llama la atención cuando el bloque ya está completo;
/// mientras falte algo queda discreto, para no firmar por accidente.
class BotonFirmarBloque extends StatelessWidget {
  final int bloque;
  final int faltantes;

  /// Presentes en el bloque. Sin nadie no hay nada que firmar.
  final int presentes;
  final VoidCallback alFirmar;

  const BotonFirmarBloque({
    super.key,
    required this.bloque,
    required this.faltantes,
    required this.presentes,
    required this.alFirmar,
  });

  @override
  Widget build(BuildContext context) => presentes == 0
      // La hoja ya explica por qué no hay a quién calificar.
      ? const SizedBox.shrink()
      : faltantes == 0
      ? FilledButton.icon(
          key: const Key('sinodal-firmar'),
          style: EstilosBotonDoyang.confirmacionJade(),
          onPressed: alFirmar,
          icon: const Icon(Icons.draw_rounded),
          label: Text('Firmar bloque $bloque'),
        )
      : OutlinedButton.icon(
          key: const Key('sinodal-firmar'),
          onPressed: alFirmar,
          icon: const Icon(Icons.draw_rounded),
          label: Text(
            'Firmar bloque $bloque · falta calificar a $faltantes',
          ),
        );
}
