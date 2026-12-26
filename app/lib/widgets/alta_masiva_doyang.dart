import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/generador_excel_plantilla.dart';
import '../servicios/utilidades_externas.dart';
import '../theme/tema_doyang.dart';
import 'campo_fecha_calendario.dart';

/// Abre el modal de Alta Masiva de 3 pasos (Elegir archivo -> Revisar lista -> Listo),
/// con soporte directo para archivos Excel `.xlsx`, `.csv` y Google Sheets.
Future<void> mostrarModalAltaMasiva(
  BuildContext context, {
  required ControladorDoyang ctrl,
  void Function(String alumnoId)? onVerFichaAlumno,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DialogoAltaMasiva3Pasos(
      ctrl: ctrl,
      onVerFichaAlumno: onVerFichaAlumno,
    ),
  );
}

class _DialogoAltaMasiva3Pasos extends StatefulWidget {
  final ControladorDoyang ctrl;
  final void Function(String alumnoId)? onVerFichaAlumno;

  const _DialogoAltaMasiva3Pasos({
    required this.ctrl,
    this.onVerFichaAlumno,
  });

  @override
  State<_DialogoAltaMasiva3Pasos> createState() =>
      _DialogoAltaMasiva3PasosState();
}

enum _FiltroAltaMasiva { todos, listos, faltanDatos, conError, yaRegistrados }

class _DialogoAltaMasiva3PasosState extends State<_DialogoAltaMasiva3Pasos> {
  int _paso = 1; // 1 = Elegir archivo, 2 = Revisar, 3 = Listo
  String _nombreArchivo = '';
  List<FilaPreviaImportacionCsv> _filas = <FilaPreviaImportacionCsv>[];
  _FiltroAltaMasiva _filtro = _FiltroAltaMasiva.todos;
  int _limiteVisible = 7;

  final _sheetsUrlCtrl = TextEditingController();
  final _csvManualCtrl = TextEditingController();
  bool _cargando = false;
  bool _mostrarCsvManual = false;
  String? _error;
  ResultadoImportacionCsv? _resultadoFinal;

  @override
  void dispose() {
    _sheetsUrlCtrl.dispose();
    _csvManualCtrl.dispose();
    super.dispose();
  }

