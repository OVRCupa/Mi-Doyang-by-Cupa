import 'dart:convert';
import 'dart:typed_data';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../theme/tema_doyang.dart' show fechaLegible;

/// Construye el folio único del formato de examen por alumno.
String construirFolioFormatoExamen({
  required AcademiaConfig academia,
  required ConvocatoriaExamen convocatoria,
  required InscripcionExamen inscripcion,
}) {
  final prefijo = academia.nombre
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .take(2)
      .map((p) => p[0].toUpperCase())
      .join();
  final fecha = convocatoria.fechaIso.replaceAll('-', '');
  final bloque = (inscripcion.bloqueOpcional ?? 1).toString().padLeft(2, '0');
  final num = (inscripcion.numeroOpcional ?? 1).toString().padLeft(2, '0');
  return '${prefijo.isEmpty ? 'MD' : prefijo}-$fecha-B$bloque-$num';
}

/// Genera los bytes del PDF carta (`SOLICITUD Y RESULTADO DE EXAMEN`) para un
/// alumno inscrito. Si la academia subió una plantilla en blanco en Ajustes,
/// la usa de fondo; de lo contrario, dibuja el formato digital oficial.
Future<Uint8List> generarPdfFormatoExamen({
  required AcademiaConfig academia,
  required ConvocatoriaExamen convocatoria,
  required InscripcionExamen inscripcion,
  required Alumno alumno,
  required GradoCinta gradoActual,
  required GradoCinta gradoAspirado,
  String profesorNombre = '',
  String grupoNombre = '',
}) async {
  final doc = pw.Document();
  final azulMarino = PdfColor.fromHex('#031D38');
  final gris = PdfColor.fromHex('#4A5260');
  final borde = PdfColor.fromHex('#D5D0C5');
  final jade = PdfColor.fromHex('#146C43');
  final ambar = PdfColor.fromHex('#8A5300');
  final ambarFondo = PdfColor.fromHex('#FEF5E6');

  final bloque = inscripcion.bloqueOpcional != null
      ? convocatoria.bloque(inscripcion.bloqueOpcional!)
      : null;
  final eval = inscripcion.evaluacionOpcional;
  final rubrosActivos = convocatoria.rubrosActivos;
  final promedio = eval?.promedioPara(rubrosActivos);
  final aprobado = eval?.aprobadoPara(rubrosActivos) ?? false;
  final esDestacado = bloque?.destacadoInscripcionIdOpcional == inscripcion.id;
  final comentarioBloque = (bloque?.comentarioGeneralOpcional ?? '').trim();
  final folio = construirFolioFormatoExamen(
    academia: academia,
    convocatoria: convocatoria,
    inscripcion: inscripcion,
  );
  final edad = alumno.calcularEdadAnios();
  final sinodalFirma = bloque?.firmadoPorOpcional ?? convocatoria.sinodal;
  final fechaFirma = bloque?.firmadoEnIsoOpcional != null
      ? fechaLegible(bloque!.firmadoEnIsoOpcional!.substring(0, 10))
      : fechaLegible(convocatoria.fechaIso);

  pw.MemoryImage? imgDesdeB64(String? b64) {
    if (b64 == null || b64.trim().isEmpty) return null;
    try {
      return pw.MemoryImage(base64Decode(b64));
    } catch (_) {
      return null;
    }
  }

  final plantillaImg = imgDesdeB64(academia.plantillaFormatoBase64Opcional);
  final firmaImg = imgDesdeB64(bloque?.firmaPngBase64Opcional);
  final logoAcadImg = imgDesdeB64(academia.logoBase64Opcional);
  final afiLogo1 = imgDesdeB64(academia.afiliacionLogo1Base64Opcional);
  final afiLogo2 = imgDesdeB64(academia.afiliacionLogo2Base64Opcional);

  if (plantillaImg != null) {
    final pageW = PdfPageFormat.letter.width;
    final pageH = PdfPageFormat.letter.height;
    final pos = academia.plantillaPosicionesOpcional ?? const <String, Map<String, double>>{};

    double px(String k, double defX) => (pos[k]?['x'] ?? defX) * pageW;
    double py(String k, double defY) => (pos[k]?['y'] ?? defY) * pageH;

    pw.Widget campo(String key, double defX, double defY, String texto,
            {double size = 10, bool bold = false}) =>
        pw.Positioned(
          left: px(key, defX),
          top: py(key, defY),
          child: pw.Text(
            texto,
            style: pw.TextStyle(
              color: azulMarino,
              fontSize: size,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        );

    pw.Widget celdaRubroPlantilla(
      String key,
      double defX,
      double defY,
      SeccionExamen s, {
      double ancho = 210,
    }) {
      final activo = rubrosActivos.contains(s);
      final v = eval?.calificaciones[s];
      final nota = (eval?.notasPorSeccion[s] ?? '').trim();
      final calTexto = !activo
          ? 'No se evaluó en este examen'
          : v == null
              ? '—'
              : '${v == v.roundToDouble() ? v.toInt() : v.toStringAsFixed(1)} / 10';
      return pw.Positioned(
        left: px(key, defX),
        top: py(key, defY),
        child: pw.SizedBox(
          width: ancho,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: <pw.Widget>[
              pw.Text(
                calTexto,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  color: activo ? azulMarino : gris,
                  fontSize: activo ? 14 : 9,
                  fontWeight: activo ? pw.FontWeight.bold : pw.FontWeight.normal,
                ),
              ),
              if (activo && nota.isNotEmpty) ...<pw.Widget>[
                pw.SizedBox(height: 3),
                pw.Text(
                  nota,
                  textAlign: pw.TextAlign.center,
                  maxLines: 2,
                  style: pw.TextStyle(color: gris, fontSize: 8),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final notasAlumno = (eval?.observaciones ?? '').trim();
    final fechaHoraFirma = bloque?.firmadoEnIsoOpcional ?? '';

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Stack(
          children: <pw.Widget>[
            pw.Positioned.fill(
              child: pw.Image(plantillaImg, fit: pw.BoxFit.fill),
            ),
            campo('doyang', 0.25, 0.200, academia.nombre, size: 11, bold: true),
            campo(
              'profesor',
              0.35,
              0.228,
              profesorNombre.isEmpty ? sinodalFirma : profesorNombre,
            ),
            campo('fecha', 0.17, 0.255, fechaLegible(convocatoria.fechaIso)),
            campo('gradoActual', 0.74, 0.280, gradoActual.nombre, size: 9),
            campo('nombre', 0.20, 0.292, alumno.nombreCompleto, size: 11, bold: true),
            campo('edad', 0.62, 0.292, edad > 0 ? '$edad años' : '—'),
            if (notasAlumno.isNotEmpty)
              campo('notas', 0.17, 0.332, notasAlumno, size: 9),
            campo('gradoPasar', 0.74, 0.355, gradoAspirado.nombre, size: 9),
            celdaRubroPlantilla('rubroBasicos', 0.12, 0.465, SeccionExamen.soguiKisul),
            celdaRubroPlantilla('rubroPateo', 0.56, 0.465, SeccionExamen.balKisul),
            celdaRubroPlantilla('rubroPoomsae', 0.12, 0.585, SeccionExamen.poomsae),
            celdaRubroPlantilla('rubroDefensa', 0.56, 0.585, SeccionExamen.sonKisul),
            celdaRubroPlantilla(
              'rubroTabla',
              0.25,
              0.705,
              SeccionExamen.kyokPa,
              ancho: 300,
            ),
            if (promedio != null)
              pw.Positioned(
                left: px(
                  aprobado ? 'ovaloAprobado' : 'ovaloNoAprobado',
                  aprobado ? 0.085 : 0.71,
                ),
                top: py(
                  aprobado ? 'ovaloAprobado' : 'ovaloNoAprobado',
                  0.773,
                ),
                child: pw.Container(
                  width: aprobado ? 92 : 112,
                  height: 22,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: azulMarino, width: 2),
                    borderRadius: pw.BorderRadius.circular(11),
                  ),
                ),
              ),
            campo(
              'promedio',
              0.28,
              0.815,
              'Promedio: ${promedio != null ? promedio.toStringAsFixed(1) : '—'}${esDestacado ? '  ·  ★ Destacado del grupo' : ''}',
              bold: true,
            ),
            if (comentarioBloque.isNotEmpty)
              campo('comentario', 0.20, 0.840, 'Comentario: $comentarioBloque', size: 9),
            if (firmaImg != null)
              pw.Positioned(
                left: px('firma', 0.39),
                top: py('firma', 0.858),
                child: pw.Image(firmaImg, width: 130, height: 34),
              ),
            campo('examinador', 0.38, 0.922, sinodalFirma, size: 9, bold: true),
            pw.Positioned(
              left: pageW * 0.28,
              top: pageH * 0.942,
              child: pw.Text(
                'Bloque ${inscripcion.bloqueOpcional ?? '—'}${grupoNombre.isEmpty ? '' : ' · $grupoNombre'}${fechaHoraFirma.isEmpty ? '' : ' · Firmado ${fechaLegible(fechaHoraFirma.substring(0, 10))}'}',
                style: pw.TextStyle(color: gris, fontSize: 7.5),
              ),
            ),
            pw.Positioned(
              left: 28,
              bottom: 16,
              child: pw.Text(
                'Folio $folio',
                style: pw.TextStyle(color: gris, fontSize: 8),
              ),
            ),
            pw.Positioned(
              right: 28,
              bottom: 16,
              child: pw.Text(
                'Generado por Mi Doyang by Cupa',
                style: pw.TextStyle(color: gris, fontSize: 8),
              ),
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  pw.Widget celdaRubro(SeccionExamen s) {
    final activo = rubrosActivos.contains(s);
    final val = eval?.calificaciones[s];
    final nota = (eval?.notasPorSeccion[s] ?? '').trim();
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: borde),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text(
            s.nombre.toUpperCase(),
            style: pw.TextStyle(
              color: azulMarino,
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Text(
            s.descripcion,
            style: pw.TextStyle(color: gris, fontSize: 8),
          ),
          pw.SizedBox(height: 6),
          if (!activo)
            pw.Text(
              'No se evaluó en este examen',
              style: pw.TextStyle(
                color: gris,
                fontSize: 9,
                fontStyle: pw.FontStyle.italic,
              ),
            )
          else ...<pw.Widget>[
            pw.Text(
              val == null
                  ? 'Sin calificar'
                  : '${val == val.roundToDouble() ? val.toInt() : val.toStringAsFixed(1)} / 10',
              style: pw.TextStyle(
                color: azulMarino,
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            if (nota.isNotEmpty) ...<pw.Widget>[
              pw.SizedBox(height: 3),
              pw.Text(nota, style: pw.TextStyle(color: gris, fontSize: 8)),
            ],
          ],
        ],
      ),
    );
  }

  final tieneAfiliacion = (academia.afiliacionTextoOpcional ?? '').trim().isNotEmpty ||
      afiLogo1 != null ||
      afiLogo2 != null;

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: <pw.Widget>[
              if (logoAcadImg != null) ...<pw.Widget>[
                pw.Image(logoAcadImg, width: 44, height: 44),
                pw.SizedBox(width: 10),
              ],
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: <pw.Widget>[
                    pw.Text(
                      academia.nombre,
                      style: pw.TextStyle(
                        color: azulMarino,
                        fontSize: 15,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if (academia.lema.trim().isNotEmpty)
                      pw.Text(
                        academia.lema,
                        style: pw.TextStyle(color: gris, fontSize: 9),
                      ),
                  ],
                ),
              ),
              if (tieneAfiliacion)
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: borde),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Row(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: <pw.Widget>[
                      if (afiLogo1 != null) ...<pw.Widget>[
                        pw.Image(afiLogo1, width: 26, height: 26),
                        pw.SizedBox(width: 6),
                      ],
                      if ((academia.afiliacionTextoOpcional ?? '').trim().isNotEmpty)
                        pw.Text(
                          academia.afiliacionTextoOpcional!.trim(),
                          style: pw.TextStyle(color: gris, fontSize: 7.5),
                        ),
                      if (afiLogo2 != null) ...<pw.Widget>[
                        pw.SizedBox(width: 6),
                        pw.Image(afiLogo2, width: 26, height: 26),
                      ],
                    ],
                  ),
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Center(
            child: pw.Text(
              'SOLICITUD Y RESULTADO DE EXAMEN',
              style: pw.TextStyle(
                color: azulMarino,
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            children: <pw.Widget>[
              pw.Expanded(
                child: _datoPdf('DOYANG', academia.nombre, azulMarino, gris),
              ),
              pw.Expanded(
                child: _datoPdf(
                  'FECHA',
                  fechaLegible(convocatoria.fechaIso),
                  azulMarino,
                  gris,
                ),
              ),
              pw.Expanded(
                child: _datoPdf(
                  'PROFESOR',
                  profesorNombre.isEmpty ? sinodalFirma : profesorNombre,
                  azulMarino,
                  gris,
                ),
              ),
              pw.Expanded(
                child: _datoPdf(
                  'EXAMEN',
                  '${convocatoria.titulo}${inscripcion.bloqueOpcional != null ? ' · Bloque ${inscripcion.bloqueOpcional}' : ''}${grupoNombre.isNotEmpty ? ' · $grupoNombre' : ''}',
                  azulMarino,
                  gris,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: <pw.Widget>[
              pw.Expanded(
                flex: 2,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: <pw.Widget>[
                    _datoPdf('NOMBRE', alumno.nombreCompleto, azulMarino, gris),
                    if (esDestacado) ...<pw.Widget>[
                      pw.SizedBox(height: 3),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: pw.BoxDecoration(
                          color: ambarFondo,
                          border: pw.Border.all(color: ambar),
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Text(
                          'DESTACADO DEL GRUPO',
                          style: pw.TextStyle(
                            color: ambar,
                            fontSize: 7.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              pw.Expanded(
                child: _datoPdf(
                  'EDAD',
                  edad > 0 ? '$edad años' : '—',
                  azulMarino,
                  gris,
                ),
              ),
              pw.Expanded(
                child: _datoPdf(
                  'GRADO ACTUAL',
                  '${gradoActual.codigo} ${gradoActual.nombre}',
                  azulMarino,
                  gris,
                ),
              ),
              pw.Expanded(
                child: _datoPdf(
                  'GRADO POR PASAR',
                  '${gradoAspirado.codigo} ${gradoAspirado.nombre}',
                  azulMarino,
                  gris,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 5),
            color: azulMarino,
            child: pw.Center(
              child: pw.Text(
                'USO EXCLUSIVO DEL EXAMINADOR',
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
          ),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Expanded(child: celdaRubro(SeccionExamen.soguiKisul)),
              pw.Expanded(child: celdaRubro(SeccionExamen.balKisul)),
              pw.Expanded(child: celdaRubro(SeccionExamen.poomsae)),
            ],
          ),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Expanded(child: celdaRubro(SeccionExamen.sonKisul)),
              pw.Expanded(child: celdaRubro(SeccionExamen.kyokPa)),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            children: <pw.Widget>[
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: borde),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    children: <pw.Widget>[
                      pw.Text('Promedio', style: pw.TextStyle(color: gris, fontSize: 8.5)),
                      pw.Text(
                        promedio == null ? '—' : promedio.toStringAsFixed(1),
                        style: pw.TextStyle(
                          color: azulMarino,
                          fontSize: 15,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(
                      color: aprobado ? jade : borde,
                      width: aprobado ? 1.8 : 1,
                    ),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Center(
                    child: pw.Text(
                      aprobado ? 'APROBADO' : 'aprobado',
                      style: pw.TextStyle(
                        color: aprobado ? jade : gris,
                        fontSize: 10,
                        fontWeight:
                            aprobado ? pw.FontWeight.bold : pw.FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(
                      color: !aprobado ? azulMarino : borde,
                      width: !aprobado ? 1.8 : 1,
                    ),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Center(
                    child: pw.Text(
                      !aprobado ? 'NO APROBADO' : 'no aprobado',
                      style: pw.TextStyle(
                        color: !aprobado ? azulMarino : gris,
                        fontSize: 10,
                        fontWeight:
                            !aprobado ? pw.FontWeight.bold : pw.FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (comentarioBloque.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 8),
            pw.Text(
              'Comentario del grupo: $comentarioBloque',
              style: pw.TextStyle(color: azulMarino, fontSize: 9.5),
            ),
          ],
          pw.Spacer(),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: <pw.Widget>[
              pw.Expanded(
                child: pw.Column(
                  children: <pw.Widget>[
                    if (firmaImg != null)
                      pw.Image(firmaImg, width: 120, height: 34)
                    else
                      pw.SizedBox(height: 24),
                    pw.Container(height: 1, color: gris),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      sinodalFirma,
                      style: pw.TextStyle(
                        color: azulMarino,
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      'Nombre y firma del examinador',
                      style: pw.TextStyle(color: gris, fontSize: 8),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 24),
              pw.Expanded(
                child: pw.Column(
                  children: <pw.Widget>[
                    pw.SizedBox(height: 24),
                    pw.Container(height: 1, color: gris),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Firmado el $fechaFirma',
                      style: pw.TextStyle(color: azulMarino, fontSize: 9),
                    ),
                    pw.Text(
                      inscripcion.bloqueOpcional != null
                          ? 'Bloque ${inscripcion.bloqueOpcional} de ${convocatoria.bloques.length}'
                          : 'Examen',
                      style: pw.TextStyle(color: gris, fontSize: 8),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: <pw.Widget>[
              pw.Text('Folio $folio', style: pw.TextStyle(color: gris, fontSize: 8)),
              pw.Text(
                'Generado por Mi Doyang by Cupa',
                style: pw.TextStyle(color: gris, fontSize: 8),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  return doc.save();
}

pw.Widget _datoPdf(
  String etiqueta,
  String valor,
  PdfColor azul,
  PdfColor gris,
) =>
    pw.Padding(
      padding: const pw.EdgeInsets.only(right: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text(etiqueta, style: pw.TextStyle(color: gris, fontSize: 7.5)),
          pw.Text(
            valor,
            style: pw.TextStyle(
              color: azul,
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
