import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/tema_doyang.dart';
import 'campo_fecha_calendario.dart';
import 'cobranza_doyang.dart' show montoEditable, montoOCero;

/// 11 · Panel / diálogo para editar la información de un atleta ya registrado.
/// Si se cambia la cinta o el grado a mano, muestra el aviso
/// "Cambio de cinta sin examen: queda en su historial como \"Ajuste manual\"."
Future<void> mostrarEditarAtleta(
  BuildContext context, {
  required EstadoAppDoyang estado,
  required ControladorDoyang ctrl,
  required Alumno alumno,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoEditarAtleta(
        estado: estado,
        ctrl: ctrl,
        alumno: alumno,
      ),
    );

class _DialogoEditarAtleta extends StatefulWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;
  final Alumno alumno;

  const _DialogoEditarAtleta({
    required this.estado,
    required this.ctrl,
    required this.alumno,
  });

  @override
  State<_DialogoEditarAtleta> createState() => _DialogoEditarAtletaState();
}

class _DialogoEditarAtletaState extends State<_DialogoEditarAtleta> {
  late final _nombreCtrl = TextEditingController(text: widget.alumno.nombre);
  late final _apellidosCtrl = TextEditingController(text: widget.alumno.apellidos);
  late final _fechaNacCtrl = TextEditingController(
    text: _isoALegible(widget.alumno.fechaNacimientoIso),
  );
  late final _grupoCtrl = TextEditingController(
    text: _nombreGrupoInicial(),
  );
  late String _gradoId = widget.alumno.gradoActualId;
  late String _tutorId = widget.alumno.tutorId;
  late final _cuotaCtrl = TextEditingController(
    text: widget.alumno.cuotaMensualCentavosOpcional == null
        ? ''
        : montoEditable(widget.alumno.cuotaMensualCentavosOpcional!),
  );
  String? _error;

  String _nombreGrupoInicial() {
    final grupos = widget.estado.motor.gruposAcademia
        .where((g) => g.activo)
        .toList();
    final porMembresia = grupos
        .where((g) => g.alumnosIds.contains(widget.alumno.id))
        .firstOrNull;
    if (porMembresia != null) return porMembresia.nombre;
    final actual = widget.alumno.horarioGrupo.trim().toLowerCase();
    for (final g in grupos) {
      final n = g.nombre.trim().toLowerCase();
      if (actual == n || actual.startsWith('$n ·')) {
        return g.nombre;
      }
    }
    return widget.alumno.horarioGrupo;
  }

  static String _isoALegible(String iso) {
    final p = iso.split('-');
    if (p.length == 3) return '${p[2]}/${p[1]}/${p[0]}';
    return iso;
  }

