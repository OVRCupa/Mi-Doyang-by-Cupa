import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Convierte el contenido CSV de la plantilla oficial en un libro de Excel
/// real (`.xlsx` OOXML) listo para abrir en Microsoft Excel, LibreOffice o
/// Google Sheets.
Uint8List csvAExcelXlsxBytes(String csv) {
  final limpio = csv.startsWith('\uFEFF') ? csv.substring(1) : csv;
  final lineas = limpio
      .split(RegExp(r'\r?\n'))
      .where((l) => l.trim().isNotEmpty)
      .toList();

  return filasAExcelBytes(
    <List<Object>>[for (final linea in lineas) _parsearLineaCsv(linea)],
    hoja: 'Alumnos',
  );
}

/// Libro de Excel con una hoja. La primera fila es el encabezado; los números
/// quedan como números, para poder sumarlos.
Uint8List filasAExcelBytes(List<List<Object>> filas, {required String hoja}) {
  final sheetXml = _construirSheetXml(filas);
  const contentTypesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
</Types>''';

  const relsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''';

  final workbookXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="${_escaparXml(hoja)}" sheetId="1" r:id="rId1"/>
  </sheets>
</workbook>''';

  const workbookRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>''';

  const stylesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <fonts count="2">
    <font><sz val="11"/><name val="Calibri"/></font>
    <font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
  </fonts>
  <fills count="3">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FF031D38"/></patternFill></fill>
  </fills>
  <borders count="1">
    <border><left/><right/><top/><bottom/><diagonal/></border>
  </borders>
  <cellStyleXfs count="1">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
  </cellStyleXfs>
  <cellXfs count="2">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>
  </cellXfs>
</styleSheet>''';

  final archive = Archive();
  void agregar(String path, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  agregar('[Content_Types].xml', contentTypesXml);
  agregar('_rels/.rels', relsXml);
  agregar('xl/workbook.xml', workbookXml);
  agregar('xl/_rels/workbook.xml.rels', workbookRelsXml);
  agregar('xl/styles.xml', stylesXml);
  agregar('xl/worksheets/sheet1.xml', sheetXml);

  final encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList(encoded);
}

List<String> _parsearLineaCsv(String linea) {
  final resultado = <String>[];
  final actual = StringBuffer();
  var enComillas = false;
  for (var i = 0; i < linea.length; i++) {
    final ch = linea[i];
    if (ch == '"') {
      if (enComillas && i + 1 < linea.length && linea[i + 1] == '"') {
        actual.write('"');
        i++;
      } else {
        enComillas = !enComillas;
      }
    } else if (ch == ',' && !enComillas) {
      resultado.add(actual.toString());
      actual.clear();
    } else {
      actual.write(ch);
    }
  }
  resultado.add(actual.toString());
  return resultado;
}

String _construirSheetXml(List<List<Object>> filas) {
  final buf = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
    )
    ..write('<sheetData>');

  for (var r = 0; r < filas.length; r++) {
    final rowNum = r + 1;
    final estilo = r == 0 ? ' s="1"' : '';
    buf.write('<row r="$rowNum">');
    final celdas = filas[r];
    for (var c = 0; c < celdas.length; c++) {
      final ref = '${_colLetra(c)}$rowNum';
      final celda = celdas[c];
      if (celda is num) {
        buf.write('<c r="$ref"$estilo><v>$celda</v></c>');
        continue;
      }
      final val = _escaparXml('$celda');
      buf.write('<c r="$ref" t="inlineStr"$estilo><is><t>$val</t></is></c>');
    }
    buf.write('</row>');
  }

  buf.write('</sheetData></worksheet>');
  return buf.toString();
}

String _colLetra(int index) {
  var n = index;
  var letras = '';
  while (n >= 0) {
    letras = String.fromCharCode(65 + (n % 26)) + letras;
    n = (n ~/ 26) - 1;
  }
  return letras;
}

String _escaparXml(String s) {
  return s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

/// Convierte los bytes de un libro de Excel real (`.xlsx` OOXML) en texto CSV
/// compatible con el importador de alumnos, sin requerir paquetes externos de Excel.
String excelXlsxBytesACsv(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);

  ArchiveFile? buscarArchivo(String nombreExacto, [RegExp? respaldo]) {
    for (final f in archive.files) {
      if (!f.isFile) continue;
      if (f.name == nombreExacto) return f;
    }
    if (respaldo != null) {
      for (final f in archive.files) {
        if (!f.isFile) continue;
        if (respaldo.hasMatch(f.name)) return f;
      }
    }
    return null;
  }

  final sharedStrings = <String>[];
  final sharedFile = buscarArchivo('xl/sharedStrings.xml');
  if (sharedFile != null) {
    final xml = utf8.decode(sharedFile.content as List<int>, allowMalformed: true);
    final siRegex = RegExp(r'<si\b[^>]*>(.*?)</si>', dotAll: true);
    final tRegex = RegExp(r'<t\b[^>]*>(.*?)</t>', dotAll: true);
    for (final m in siRegex.allMatches(xml)) {
      final inner = m.group(1) ?? '';
      final buf = StringBuffer();
      for (final tm in tRegex.allMatches(inner)) {
        buf.write(_desescaparXml(tm.group(1) ?? ''));
      }
      sharedStrings.add(buf.toString());
    }
  }

  final sheetFile = buscarArchivo(
    'xl/worksheets/sheet1.xml',
    RegExp(r'^xl/worksheets/sheet\d+\.xml$'),
  );
  if (sheetFile == null) {
    throw const FormatException('El archivo .xlsx no contiene una hoja de cálculo válida.');
  }

  final sheetXml = utf8.decode(sheetFile.content as List<int>, allowMalformed: true);
  final filas = <List<String>>[];
  final rowRegex = RegExp(r'<row\b[^>]*>(.*?)</row>', dotAll: true);
  final cellRegex = RegExp(
    r'<c\b([^>]*)(?:/>|>(.*?)</c>)',
    dotAll: true,
  );
  final rAttrRegex = RegExp(r'''r=['"]([A-Z]+)\d+['"]''');
  final tAttrRegex = RegExp(r'''t=['"]([^'"]+)['"]''');
  final vRegex = RegExp(r'<v\b[^>]*>(.*?)</v>', dotAll: true);
  final isTRegex = RegExp(r'<t\b[^>]*>(.*?)</t>', dotAll: true);

  for (final rm in rowRegex.allMatches(sheetXml)) {
    final rowBody = rm.group(1) ?? '';
    final mapaCols = <int, String>{};
    var maxCol = -1;
    var fallbackCol = 0;

    for (final cm in cellRegex.allMatches(rowBody)) {
      final attrs = cm.group(1) ?? '';
      final body = cm.group(2) ?? '';
      final rMatch = rAttrRegex.firstMatch(attrs);
      final colIdx = rMatch != null
          ? _colIndice(rMatch.group(1)!)
          : fallbackCol;
      fallbackCol = colIdx + 1;
      if (colIdx > maxCol) maxCol = colIdx;

      final tipo = tAttrRegex.firstMatch(attrs)?.group(1) ?? '';
      var valor = '';
      if (tipo == 'inlineStr') {
        final buf = StringBuffer();
        for (final tm in isTRegex.allMatches(body)) {
          buf.write(_desescaparXml(tm.group(1) ?? ''));
        }
        valor = buf.toString();
      } else {
        final rawV = _desescaparXml(vRegex.firstMatch(body)?.group(1) ?? '');
        if (tipo == 's') {
          final idx = int.tryParse(rawV.trim());
          if (idx != null && idx >= 0 && idx < sharedStrings.length) {
            valor = sharedStrings[idx];
          }
        } else if (tipo == 'b') {
          valor = rawV.trim() == '1' ? 'SI' : 'NO';
        } else {
          valor = rawV;
        }
      }
      mapaCols[colIdx] = valor.trim();
    }

    if (maxCol < 0) continue;
    final fila = List<String>.generate(maxCol + 1, (i) => mapaCols[i] ?? '');
    if (fila.every((c) => c.isEmpty)) continue;
    filas.add(fila);
  }

  if (filas.isEmpty) return '';

  // Convierte seriales numéricos de Excel en columnas de fecha de nacimiento a DD/MM/AAAA.
  final encabezados = filas.first.map((e) => e.toLowerCase()).toList();
  final colsFecha = <int>{
    for (var i = 0; i < encabezados.length; i++)
      if (encabezados[i].contains('nacimiento') || encabezados[i].contains('fecha'))
        i,
  };
  for (var r = 1; r < filas.length; r++) {
    for (final c in colsFecha) {
      if (c >= filas[r].length) continue;
      final v = filas[r][c];
      final numSerial = double.tryParse(v);
      if (numSerial != null && numSerial >= 1000 && numSerial <= 80000) {
        filas[r][c] = _excelSerialAFecha(numSerial.floor());
      }
    }
  }

  final out = StringBuffer();
  for (final fila in filas) {
    out.writeln(fila.map(_escaparCsv).join(','));
  }
  return out.toString();
}

int _colIndice(String letras) {
  var res = 0;
  for (var i = 0; i < letras.length; i++) {
    res = res * 26 + (letras.codeUnitAt(i) - 64);
  }
  return res - 1;
}

String _desescaparXml(String s) {
  return s
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
}

String _excelSerialAFecha(int serial) {
  final base = DateTime.utc(1899, 12, 30);
  final dt = base.add(Duration(days: serial));
  final d = dt.day.toString().padLeft(2, '0');
  final m = dt.month.toString().padLeft(2, '0');
  return '$d/$m/${dt.year}';
}

String _escaparCsv(String celda) {
  if (celda.contains(',') || celda.contains('"') || celda.contains('\n')) {
    return '"${celda.replaceAll('"', '""')}"';
  }
  return celda;
}
