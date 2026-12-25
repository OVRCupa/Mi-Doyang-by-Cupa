import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/tema_doyang.dart';
import 'campo_fecha_calendario.dart';
import 'dialogo_rubros_examen.dart';

/// Crea un examen. Regresa el id del nuevo, o `null` si se canceló.
Future<String?> crearExamenConDialogo(
  BuildContext context,
  ControladorDoyang ctrl,
) =>
    showDialog<String>(
      context: context,
      builder: (context) => _DialogoNuevoExamen(ctrl: ctrl),
    );

class _DialogoNuevoExamen extends StatefulWidget {
  final ControladorDoyang ctrl;

  const _DialogoNuevoExamen({required this.ctrl});

  @override
  State<_DialogoNuevoExamen> createState() => _DialogoNuevoExamenState();
}

class _DialogoNuevoExamenState extends State<_DialogoNuevoExamen> {
  final _titulo = TextEditingController();
  final _fecha = TextEditingController();
  final _sinodal = TextEditingController();
  List<SeccionExamen> _rubrosActivos = List<SeccionExamen>.from(SeccionExamen.values);
  double _calificacionMinima = 7.0;
  String? _error;

  @override
  void dispose() {
    _titulo.dispose();
    _fecha.dispose();
    _sinodal.dispose();
    super.dispose();
  }

  void _crear() {
    final r = widget.ctrl.crearExamen(
      titulo: _titulo.text,
      fechaIso: _fecha.text,
      sinodal: _sinodal.text,
      rubrosActivos: _rubrosActivos,
      calificacionMinima: _calificacionMinima,
    );
    if (r.id != null) {
      Navigator.of(context).pop(r.id);
    } else {
      setState(() => _error = r.error);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Nuevo examen'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                key: const Key('nuevo-examen-titulo'),
                controller: _titulo,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nombre del examen',
                  hintText: 'Examen de diciembre',
                ),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              CampoFechaCalendario(
                campoKey: const Key('nuevo-examen-fecha'),
                controller: _fecha,
                labelText: 'Fecha (día/mes/año)',
                hintText: '20/03/2027',
                helperText: 'El QR del sinodal solo funciona ese día.',
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('nuevo-examen-sinodal'),
                controller: _sinodal,
                decoration: const InputDecoration(labelText: 'Sinodal'),
                onSubmitted: (_) => _crear(),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              OutlinedButton.icon(
                key: const Key('nuevo-examen-rubros-btn'),
                onPressed: () async {
                  final res = await mostrarDialogoRubrosExamen(
                    context,
                    tituloExamen: _titulo.text.trim(),
                    rubrosIniciales: _rubrosActivos,
                    minimaInicial: _calificacionMinima,
                  );
                  if (res == null || !mounted) return;
                  setState(() {
                    _rubrosActivos = res.rubrosActivos;
                    _calificacionMinima = res.minima;
                  });
                },
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: Text(
                  'Rubros que se califican (${_rubrosActivos.length}/5 · mín. ${_calificacionMinima.toStringAsFixed(1)})',
                ),
              ),
              _AvisoError(_error),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('nuevo-examen-crear'),
            onPressed: _crear,
            child: const Text('Crear examen'),
          ),
        ],
      );
}

/// Inscribe a un alumno. Siempre pide la autorización del padre o tutor; si el
/// alumno no cumple los requisitos, además pide el motivo de la excepción.
Future<void> inscribirConDialogo(
  BuildContext context, {
  required ControladorDoyang ctrl,
  required ConvocatoriaExamen convocatoria,
  required Alumno alumno,
  required DictamenElegibilidad dictamen,
}) =>
    showDialog<void>(
      context: context,
      builder: (context) => _DialogoInscribir(
        ctrl: ctrl,
        convocatoria: convocatoria,
        alumno: alumno,
        dictamen: dictamen,
      ),
    );

class _DialogoInscribir extends StatefulWidget {
  final ControladorDoyang ctrl;
  final ConvocatoriaExamen convocatoria;
  final Alumno alumno;
  final DictamenElegibilidad dictamen;

  const _DialogoInscribir({
    required this.ctrl,
    required this.convocatoria,
    required this.alumno,
    required this.dictamen,
  });

  @override
  State<_DialogoInscribir> createState() => _DialogoInscribirState();
}

class _DialogoInscribirState extends State<_DialogoInscribir> {
  final _motivo = TextEditingController();
  bool _autorizado = false;
  String? _error;

  bool get _esExcepcion => !widget.dictamen.elegible;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  void _inscribir() {
    final falta = !_autorizado
        ? 'Marca la casilla cuando tengas la autorización.'
        : _esExcepcion && _motivo.text.trim().isEmpty
            ? 'Escribe por qué presenta el examen.'
            : null;
    if (falta != null) {
      setState(() => _error = falta);
      return;
    }
    widget.ctrl.inscribirAExamen(
      convocatoriaId: widget.convocatoria.id,
      alumnoId: widget.alumno.id,
      consentimientoTutorAceptado: true,
      excepcionAutorizada: _esExcepcion,
      motivoExcepcionOpcional: _esExcepcion ? _motivo.text.trim() : null,
    );
    // El aviso de éxito o de error sale en la pantalla de atrás.
    Navigator.of(context).pop();
  }

