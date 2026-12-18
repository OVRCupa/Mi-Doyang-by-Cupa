import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../servicios/generador_pdf_formato_examen.dart';
import '../servicios/utilidades_externas.dart';
import '../theme/belt_widget.dart';
import '../theme/tema_doyang.dart';

/// Descarga el PDF del formato de examen para un alumno inscrito.
Future<void> descargarFormatoExamenPdf(
  BuildContext context, {
  required AcademiaConfig academia,
  required ConvocatoriaExamen convocatoria,
  required InscripcionExamen inscripcion,
  required Alumno alumno,
  required GradoCinta gradoActual,
  required GradoCinta gradoAspirado,
  String profesorNombre = '',
  String grupoNombre = '',
}) async {
  try {
    final bytes = await generarPdfFormatoExamen(
      academia: academia,
      convocatoria: convocatoria,
      inscripcion: inscripcion,
      alumno: alumno,
      gradoActual: gradoActual,
      gradoAspirado: gradoAspirado,
      profesorNombre: profesorNombre,
      grupoNombre: grupoNombre,
    );
    final folio = construirFolioFormatoExamen(
      academia: academia,
      convocatoria: convocatoria,
      inscripcion: inscripcion,
    );
    final limpio = alumno.nombreCompleto
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    await descargarArchivoBinario(
      'Formato_${limpio}_$folio.pdf',
      bytes,
      mimeType: 'application/pdf',
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('PDF descargado: Formato_${limpio}_$folio.pdf')),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No se pudo generar el PDF: $e')),
    );
  }
}

