import 'dart:typed_data';

import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'generador_excel_plantilla.dart';
import 'pdf_comun.dart';

/// Un renglón del reporte. [numero] es lo que va en Excel, para poder sumarlo.
typedef RenglonReporte = ({String concepto, String valor, num? numero});
typedef SeccionReporte = ({String titulo, List<RenglonReporte> renglones});

const _meses = <String>[
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto',
  'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
];

/// `2027-01` como "Enero 2027".
String nombreDelMes(String periodo) {
  final p = periodo.split('-');
  return '${_meses[int.parse(p[1]) - 1]} ${p[0]}';
}

String _tipo(TipoCargo t) => switch (t) {
      TipoCargo.mensualidad => 'Mensualidades',
      TipoCargo.inscripcion => 'Inscripciones',
      TipoCargo.examenGrado => 'Exámenes',
      TipoCargo.equipo => 'Equipo',
      TipoCargo.torneo => 'Torneos',
      TipoCargo.otro => 'Otros cobros',
    };

String _metodo(MetodoPago m) => switch (m) {
      MetodoPago.efectivo => 'En efectivo',
      MetodoPago.transferencia => 'Por transferencia',
      MetodoPago.terminal => 'Con terminal',
    };

/// El mismo contenido para la pantalla, el PDF y Excel.
List<SeccionReporte> seccionesDelReporte(ReporteMes r) {
  RenglonReporte dinero(String c, int centavos) =>
      (concepto: c, valor: formatearMxn(centavos), numero: centavos / 100);
  RenglonReporte cuenta(String c, int n) => (concepto: c, valor: '$n', numero: n);
  return <SeccionReporte>[
    (
      titulo: 'Resumen',
      renglones: <RenglonReporte>[
        dinero('Cobrado', r.cobradoCentavos),
        dinero('Gastos', r.gastosCentavos),
        dinero('Sueldos', r.sueldosCentavos),
        dinero('Quedó', r.quedoCentavos),
      ],
    ),
    (
      titulo: 'De qué se cobró',
      renglones: <RenglonReporte>[
        for (final e in r.cobradoPorTipo.entries)
          if (e.value > 0) dinero(_tipo(e.key), e.value),
      ],
    ),
    (
      titulo: 'Cómo pagaron',
      renglones: <RenglonReporte>[
        for (final e in r.cobradoPorMetodo.entries)
          if (e.value > 0) dinero(_metodo(e.key), e.value),
        cuenta('Recibos', r.recibos),
        if (r.recibosCancelados > 0)
          cuenta('Recibos cancelados (no suman)', r.recibosCancelados),
      ],
    ),
    (
      titulo: 'En qué se gastó',
      renglones: <RenglonReporte>[
        for (final e in r.gastosPorCategoria.entries) dinero(e.key.etiqueta, e.value),
      ],
    ),
    (
      titulo: 'Mensualidades del mes',
      renglones: <RenglonReporte>[
        dinero('Cargadas', r.mensualidadesCentavos),
        dinero('Ya pagadas', r.mensualidadesPagadasCentavos),
        dinero('Lo que deben las familias hoy, de todo', r.porCobrarHoyCentavos),
      ],
    ),
    (
      titulo: 'Alumnos',
      renglones: <RenglonReporte>[
        cuenta('Altas', r.altas),
        cuenta('Bajas', r.bajas),
        cuenta('Activos hoy', r.alumnosActivosHoy),
        if (r.prospectosNuevos > 0) cuenta('Prospectos nuevos', r.prospectosNuevos),
        if (r.prospectosInscritos > 0)
          cuenta('Prospectos que se inscribieron', r.prospectosInscritos),
      ],
    ),
    (
      titulo: 'Asistencia por grupo',
      renglones: <RenglonReporte>[
        for (final g in r.grupos)
          (
            concepto: '${g.nombre} (${g.alumnos} ${g.alumnos == 1 ? 'alumno' : 'alumnos'})',
            valor: g.asistenciaPct == null ? 'Sin pase de lista' : '${g.asistenciaPct}%',
            numero: null,
          ),
      ],
    ),
  ].where((s) => s.renglones.isNotEmpty).toList();
}

Future<Uint8List> generarPdfReporteMes(AcademiaConfig academia, ReporteMes r) {
  final tinta = PdfColor.fromHex('#031D38');
  final linea = PdfColor.fromHex('#DDD6CA');
  final doc = pw.Document(title: 'Reporte ${nombreDelMes(r.periodo)}')
    ..addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(44),
        build: (_) => <pw.Widget>[
          pw.Text(
            nombreDelMes(r.periodo),
            style: pw.TextStyle(
              fontSize: 24,
              fontWeight: pw.FontWeight.bold,
              color: tinta,
            ),
          ),
          pw.Text(textoPdf(academia.nombre), style: const pw.TextStyle(fontSize: 12)),
          for (final s in seccionesDelReporte(r)) ...<pw.Widget>[
            pw.SizedBox(height: 16),
            pw.Text(
              s.titulo,
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: tinta,
              ),
            ),
            pw.SizedBox(height: 4),
            for (final x in s.renglones)
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                decoration: pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(color: linea, width: 0.6)),
                ),
                child: pw.Row(
                  children: <pw.Widget>[
                    pw.Expanded(
                      child: pw.Text(
                        textoPdf(x.concepto),
                        style: const pw.TextStyle(fontSize: 11),
                      ),
                    ),
                    pw.Text(
                      textoPdf(x.valor),
                      style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  return doc.save();
}

Uint8List generarExcelReporteMes(ReporteMes r) => filasAExcelBytes(
      <List<Object>>[
        <Object>['Sección', 'Concepto', 'Valor'],
        for (final s in seccionesDelReporte(r))
          for (final x in s.renglones)
            <Object>[s.titulo, x.concepto, x.numero ?? x.valor],
      ],
      hoja: nombreDelMes(r.periodo),
    );
