import 'dart:typed_data';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../theme/tema_doyang.dart' show fechaLegible;
import 'pdf_comun.dart';

/// Un diploma por alumno: su nombre, el grado al que subió y la firma del
/// sinodal si firmó en la tablet.
typedef DatosDiploma = ({
  String alumno,
  GradoCinta grado,
  String sinodal,
  String? firmaBase64,
});

/// Los que de verdad subieron de grado con ese examen; aprobar sin haber
/// subido (por ejemplo, con el examen sin pagar) todavía no da diploma.
List<DatosDiploma> diplomasDeExamen(
  MotorDoyang motor,
  ConvocatoriaExamen examen, {
  String? inscripcionId,
}) =>
    <DatosDiploma>[
      for (final i in motor.inscripcionesExamen)
        if (i.convocatoriaId == examen.id &&
            (inscripcionId == null || i.id == inscripcionId) &&
            motor.yaSubioConExamen(i) &&
            !motor.obtenerAlumnoPorId(i.alumnoId).bloqueadoArco)
          (
            alumno: motor.obtenerAlumnoPorId(i.alumnoId).nombreCompleto,
            grado: motor.obtenerGradoPorId(i.gradoAspiradoId),
            sinodal: _bloqueDe(examen, i)?.firmadoPorOpcional ?? examen.sinodal,
            firmaBase64: _bloqueDe(examen, i)?.firmaPngBase64Opcional,
          ),
    ];

BloqueExamen? _bloqueDe(ConvocatoriaExamen examen, InscripcionExamen i) =>
    i.bloqueOpcional == null ? null : examen.bloque(i.bloqueOpcional!);

/// Diplomas en carta horizontal, uno por hoja. La cinta que cruza la hoja es la
/// que ganó el alumno.
Future<Uint8List> generarPdfDiplomas({
  required AcademiaConfig academia,
  required ConvocatoriaExamen examen,
  required List<DatosDiploma> diplomas,
}) {
  final doc = pw.Document(title: 'Diplomas ${textoPdf(examen.titulo)}');
  final logo = imagenPdfDesdeBase64(academia.logoBase64Opcional);
  final tinta = PdfColor.fromHex('#031D38');
  final gris = PdfColor.fromHex('#4A5260');
  final orilla = PdfColor.fromHex('#8C97A8');
  final serif = pw.Font.times();
  final serifNegrita = pw.Font.timesBold();

  pw.Widget firma(String nombre, String cargo, {pw.ImageProvider? imagen}) =>
      pw.SizedBox(
        width: 220,
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: <pw.Widget>[
            pw.SizedBox(
              height: 46,
              child: imagen == null ? null : pw.Image(imagen, fit: pw.BoxFit.contain),
            ),
            pw.Container(height: 0.8, color: tinta),
            pw.SizedBox(height: 4),
            pw.Text(
              textoPdf(nombre),
              textAlign: pw.TextAlign.center,
              maxLines: 2,
              style: pw.TextStyle(font: serifNegrita, fontSize: 11, color: tinta),
            ),
            pw.Text(cargo, style: pw.TextStyle(font: serif, fontSize: 10, color: gris)),
          ],
        ),
      );

  for (final d in diplomas) {
    final base = PdfColor.fromHex(d.grado.colorBaseHex);
    final punta = d.grado.colorPuntaHex;
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter.landscape,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            pw.Spacer(flex: 3),
            pw.Center(
              child: pw.Column(
                children: <pw.Widget>[
                  if (logo != null)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 8),
                      child: pw.Image(logo, height: 76, fit: pw.BoxFit.contain),
                    ),
                  pw.Text(
                    textoPdf(academia.nombre),
                    style: pw.TextStyle(font: serifNegrita, fontSize: 24, color: tinta),
                  ),
                ],
              ),
            ),
            pw.Spacer(flex: 2),
            pw.Center(
              child: pw.Text(
                'otorga el presente diploma a',
                style: pw.TextStyle(font: serif, fontSize: 16, color: gris),
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 60),
              child: pw.SizedBox(
                height: 66,
                // Un nombre largo se encoge antes que partirse en dos.
                child: pw.FittedBox(
                  fit: pw.BoxFit.scaleDown,
                  child: pw.Text(
                    textoPdf(d.alumno),
                    style: pw.TextStyle(font: serifNegrita, fontSize: 52, color: tinta),
                  ),
                ),
              ),
            ),
            pw.Spacer(),
            // La cinta ganada, de orilla a orilla.
            pw.Container(
              height: 36,
              decoration: pw.BoxDecoration(
                color: base,
                border: pw.Border.symmetric(
                  horizontal: pw.BorderSide(color: orilla, width: 0.8),
                ),
              ),
              child: punta == null
                  ? null
                  : pw.Align(
                      alignment: pw.Alignment.centerRight,
                      child: pw.Container(
                        width: 74,
                        margin: const pw.EdgeInsets.only(right: 60),
                        color: PdfColor.fromHex(punta),
                      ),
                    ),
            ),
            pw.Spacer(flex: 2),
            pw.Center(
              child: pw.Text(
                'por haber aprobado su examen y alcanzado el grado de',
                style: pw.TextStyle(font: serif, fontSize: 16, color: gris),
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Center(
              child: pw.Text(
                textoPdf(d.grado.nombre),
                style: pw.TextStyle(font: serifNegrita, fontSize: 30, color: tinta),
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Center(
              child: pw.Text(
                textoPdf('${examen.titulo}, ${fechaLegible(examen.fechaIso)}'),
                style: pw.TextStyle(font: serif, fontSize: 13, color: gris),
              ),
            ),
            pw.Spacer(flex: 3),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: <pw.Widget>[
                firma(
                  d.sinodal,
                  'Sinodal',
                  imagen: imagenPdfDesdeBase64(d.firmaBase64),
                ),
                firma(academia.nombre, 'Dirección'),
              ],
            ),
            pw.SizedBox(height: 34),
          ],
        ),
      ),
    );
  }
  return doc.save();
}