/// Abre la vista previa digital del formato de examen con botón "Descargar PDF".
Future<void> mostrarVisorFormatoExamen(
  BuildContext context, {
  required AcademiaConfig academia,
  required ConvocatoriaExamen convocatoria,
  required InscripcionExamen inscripcion,
  required Alumno alumno,
  required GradoCinta gradoActual,
  required GradoCinta gradoAspirado,
  String profesorNombre = '',
  String grupoNombre = '',
}) =>
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final bloque = inscripcion.bloqueOpcional != null
            ? convocatoria.bloque(inscripcion.bloqueOpcional!)
            : null;
        final eval = inscripcion.evaluacionOpcional;
        final rubrosActivos = convocatoria.rubrosActivos;
        final promedio = eval?.promedioPara(rubrosActivos);
        final aprobado = eval?.aprobadoPara(rubrosActivos) ?? false;
        final esDestacado =
            bloque?.destacadoInscripcionIdOpcional == inscripcion.id;
        final comentarioBloque =
            (bloque?.comentarioGeneralOpcional ?? '').trim();
        final folio = construirFolioFormatoExamen(
          academia: academia,
          convocatoria: convocatoria,
          inscripcion: inscripcion,
        );
        final firmaB64 = bloque?.firmaPngBase64Opcional;
        final logoB64 = academia.logoBase64Opcional;
        final edad = alumno.calcularEdadAnios();

        return AlertDialog(
          title: Row(
            children: <Widget>[
              if (logoB64 != null && logoB64.isNotEmpty) ...<Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    base64Decode(logoB64),
                    width: 32,
                    height: 32,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              const Expanded(
                child: Text(
                  'SOLICITUD Y RESULTADO DE EXAMEN',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          content: SizedBox(
            width: 660,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: <Widget>[
                      _DatoFormato('DOYANG', academia.nombre),
                      _DatoFormato('FECHA', fechaLegible(convocatoria.fechaIso)),
                      _DatoFormato(
                        'PROFESOR',
                        profesorNombre.isEmpty
                            ? (bloque?.firmadoPorOpcional ??
                                convocatoria.sinodal)
                            : profesorNombre,
                      ),
                      _DatoFormato('NOMBRE', alumno.nombreCompleto),
                      _DatoFormato('EDAD', edad > 0 ? '$edad años' : '—'),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('GRADO ACTUAL', style: TipografiaDoyang.metadato()),
                          BeltWidget(grado: gradoActual, minimalista: true),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('GRADO POR PASAR', style: TipografiaDoyang.metadato()),
                          BeltWidget(grado: gradoAspirado, minimalista: true),
                        ],
                      ),
                    ],
                  ),
                  if (esDestacado) ...<Widget>[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: ColoresDoyang.fondoAmbarSuave,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: ColoresDoyang.ambarTatami),
                        ),
                        child: Text(
                          '★ DESTACADO DEL GRUPO',
                          style: TipografiaDoyang.metadato(
                            color: ColoresDoyang.ambarTatami,
                            peso: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    color: ColoresDoyang.tintaCinturonNegro,
                    child: Center(
                      child: Text(
                        'USO EXCLUSIVO DEL EXAMINADOR',
                        style: TipografiaDoyang.metadato(
                          color: Colors.white,
                          peso: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final s in SeccionExamen.values)
                        SizedBox(
                          width: 205,
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: ColoresDoyang.bordePiedra),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  s.nombre.toUpperCase(),
                                  style: TipografiaDoyang.metadato(
                                    peso: FontWeight.w700,
                                  ),
                                ),
                                Text(s.descripcion, style: TipografiaDoyang.metadato()),
                                const SizedBox(height: 4),
                                if (!rubrosActivos.contains(s))
                                  Text(
                                    'No se evaluó en este examen',
                                    style: TipografiaDoyang.metadato(),
                                  )
                                else ...<Widget>[
                                  Text(
                                    eval?.calificaciones[s] == null
                                        ? 'Sin calificar'
                                        : '${eval!.calificaciones[s]!.toStringAsFixed(eval.calificaciones[s]! == eval.calificaciones[s]!.roundToDouble() ? 0 : 1)} / 10',
                                    style: TipografiaDoyang.subtituloSeccion(),
                                  ),
                                  if ((eval?.notasPorSeccion[s] ?? '').trim().isNotEmpty)
                                    Text(
                                      eval!.notasPorSeccion[s]!,
                                      style: TipografiaDoyang.metadato(),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Promedio: ${promedio?.toStringAsFixed(1) ?? '—'}',
                          style: TipografiaDoyang.subtituloSeccion(),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: aprobado
                              ? ColoresDoyang.fondoJadeSuave
                              : ColoresDoyang.fondoAmbarSuave,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: aprobado
                                ? ColoresDoyang.jadeAprobado
                                : ColoresDoyang.selloHong,
                          ),
                        ),
                        child: Text(
                          aprobado ? '✓ APROBADO' : 'NO APROBADO',
                          style: TipografiaDoyang.celda(
                            color: aprobado
                                ? ColoresDoyang.jadeAprobado
                                : ColoresDoyang.selloHong,
                            peso: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (comentarioBloque.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      'Comentario del grupo: $comentarioBloque',
                      style: TipografiaDoyang.cuerpo(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (firmaB64 != null && firmaB64.isNotEmpty)
                    Row(
                      children: <Widget>[
                        Image.memory(
                          base64Decode(firmaB64),
                          width: 110,
                          height: 36,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Sinodal: ${bloque?.firmadoPorOpcional ?? convocatoria.sinodal}',
                          style: TipografiaDoyang.metadato(peso: FontWeight.w700),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text('Folio $folio', style: TipografiaDoyang.metadato()),
                      Text(
                        'Generado por Mi Doyang by Cupa',
                        style: TipografiaDoyang.metadato(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cerrar'),
            ),
            FilledButton.icon(
              key: const Key('btn-descargar-formato-pdf'),
              onPressed: () => descargarFormatoExamenPdf(
                ctx,
                academia: academia,
                convocatoria: convocatoria,
                inscripcion: inscripcion,
                alumno: alumno,
                gradoActual: gradoActual,
                gradoAspirado: gradoAspirado,
                profesorNombre: profesorNombre,
                grupoNombre: grupoNombre,
              ),
              icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: const Text('Descargar PDF'),
            ),
          ],
        );
      },
    );

class _DatoFormato extends StatelessWidget {
  final String etiqueta;
  final String valor;

  const _DatoFormato(this.etiqueta, this.valor);

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(etiqueta, style: TipografiaDoyang.metadato()),
          Text(valor, style: TipografiaDoyang.celda(peso: FontWeight.w700)),
        ],
      );
}