  int get _costo => ProviderScope.containerOf(context)
      .read(controladorDoyangProvider)
      .motor
      .precioExamenDe(widget.alumno, widget.dictamen.siguienteGrado!.id);

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text('Inscribir a ${widget.alumno.nombreCompleto}'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Presenta para ${widget.dictamen.siguienteGrado!.nombre} en '
                '${widget.convocatoria.titulo}. '
                '${_costo == 0 ? "No paga este examen." : "Se genera su cargo de examen por ${formatearMxn(_costo)}."}',
                style: TipografiaDoyang.cuerpo(),
              ),
              if (_esExcepcion) ...<Widget>[
                const SizedBox(height: DimensionesDoyang.espacioMd),
                Container(
                  padding: const EdgeInsets.all(DimensionesDoyang.espacioMd),
                  decoration: const BoxDecoration(
                    color: ColoresDoyang.fondoAmbarSuave,
                    borderRadius: BorderRadius.all(
                      Radius.circular(DimensionesDoyang.radioBoton),
                    ),
                  ),
                  child: Text(
                    'No cumple los requisitos: ${widget.dictamen.motivos.join(' ')}',
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.ambarTatami,
                      peso: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: DimensionesDoyang.espacioMd),
                TextField(
                  key: const Key('inscribir-motivo'),
                  controller: _motivo,
                  decoration: const InputDecoration(
                    labelText: 'Por qué presenta el examen',
                    hintText: 'Ya cumplía antes de usar Mi Doyang',
                    helperText: 'Queda en la bitácora. No escribas datos de salud.',
                  ),
                ),
              ],
              const SizedBox(height: DimensionesDoyang.espacioSm),
              CheckboxListTile(
                key: const Key('inscribir-autorizacion'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _autorizado,
                onChanged: (v) => setState(() => _autorizado = v ?? false),
                title: Text(
                  'El padre o tutor (o el alumno, si es adulto) autorizó este examen y '
                  'que el sinodal vea su nombre, cinta y calificaciones.',
                  style: TipografiaDoyang.celda(peso: FontWeight.w600),
                ),
              ),
              _AvisoError(_error),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('inscribir-confirmar'),
            onPressed: _inscribir,
            child: Text(_esExcepcion ? 'Autorizar e inscribir' : 'Inscribir'),
          ),
        ],
      );
}

/// Quita los datos de ejemplo para empezar con los de la academia.
Future<void> empezarConMiAcademia(
  BuildContext context,
  ControladorDoyang ctrl,
) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _DialogoEmpezar(ctrl: ctrl),
    );

class _DialogoEmpezar extends StatefulWidget {
  final ControladorDoyang ctrl;

  const _DialogoEmpezar({required this.ctrl});

  @override
  State<_DialogoEmpezar> createState() => _DialogoEmpezarState();
}

class _DialogoEmpezarState extends State<_DialogoEmpezar> {
  final _nombre = TextEditingController();
  String? _error;
  bool _trabajando = false;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _empezar() async {
    setState(() {
      _trabajando = true;
      _error = null;
    });
    final error = await widget.ctrl.empezarSinDatosDeEjemplo(_nombre.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _trabajando = false;
        _error = error;
      });
    }
  }

  // A medias no se puede cerrar: no se sabría si ya se quitó todo.
  @override
  Widget build(BuildContext context) =>
      PopScope(canPop: !_trabajando, child: _dialogo(context));

  Widget _dialogo(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Empezar con mi academia'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Se quitan todos los alumnos, cobros, gastos, exámenes, torneos y '
                'equipo que hay ahora, también los que hayas agregado para probar. '
                'Se conservan las cintas y las tarifas. Queda una copia de lo '
                'anterior en este equipo.',
                style: TipografiaDoyang.cuerpo(),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('empezar-nombre'),
                controller: _nombre,
                autofocus: true,
                enabled: !_trabajando,
                decoration: const InputDecoration(
                  labelText: 'Nombre de tu academia',
                ),
              ),
              _AvisoError(_error),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _trabajando ? null : () => Navigator.of(context).pop(),
            child: const Text('Todavía no'),
          ),
          FilledButton(
            key: const Key('empezar-confirmar'),
            style: EstilosBotonDoyang.destructivo(),
            onPressed: _trabajando ? null : _empezar,
            child: Text(_trabajando ? 'Quitando datos…' : 'Quitar todo y empezar'),
          ),
        ],
      );
}

class _AvisoError extends StatelessWidget {
  final String? texto;

  const _AvisoError(this.texto);

  @override
  Widget build(BuildContext context) => texto == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: DimensionesDoyang.espacioMd),
          child: Semantics(
            liveRegion: true,
            child: Text(
              texto!,
              style: TipografiaDoyang.celda(
                color: ColoresDoyang.selloHong,
                peso: FontWeight.w600,
              ),
            ),
          ),
        );
}