  Future<void> _elegirArchivo() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final seleccionado = await seleccionarArchivoExcelOCsv();
      if (seleccionado == null) {
        if (mounted) setState(() => _cargando = false);
        return;
      }
      final nombre = seleccionado.nombre;
      final esXlsx = nombre.toLowerCase().endsWith('.xlsx');
      final csv = esXlsx
          ? excelXlsxBytesACsv(seleccionado.bytes)
          : utf8.decode(seleccionado.bytes, allowMalformed: true);
      _cargarDesdeCsv(csv, nombreArchivo: nombre);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'No se pudo leer el archivo: $e';
      });
    }
  }

  Future<void> _cargarDesdeGoogleSheets() async {
    final url = normalizarUrlGoogleSheetsCsv(_sheetsUrlCtrl.text);
    if (url.isEmpty) {
      setState(() => _error = 'Pega el enlace o ID de tu hoja de Google Sheets.');
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final csv = await descargarTextoHttp(url);
      if (!mounted) return;
      _cargarDesdeCsv(csv, nombreArchivo: 'Google Sheets.csv');
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'No se pudo descargar de Google Sheets: $e';
      });
    }
  }

  void _cargarDesdeCsv(String csv, {required String nombreArchivo}) {
    final filas = widget.ctrl.previsualizarImportacionExcelCsv(csv);
    if (filas.isEmpty) {
      setState(() {
        _cargando = false;
        _error =
            'El archivo no tiene filas de alumnos o faltan los encabezados de la plantilla.';
      });
      return;
    }
    setState(() {
      _cargando = false;
      _error = null;
      _nombreArchivo = nombreArchivo;
      _filas = filas;
      _filtro = _FiltroAltaMasiva.todos;
      _limiteVisible = 7;
      _permisoConfirmado = false;
      _faltoPermiso = false;
      _paso = 2;
    });
  }

  bool _permisoConfirmado = false;
  bool _faltoPermiso = false;

  List<FilaPreviaImportacionCsv> get _filasActivas =>
      _filas.where((f) => !f.descartada).toList();

  List<FilaPreviaImportacionCsv> get _filasListas =>
      _filasActivas.where((f) => f.esValida).toList();

  List<FilaPreviaImportacionCsv> get _filasCompletas =>
      _filasActivas.where((f) => f.esValida && !f.tieneFaltantesRevision).toList();

  List<FilaPreviaImportacionCsv> get _filasFaltanDatos =>
      _filasActivas.where((f) => f.tieneFaltantesRevision).toList();

  List<FilaPreviaImportacionCsv> get _filasYaRegistradas => _filasActivas
      .where((f) => f.errorValidacion != null && f.idAlumnoExistente != null)
      .toList();

  List<FilaPreviaImportacionCsv> get _filasConError => _filasActivas
      .where((f) => f.errorValidacion != null && f.idAlumnoExistente == null)
      .toList();

  List<FilaPreviaImportacionCsv> get _filasFiltradas {
    switch (_filtro) {
      case _FiltroAltaMasiva.listos:
        return _filasCompletas;
      case _FiltroAltaMasiva.faltanDatos:
        return _filasFaltanDatos;
      case _FiltroAltaMasiva.conError:
        return _filasConError;
      case _FiltroAltaMasiva.yaRegistrados:
        return _filasYaRegistradas;
      case _FiltroAltaMasiva.todos:
        return _filasActivas;
    }
  }

  void _revalidarTodo() {
    for (final f in _filas) {
      widget.ctrl.revalidarFilaPreviaCsv(f, _filas);
    }
  }

  Future<void> _corregirFila(FilaPreviaImportacionCsv fila) async {
    final nombre = TextEditingController(text: fila.nombreAlumno);
    final apellidos = TextEditingController(text: fila.apellidosAlumno);
    final nacimiento = TextEditingController(text: fila.fechaNacimiento);
    final rama = TextEditingController(text: fila.rama);
    final grado = TextEditingController(text: fila.grado);
    final grupo = TextEditingController(text: fila.grupoHorario);
    final tutor = TextEditingController(text: fila.nombreTutor);
    final whatsapp = TextEditingController(text: fila.whatsappTutor);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Corregir fila #${fila.numeroFila}'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: nombre,
                  decoration: const InputDecoration(labelText: 'Nombre(s) del alumno'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: apellidos,
                  decoration: const InputDecoration(labelText: 'Apellidos'),
                ),
                const SizedBox(height: 8),
                CampoFechaCalendario(
                  controller: nacimiento,
                  labelText: 'Fecha de nacimiento (DD/MM/AAAA)',
                  esFechaNacimiento: true,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: rama,
                  decoration: const InputDecoration(labelText: 'Rama (Varonil / Femenil)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: grado,
                  decoration: const InputDecoration(labelText: 'Cinta actual (opcional)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: grupo,
                  decoration: const InputDecoration(labelText: 'Grupo (opcional)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: tutor,
                  decoration: const InputDecoration(labelText: 'Nombre del tutor'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: whatsapp,
                  decoration: const InputDecoration(labelText: 'WhatsApp (10 dígitos)'),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Guardar corrección'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        fila.nombreAlumno = nombre.text.trim();
        fila.apellidosAlumno = apellidos.text.trim();
        fila.fechaNacimiento = nacimiento.text.trim();
        fila.rama = rama.text.trim();
        fila.grado = grado.text.trim();
        fila.grupoHorario =
            grupo.text.trim().isEmpty ? 'General' : grupo.text.trim();
        fila.nombreTutor = tutor.text.trim();
        fila.whatsappTutor = whatsapp.text.trim();
        _revalidarTodo();
      });
    }
  }

  Future<void> _descargarPlantilla() async {
    final csv = widget.ctrl.generarPlantillaExcelCsv();
    final bytes = csvAExcelXlsxBytes(csv);
    await descargarArchivoBinario('Plantilla_Alumnos_Mi_Doyang.xlsx', bytes);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Plantilla Excel Plantilla_Alumnos_Mi_Doyang.xlsx descargada.'),
        ),
      );
    }
  }

  Future<void> _importarListos() async {
    final validas = _filasListas;
    if (validas.isEmpty) return;
    if (validas.any((f) => f.faltaPermiso) && !_permisoConfirmado) {
      setState(() => _faltoPermiso = true);
      return;
    }
    final res = widget.ctrl.guardarFilasPreviaCsv(
      validas,
      permisoConfirmado: _permisoConfirmado,
    );
    if (!mounted) return;
    setState(() {
      _resultadoFinal = res;
      _paso = 3;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width;
    final esEscritorio = ancho >= 880;
    final maxW = esEscritorio ? 940.0 : 520.0;

    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: EdgeInsets.zero,
      contentPadding: EdgeInsets.fromLTRB(
        esEscritorio ? 24 : 16,
        12,
        esEscritorio ? 24 : 16,
        12,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _construirEncabezado(),
          const Divider(height: 1, color: ColoresDoyang.bordePiedra),
        ],
      ),
      content: SizedBox(
        width: maxW,
        child: SingleChildScrollView(
          child: _paso == 1
              ? _construirPaso1(esEscritorio)
              : _paso == 2
                  ? _construirPaso2(esEscritorio)
                  : _construirPaso3(),
        ),
      ),
      actions: <Widget>[
        _construirPie(),
      ],
    );
  }

  Widget _construirEncabezado() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 16, 14),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'ALTA MASIVA DE ALUMNOS',
                  style: TipografiaDoyang.tituloSeccion(
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    _IndicadorPaso(num: '1', texto: 'Elegir archivo', activo: _paso == 1, hecho: _paso > 1),
                    const Icon(Icons.chevron_right_rounded, size: 16, color: ColoresDoyang.tintaGrafito),
                    _IndicadorPaso(num: '2', texto: 'Revisar la lista', activo: _paso == 2, hecho: _paso > 2),
                    const Icon(Icons.chevron_right_rounded, size: 16, color: ColoresDoyang.tintaGrafito),
                    _IndicadorPaso(num: '3', texto: 'Listo', activo: _paso == 3, hecho: false),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('btn-cerrar-alta-masiva'),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  Widget _construirPaso1(bool esEscritorio) {
    final obligatorias = <String>[
      'Nombre(s) del alumno',
      'Apellidos',
      'Fecha de nacimiento',
      'Rama',
      'Tutor',
      'WhatsApp',
    ];
    final opcionales = <String>[
      'Cinta actual',
      'Grupo',
      'WhatsApp alterno',
      'Correo del tutor',
      'Datos médicos',
    ];

    final panelColumnas = Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ColoresDoyang.papelDobok,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Columnas del formato',
            style: TipografiaDoyang.etiqueta(color: ColoresDoyang.tintaCinturonNegro),
          ),
          const SizedBox(height: 6),
          Text(
            'Puedes llenar el formato oficial o subir tu propia hoja de Excel (.xlsx) o .csv directamente. Si pones el nombre completo en una sola columna, lo dividimos en nombre y apellidos.',
            style: TipografiaDoyang.metadato(color: ColoresDoyang.tintaGrafito),
          ),
          const SizedBox(height: 12),
          Text(
            'Obligatorias',
            style: TipografiaDoyang.metadato(
              color: ColoresDoyang.tintaCinturonNegro,
              peso: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: obligatorias
                .map(
                  (t) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.fondoAzulSuave,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      t,
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.azulChung,
                        peso: FontWeight.w600,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          Text(
            'Opcionales',
            style: TipografiaDoyang.metadato(
              color: ColoresDoyang.tintaGrafito,
              peso: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: opcionales
                .map(
                  (t) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: ColoresDoyang.bordePiedra),
                    ),
                    child: Text(
                      t,
                      style: TipografiaDoyang.metadato(color: ColoresDoyang.tintaGrafito),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const Key('btn-descargar-plantilla-excel'),
            onPressed: _descargarPlantilla,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 46),
              backgroundColor: Colors.white,
            ),
            icon: const Icon(Icons.download_rounded),
            label: const Text('Descargar formato de Excel (.xlsx)'),
          ),
        ],
      ),
    );

    final panelArchivo = Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 26),
            decoration: BoxDecoration(
              color: ColoresDoyang.fondoAzulSuave.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: ColoresDoyang.azulChung.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              children: <Widget>[
                const Icon(
                  Icons.table_view_rounded,
                  size: 38,
                  color: ColoresDoyang.azulChung,
                ),
                const SizedBox(height: 10),
                Text(
                  'Sube tu archivo de Excel (.xlsx) o .csv',
                  textAlign: TextAlign.center,
                  style: TipografiaDoyang.etiqueta(
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Ya no necesitas convertirlo a CSV: aceptamos .xlsx directo.',
                  textAlign: TextAlign.center,
                  style: TipografiaDoyang.metadato(color: ColoresDoyang.tintaGrafito),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('btn-elegir-archivo-xlsx-csv'),
                  onPressed: _cargando ? null : _elegirArchivo,
                  icon: _cargando
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_file_rounded),
                  label: const Text('Elegir archivo (.xlsx o .csv)'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('btn-toggle-csv-manual'),
              onPressed: () =>
                  setState(() => _mostrarCsvManual = !_mostrarCsvManual),
              child: const Text('O pegar texto CSV / tabla manualmente'),
            ),
          ),
          if (_mostrarCsvManual) ...<Widget>[
            TextField(
              key: const Key('input-pegar-csv-alta-masiva'),
              controller: _csvManualCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Pega aquí los renglones con encabezados...',
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                key: const Key('btn-revisar-csv-manual'),
                onPressed: () => _cargarDesdeCsv(
                  _csvManualCtrl.text,
                  nombreArchivo: 'Lista pegada.csv',
                ),
                child: const Text('Revisar lista'),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'O importa desde Google Sheets',
            style: TipografiaDoyang.etiqueta(color: ColoresDoyang.tintaCinturonNegro),
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: const Key('input-google-sheets-alta-masiva'),
                  controller: _sheetsUrlCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Pega el enlace de Google Sheets',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: const Key('btn-importar-sheets-alta-masiva'),
                onPressed: _cargando ? null : _cargarDesdeGoogleSheets,
                child: const Text('Traer'),
              ),
            ],
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ColoresDoyang.fondoHongSuave,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _error!,
                style: TipografiaDoyang.metadato(color: ColoresDoyang.selloHong),
              ),
            ),
          ],
        ],
      ),
    );

    if (esEscritorio) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(flex: 5, child: panelColumnas),
          const SizedBox(width: 18),
          Expanded(flex: 6, child: panelArchivo),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        panelArchivo,
        const SizedBox(height: 14),
        panelColumnas,
      ],
    );
  }

  Widget _construirPaso2(bool esEscritorio) {
    final total = _filasActivas.length;
    final listos = _filasCompletas.length;
    final faltanDatos = _filasFaltanDatos.length;
    final conError = _filasConError.length;
    final yaReg = _filasYaRegistradas.length;
    final filtradas = _filasFiltradas;
    final visibles = filtradas.take(_limiteVisible).toList();
    final restantes = filtradas.length - visibles.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.description_outlined, size: 18, color: ColoresDoyang.azulChung),
                const SizedBox(width: 6),
                Text(
                  '$_nombreArchivo · $total ${total == 1 ? "fila" : "filas"}',
                  style: TipografiaDoyang.etiqueta(
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
              ],
            ),
            TextButton.icon(
              onPressed: () => setState(() => _paso = 1),
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              label: const Text('Cambiar archivo'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            _ChipFiltroAlta(
              etiqueta: 'Todos ($total)',
              seleccionado: _filtro == _FiltroAltaMasiva.todos,
              alTocar: () => setState(() => _filtro = _FiltroAltaMasiva.todos),
            ),
            _ChipFiltroAlta(
              etiqueta: 'Listos ($listos)',
              color: ColoresDoyang.jadeAprobado,
              seleccionado: _filtro == _FiltroAltaMasiva.listos,
              alTocar: () => setState(() => _filtro = _FiltroAltaMasiva.listos),
            ),
            _ChipFiltroAlta(
              etiqueta: 'Faltan datos ($faltanDatos)',
              color: ColoresDoyang.ambarTatami,
              seleccionado: _filtro == _FiltroAltaMasiva.faltanDatos,
              alTocar: () =>
                  setState(() => _filtro = _FiltroAltaMasiva.faltanDatos),
            ),
            _ChipFiltroAlta(
              etiqueta: 'Con error ($conError)',
              color: ColoresDoyang.selloHong,
              seleccionado: _filtro == _FiltroAltaMasiva.conError,
              alTocar: () => setState(() => _filtro = _FiltroAltaMasiva.conError),
            ),
            _ChipFiltroAlta(
              etiqueta: 'Ya registrados ($yaReg)',
              color: ColoresDoyang.ambarTatami,
              seleccionado: _filtro == _FiltroAltaMasiva.yaRegistrados,
              alTocar: () =>
                  setState(() => _filtro = _FiltroAltaMasiva.yaRegistrados),
            ),
          ],
        ),
        if (faltanDatos > 0) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ColoresDoyang.fondoAmbarSuave,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Basta con nombre, apellidos, rama y cinta actual para guardar. Quienes no traigan fecha de nacimiento o datos del tutor se guardan con Revisión necesaria y pueden presentar examen.',
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.ambarTatami,
                peso: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (_filasListas.any((f) => f.faltaPermiso))
          CheckboxListTile(
            key: const Key('alta-masiva-permiso'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _permisoConfirmado,
            onChanged: (v) => setState(() {
              _permisoConfirmado = v ?? false;
              _faltoPermiso = false;
            }),
            title: const Text(
              'Confirmo que el papá, mamá o tutor de cada alumno autorizó su '
              'registro y aceptó el aviso de privacidad.',
            ),
          ),
        const SizedBox(height: 14),
        for (final fila in visibles) _construirFilaRevision(fila, esEscritorio),
        if (restantes > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton(
              onPressed: () => setState(() => _limiteVisible += 15),
              child: Text('Ver $restantes más'),
            ),
          ),
      ],
    );
  }

  Widget _construirFilaRevision(
    FilaPreviaImportacionCsv fila,
    bool esEscritorio,
  ) {
    final esYaRegistrado = fila.idAlumnoExistente != null;
    final esFaltaDatos = fila.tieneFaltantesRevision;
    final tieneError = fila.errorValidacion != null && !esYaRegistrado;
    final fondo = (esYaRegistrado || esFaltaDatos)
        ? ColoresDoyang.fondoAmbarSuave.withValues(alpha: 0.55)
        : tieneError
            ? ColoresDoyang.fondoHongSuave.withValues(alpha: 0.55)
            : Colors.white;
    final borde = (esYaRegistrado || esFaltaDatos)
        ? ColoresDoyang.ambarTatami.withValues(alpha: 0.45)
        : tieneError
            ? ColoresDoyang.selloHong.withValues(alpha: 0.45)
            : ColoresDoyang.bordePiedra;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '#${fila.numeroFila}',
                style: TipografiaDoyang.metadato(
                  color: ColoresDoyang.tintaGrafito,
                  peso: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      '${fila.nombreAlumno} ${fila.apellidosAlumno}'.trim().isEmpty
                          ? '(Sin nombre)'
                          : '${fila.nombreAlumno} ${fila.apellidosAlumno}'.trim(),
                      style: TipografiaDoyang.etiqueta(
                        color: ColoresDoyang.tintaCinturonNegro,
                      ),
                    ),
                    Text(
                      'Nac: ${fila.fechaNacimiento.isEmpty ? "—" : fila.fechaNacimiento}',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.tintaGrafito,
                      ),
                    ),
                    Text(
                      'Rama: ${fila.rama.isEmpty ? "—" : fila.rama}',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.tintaGrafito,
                      ),
                    ),
                    if (fila.grado.isNotEmpty)
                      Text(
                        'Cinta: ${fila.grado}',
                        style: TipografiaDoyang.metadato(
                          color: ColoresDoyang.tintaGrafito,
                        ),
                      ),
                    Text(
                      'Grupo: ${fila.grupoHorario}',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.tintaGrafito,
                      ),
                    ),
                    Text(
                      'Tutor: ${fila.nombreTutor.isEmpty ? "—" : fila.nombreTutor} · ${fila.whatsappTutor.isEmpty ? "—" : fila.whatsappTutor}',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.tintaGrafito,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (fila.esValida && !esFaltaDatos)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: ColoresDoyang.fondoJadeSuave,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Listo',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.jadeAprobado,
                      peso: FontWeight.w700,
                    ),
                  ),
                ),
              if (esFaltaDatos) ...<Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: ColoresDoyang.fondoAmbarSuave,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Se guarda',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.ambarTatami,
                      peso: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _corregirFila(fila),
                  child: const Text('Completar'),
                ),
              ],
              if (tieneError)
                TextButton(
                  onPressed: () => _corregirFila(fila),
                  child: const Text('Corregir'),
                ),
              if (esYaRegistrado && widget.onVerFichaAlumno != null)
                TextButton(
                  onPressed: () {
                    final id = fila.idAlumnoExistente!;
                    Navigator.of(context).pop();
                    widget.onVerFichaAlumno!(id);
                  },
                  child: const Text('Ver su ficha'),
                ),
              IconButton(
                tooltip: 'Quitar de esta carga',
                onPressed: () => setState(() {
                  fila.descartada = true;
                  _revalidarTodo();
                }),
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
              ),
            ],
          ),
          if (esFaltaDatos) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'Faltan ${fila.faltantesRevision.join(", ")}. Se guarda con revisión necesaria.',
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.ambarTatami,
                peso: FontWeight.w600,
              ),
            ),
          ],
          if (fila.errorValidacion != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              fila.errorValidacion!,
              style: TipografiaDoyang.metadato(
                color: esYaRegistrado
                    ? ColoresDoyang.ambarTatami
                    : ColoresDoyang.selloHong,
                peso: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _construirPaso3() {
    final res = _resultadoFinal;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Column(
            children: <Widget>[
              Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: ColoresDoyang.fondoJadeSuave,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 36,
                  color: ColoresDoyang.jadeAprobado,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '¡Alta masiva lista!',
                style: TipografiaDoyang.tituloSeccion(
                  color: ColoresDoyang.tintaCinturonNegro,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Se registraron ${res?.alumnosRegistrados ?? 0} alumnos en ${res?.familiasCreadas ?? 0} familias. Ya aparecen en tu lista de integrantes y en recepción.',
                textAlign: TextAlign.center,
                style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirPie() {
    final noListos = _filasConError.length + _filasYaRegistradas.length;
    final listos = _filasListas.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      child: _paso == 1
          ? Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
              ],
            )
          : _paso == 2
              ? Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    TextButton(
                      onPressed: () => setState(() => _paso = 1),
                      child: const Text('Atrás'),
                    ),
                    if (_faltoPermiso)
                      Text(
                        'Falta marcar que tienes el permiso de los tutores.',
                        style: TipografiaDoyang.metadato(
                          color: ColoresDoyang.selloHong,
                          peso: FontWeight.w700,
                        ),
                      ),
                    if (noListos > 0 || _filasFaltanDatos.isNotEmpty)
                      Text(
                        [
                          if (noListos > 0)
                            'Los $noListos marcados no se guardan hasta que los corrijas o los quites.',
                          if (_filasFaltanDatos.isNotEmpty)
                            '${_filasFaltanDatos.length} se guardan con revisión necesaria.',
                        ].join(' '),
                        style: TipografiaDoyang.metadato(
                          color: ColoresDoyang.tintaGrafito,
                        ),
                      ),
                    FilledButton(
                      key: const Key('btn-confirmar-alta-masiva'),
                      onPressed: listos == 0 ? null : _importarListos,
                      child: Text(
                        'Dar de alta a $listos ${listos == 1 ? "alumno" : "alumnos"}',
                      ),
                    ),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Listo'),
                    ),
                  ],
                ),
    );
  }
}

