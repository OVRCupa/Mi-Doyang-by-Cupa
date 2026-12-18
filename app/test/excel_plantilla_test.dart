import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_doyang_app/servicios/generador_excel_plantilla.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  test('csvAExcelXlsxBytes genera un libro .xlsx válido con los encabezados de plantilla', () {
    final csv = generarPlantillaExcelCsvAlumnos(conEjemplo: true);
    final bytes = csvAExcelXlsxBytes(csv);
    expect(bytes.length, greaterThan(500));

    final archivoZip = ZipDecoder().decodeBytes(bytes);
    final nombres = archivoZip.files.map((f) => f.name).toSet();
    expect(nombres, contains('[Content_Types].xml'));
    expect(nombres, contains('xl/workbook.xml'));
    expect(nombres, contains('xl/worksheets/sheet1.xml'));

    final sheetFile =
        archivoZip.files.firstWhere((f) => f.name == 'xl/worksheets/sheet1.xml');
    final sheetXml = utf8.decode(sheetFile.content as List<int>);
    expect(sheetXml, contains('nombre_tutor'));
    expect(sheetXml, contains('whatsapp_tutor'));
    expect(sheetXml, contains('nombre_alumno'));
    expect(sheetXml, contains('Valentina'));
  });

  test('excelXlsxBytesACsv lee directamente archivos .xlsx con sharedStrings y fechas seriales', () {
    final csvOriginal = generarPlantillaExcelCsvAlumnos(conEjemplo: true);
    final bytesRoundtrip = csvAExcelXlsxBytes(csvOriginal);
    final csvLeido = excelXlsxBytesACsv(bytesRoundtrip);
    expect(csvLeido, contains('nombre_tutor,whatsapp_tutor'));
    expect(csvLeido, contains('María Gómez Ruiz,5512345678'));

    // Libro con sharedStrings.xml y serial numérico de fecha (42597 = 15/08/2016)
    final arch = Archive();
    void add(String name, String xml) {
      final b = utf8.encode(xml);
      arch.addFile(ArchiveFile(name, b.length, b));
    }
    add('xl/sharedStrings.xml', '''<?xml version="1.0" encoding="UTF-8"?>
<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="6" uniqueCount="6">
  <si><t>nombre_tutor</t></si>
  <si><t>whatsapp_tutor</t></si>
  <si><t>nombre_alumno</t></si>
  <si><t>apellidos_alumno</t></si>
  <si><t>fecha_nacimiento</t></si>
  <si><t>rama</t></si>
  <si><t>Carlos Pérez</t></si>
  <si><t>Sofía</t></si>
  <si><t>Pérez López</t></si>
  <si><t>femenil</t></si>
</sst>''');
    add('xl/worksheets/sheet1.xml', '''<?xml version="1.0" encoding="UTF-8"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>
    <row r="1">
      <c r="A1" t="s"><v>0</v></c>
      <c r="B1" t="s"><v>1</v></c>
      <c r="C1" t="s"><v>2</v></c>
      <c r="D1" t="s"><v>3</v></c>
      <c r="E1" t="s"><v>4</v></c>
      <c r="F1" t="s"><v>5</v></c>
    </row>
    <row r="2">
      <c r="A2" t="s"><v>6</v></c>
      <c r="B2"><v>5511223344</v></c>
      <c r="C2" t="s"><v>7</v></c>
      <c r="D2" t="s"><v>8</v></c>
      <c r="E2"><v>42597</v></c>
      <c r="F2" t="s"><v>9</v></c>
    </row>
  </sheetData>
</worksheet>''');
    final xlsxBytes = Uint8List.fromList(ZipEncoder().encode(arch));
    final csvParsed = excelXlsxBytesACsv(xlsxBytes);
    expect(csvParsed, contains('Carlos Pérez,5511223344,Sofía,Pérez López,15/08/2016,femenil'));
  });
}