  static String? _legibleAIso(String texto) {
    final t = texto.trim();
    if (t.isEmpty) return '';
    final slash = t.split('/');
    if (slash.length == 3) {
      return '${slash[2].padLeft(4, '0')}-${slash[1].padLeft(2, '0')}-${slash[0].padLeft(2, '0')}';
    }
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)) return t;
    return null;
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _apellidosCtrl.dispose();
    _fechaNacCtrl.dispose();
    _grupoCtrl.dispose();
    _cuotaCtrl.dispose();
    super.dispose();
  }

  void _guardar() {
    final nombre = _nombreCtrl.text.trim();
    final apellidos = _apellidosCtrl.text.trim();
    if (nombre.isEmpty || apellidos.isEmpty) {
      setState(() => _error = 'Nombre y apellidos son obligatorios.');
      return;
    }
    final iso = _legibleAIso(_fechaNacCtrl.text);
    if (_fechaNacCtrl.text.trim().isNotEmpty && iso == null) {
      setState(
        () => _error = 'Fecha inválida. Usa dd/mm/aaaa (ej. 15/05/2014).',
      );
      return;
    }
    final sinCuota = _cuotaCtrl.text.trim().isEmpty;
    final cuota = sinCuota ? null : montoOCero(_cuotaCtrl.text);
    if (!sinCuota && cuota == null) {
      setState(() => _error = 'Revisa la cuota especial. Usa 0 para beca completa.');
      return;
    }
    setState(() => _error = null);
    final ok = widget.ctrl.editarAlumno(
      alumnoId: widget.alumno.id,
      nombre: nombre,
      apellidos: apellidos,
      fechaNacimientoIso: iso,
      gradoActualId: _gradoId,
      horarioGrupo: _grupoCtrl.text.trim(),
      tutorId: _tutorId,
      cuotaMensualCentavos: cuota,
      limpiarCuotaMensual: sinCuota,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final motor = widget.estado.motor;
    final cambioCinta = _gradoId != widget.alumno.gradoActualId;
    final grupos = motor.gruposAcademia.where((g) => g.activo).toList();
    final tutores = motor.tutores;

    return AlertDialog(
      title: const Text('Editar atleta'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                key: const Key('editar-atleta-nombre'),
                controller: _nombreCtrl,
                decoration: const InputDecoration(labelText: 'Nombre(s)'),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('editar-atleta-apellidos'),
                controller: _apellidosCtrl,
                decoration: const InputDecoration(labelText: 'Apellidos'),
              ),
              const SizedBox(height: 10),
              CampoFechaCalendario(
                campoKey: const Key('editar-atleta-nacimiento'),
                controller: _fechaNacCtrl,
                labelText: 'Fecha de nacimiento (día/mes/año)',
                esFechaNacimiento: true,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: const Key('editar-atleta-cinta'),
                initialValue: motor.grados.any((g) => g.id == _gradoId)
                    ? _gradoId
                    : motor.grados.first.id,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Cinta y grado'),
                items: <DropdownMenuItem<String>>[
                  for (final g in motor.grados)
                    DropdownMenuItem<String>(
                      value: g.id,
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 22,
                            height: 12,
                            decoration: BoxDecoration(
                              color: Color(
                                int.tryParse(
                                      g.colorBaseHex.replaceFirst('#', '0xFF'),
                                    ) ??
                                    0xFFFFFFFF,
                              ),
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(
                                color: ColoresDoyang.bordePiedra,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${g.codigo} · ${g.nombre}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _gradoId = v);
                },
              ),
              if (cambioCinta) ...<Widget>[
                const SizedBox(height: 8),
                Container(
                  key: const Key('aviso-ajuste-manual-cinta'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: ColoresDoyang.fondoAmbarSuave,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: ColoresDoyang.ambarTatami),
                  ),
                  child: Text(
                    'Cambio de cinta sin examen: queda en su historial como "Ajuste manual".',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.ambarTatami,
                      peso: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              if (grupos.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: const Key('editar-atleta-grupo-dropdown'),
                  initialValue: grupos.any((g) => g.nombre == _grupoCtrl.text)
                      ? _grupoCtrl.text
                      : '',
                  decoration: const InputDecoration(labelText: 'Grupo'),
                  items: <DropdownMenuItem<String>>[
                    const DropdownMenuItem<String>(
                      value: '',
                      child: Text('Sin grupo'),
                    ),
                    for (final g in grupos)
                      DropdownMenuItem<String>(
                        value: g.nombre,
                        child: Text(g.nombre),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _grupoCtrl.text = v);
                  },
                )
              else
                TextField(
                  key: const Key('editar-atleta-grupo'),
                  controller: _grupoCtrl,
                  decoration: const InputDecoration(labelText: 'Grupo'),
                ),
              const SizedBox(height: 10),
              if (tutores.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: const Key('editar-atleta-tutor'),
                  initialValue: tutores.any((t) => t.id == _tutorId)
                      ? _tutorId
                      : tutores.first.id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Familia o tutor'),
                  items: <DropdownMenuItem<String>>[
                    for (final t in tutores)
                      DropdownMenuItem<String>(
                        value: t.id,
                        child: Text(
                          t.nombreCompleto,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _tutorId = v);
                  },
                ),
              const SizedBox(height: 10),
              if (widget.estado.esDueno)
                TextField(
                  key: const Key('editar-atleta-cuota'),
                  controller: _cuotaCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Cuota mensual especial (MXN)',
                    helperText: 'Vacío: paga la de la academia '
                        '(${formatearMxn(motor.academia.mensualidadBaseCentavos)}). 0: beca completa.',
                    helperMaxLines: 2,
                  ),
                ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TipografiaDoyang.metadato(
                    color: ColoresDoyang.selloHong,
                    peso: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn-guardar-editar-atleta'),
          onPressed: _guardar,
          child: const Text('Guardar cambios'),
        ),
      ],
    );
  }
}