class _IndicadorPaso extends StatelessWidget {
  final String num;
  final String texto;
  final bool activo;
  final bool hecho;

  const _IndicadorPaso({
    required this.num,
    required this.texto,
    required this.activo,
    required this.hecho,
  });

  @override
  Widget build(BuildContext context) {
    final bg = hecho
        ? ColoresDoyang.jadeAprobado
        : activo
            ? ColoresDoyang.azulChung
            : ColoresDoyang.papelDobok;
    final fg = (activo || hecho) ? Colors.white : ColoresDoyang.tintaGrafito;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Text(
            hecho ? '✓' : num,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          texto,
          style: TipografiaDoyang.metadato(
            color: activo
                ? ColoresDoyang.tintaCinturonNegro
                : ColoresDoyang.tintaGrafito,
            peso: activo ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _ChipFiltroAlta extends StatelessWidget {
  final String etiqueta;
  final bool seleccionado;
  final Color? color;
  final VoidCallback alTocar;

  const _ChipFiltroAlta({
    required this.etiqueta,
    required this.seleccionado,
    required this.alTocar,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? ColoresDoyang.azulChung;
    return ChoiceChip(
      label: Text(etiqueta),
      selected: seleccionado,
      onSelected: (_) => alTocar(),
      selectedColor: c.withValues(alpha: 0.14),
      labelStyle: TipografiaDoyang.metadato(
        color: seleccionado ? c : ColoresDoyang.tintaGrafito,
        peso: seleccionado ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}
