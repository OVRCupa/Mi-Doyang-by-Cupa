import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/belt_widget.dart';
import '../theme/tema_doyang.dart';
import 'pase_qr_tatami.dart';

/// 4.3 · Pase de lista por grupo de clase en Tatami (con soporte de Clase junta).
class PaseDeListaTatami extends StatefulWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;
  final String? instructorFiltroId;

  const PaseDeListaTatami({
    super.key,
    required this.estado,
    required this.ctrl,
    this.instructorFiltroId,
  });

  @override
  State<PaseDeListaTatami> createState() => _PaseDeListaTatamiState();
}

class _PaseDeListaTatamiState extends State<PaseDeListaTatami> {
  late DateTime _diaSeleccionado;
  int _claseIndex = 0;
  final Map<String, EstadoAsistencia> _borrador = <String, EstadoAsistencia>{};
  final Set<String> _leidosConQr = <String>{};
  final Set<String> _gruposColapsados = <String>{};
  final Set<String> _gruposExpandidosTodos = <String>{};
  String? _claveDiaCargado;

  @override
  void initState() {
    super.initState();
    final ahora = relojDoyang().toLocal();
    _diaSeleccionado = DateTime(ahora.year, ahora.month, ahora.day);
  }

  String get _fechaIso =>
      '${_diaSeleccionado.year.toString().padLeft(4, '0')}-'
      '${_diaSeleccionado.month.toString().padLeft(2, '0')}-'
      '${_diaSeleccionado.day.toString().padLeft(2, '0')}';

  void _cargarBorradorDelDia(List<Alumno> alumnosDeClase) {
    if (_claveDiaCargado == '$_fechaIso-$_claseIndex') return;
    _claveDiaCargado = '$_fechaIso-$_claseIndex';
    _borrador.clear();
    _leidosConQr.clear();
    for (final a in alumnosDeClase) {
      final existente = widget.estado.motor.asistencias
          .where((r) => r.alumnoId == a.id && r.fechaDiaIso == _fechaIso)
          .firstOrNull;
      if (existente != null) {
        _borrador[a.id] = existente.estado;
      }
    }
  }

  String _tituloFechaCorto(DateTime d) {
    const dias = <int, String>{
      DateTime.monday: 'LUN',
      DateTime.tuesday: 'MAR',
      DateTime.wednesday: 'MIÉ',
      DateTime.thursday: 'JUE',
      DateTime.friday: 'VIE',
      DateTime.saturday: 'SÁB',
      DateTime.sunday: 'DOM',
    };
    const meses = <int, String>{
      1: 'ENERO',
      2: 'FEBRERO',
      3: 'MARZO',
      4: 'ABRIL',
      5: 'MAYO',
      6: 'JUNIO',
      7: 'JULIO',
      8: 'AGOSTO',
      9: 'SEPTIEMBRE',
      10: 'OCTUBRE',
      11: 'NOVIEMBRE',
      12: 'DICIEMBRE',
    };
    return '${dias[d.weekday]} ${d.day} DE ${meses[d.month]}';
  }

  void _cambiarDia(int delta) {
    setState(() {
      _diaSeleccionado = _diaSeleccionado.add(Duration(days: delta));
      _claseIndex = 0;
      _claveDiaCargado = null;
    });
  }

  LecturaPase _leerQr(String codigo, Set<String> deEstaClase) {
    final alumno = widget.estado.motor.alumnoPorCodigoQr(codigo);
    if (alumno == null) {
      return (texto: 'Ese código no es de un alumno activo.', bien: false);
    }
    final nombre = alumno.nombreCompleto;
    if (!deEstaClase.contains(alumno.id)) {
      return (texto: '$nombre no está en esta clase.', bien: false);
    }
    if (_borrador[alumno.id] == EstadoAsistencia.presente) {
      return (texto: '$nombre ya estaba marcado.', bien: true);
    }
    setState(() {
      _borrador[alumno.id] = EstadoAsistencia.presente;
      _leidosConQr.add(alumno.id);
    });
    return (texto: '$nombre asistió.', bien: true);
  }

  Future<void> _pasarConQr(List<Alumno> alumnos, Map<String, String> grupos) async {
    final ids = <String>{for (final a in alumnos) a.id};
    final antes = _leidosConQr.length;
    await mostrarPaseConQr(context, alLeer: (c) => _leerQr(c, ids));
    if (!mounted || _leidosConQr.length == antes) return;
    // Lo leído se guarda solo: nadie espera tener que presionar otro botón.
    _guardar(grupos);
  }

  void _guardar(Map<String, String> grupoPorAlumno) {
    widget.ctrl.guardarPaseDeLista(
      fechaDiaIso: _fechaIso,
      estadosPorAlumnoId: Map<String, EstadoAsistencia>.from(_borrador),
      grupoPorAlumnoId: grupoPorAlumno,
      leidosConQr: _leidosConQr,
    );
  }

  @override
  Widget build(BuildContext context) {
    final motor = widget.estado.motor;
    final clases = motor.clasesDelDia(
      _fechaIso,
      instructorId: widget.instructorFiltroId,
    );
    if (_claseIndex >= clases.length) _claseIndex = 0;
    final claseActual = clases.isNotEmpty ? clases[_claseIndex] : null;

    final alumnosPorGrupo = <String, List<Alumno>>{};
    final todosAlumnosClase = <Alumno>[];
    final grupoPorAlumno = <String, String>{};

    if (claseActual != null) {
      for (final g in claseActual.grupos) {
        final lista = motor.alumnos
            .where((a) => a.activo && !a.bloqueadoArco && g.alumnosIds.contains(a.id))
            .toList()
          ..sort((a, b) => a.nombreCompleto.compareTo(b.nombreCompleto));
        alumnosPorGrupo[g.id] = lista;
        for (final a in lista) {
          if (!grupoPorAlumno.containsKey(a.id)) {
            grupoPorAlumno[a.id] = g.id;
            todosAlumnosClase.add(a);
          }
        }
      }
    }

    _cargarBorradorDelDia(todosAlumnosClase);

    var conteoP = 0;
    var conteoF = 0;
    var conteoJ = 0;
    var conteoSin = 0;
    for (final a in todosAlumnosClase) {
      final est = _borrador[a.id];
      if (est == EstadoAsistencia.presente) {
        conteoP++;
      } else if (est == EstadoAsistencia.falta) {
        conteoF++;
      } else if (est == EstadoAsistencia.justificada) {
        conteoJ++;
      } else {
        conteoSin++;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Selector de día y hora
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ColoresDoyang.bordePiedra),
          ),
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  _BotonFlechaDia(
                    key: const Key('btn-pase-dia-anterior'),
                    icono: Icons.chevron_left,
                    onTap: () => _cambiarDia(-1),
                  ),
                  Expanded(
                    child: Column(
                      children: <Widget>[
                        Text(
                          _tituloFechaCorto(_diaSeleccionado),
                          textAlign: TextAlign.center,
                          style: TipografiaDoyang.tituloSeccion(
                            color: ColoresDoyang.tintaCinturonNegro,
                          ),
                        ),
                        if (claseActual != null)
                          Text(
                            claseActual.horarioLegible,
                            style: TipografiaDoyang.metadato(
                              color: ColoresDoyang.tintaGrafito,
                            ),
                          ),
                      ],
                    ),
                  ),
                  _BotonFlechaDia(
                    key: const Key('btn-pase-dia-siguiente'),
                    icono: Icons.chevron_right,
                    onTap: () => _cambiarDia(1),
                  ),
                ],
              ),
              if (clases.length > 1) ...<Widget>[
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (var i = 0; i < clases.length; i++) ...<Widget>[
                        ChoiceChip(
                          label: Text(
                            '${clases[i].horarioLegible} · ${clases[i].grupos.map((g) => g.nombre).join(' + ')}',
                          ),
                          selected: i == _claseIndex,
                          onSelected: (_) => setState(() {
                            _claseIndex = i;
                            _claveDiaCargado = null;
                          }),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ],
              if (claseActual != null) ...<Widget>[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    for (var i = 0; i < claseActual.grupos.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: i == 0
                              ? const Color(0xFFE8EEF8)
                              : const Color(0xFFFEF3DC),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          claseActual.grupos[i].nombre,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: i == 0
                                ? ColoresDoyang.azulChung
                                : ColoresDoyang.ambarTatami,
                          ),
                        ),
                      ),
                    if (claseActual.esClaseJunta)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: ColoresDoyang.papelDobok,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: ColoresDoyang.bordeFuerte),
                        ),
                        child: const Text(
                          'Clase junta',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: ColoresDoyang.tintaCinturonNegro,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (claseActual == null)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ColoresDoyang.bordePiedra),
            ),
            child: Column(
              children: <Widget>[
                const Icon(
                  Icons.event_available_outlined,
                  size: 36,
                  color: ColoresDoyang.tintaGrafito,
                ),
                const SizedBox(height: 8),
                Text(
                  'Sin clases programadas este día',
                  style: TipografiaDoyang.tituloSeccion(
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Usa las flechas arriba para ir a otro día o configura los días en Integrantes > Grupos.',
                  textAlign: TextAlign.center,
                  style: TipografiaDoyang.metadato(
                    color: ColoresDoyang.tintaGrafito,
                  ),
                ),
              ],
            ),
          )
        else ...<Widget>[
          // 4 conteos
          Row(
            children: <Widget>[
              _CajaConteo(
                valor: conteoP,
                etiqueta: 'Asistieron',
                color: ColoresDoyang.jadeAprobado,
              ),
              const SizedBox(width: 6),
              _CajaConteo(
                valor: conteoF,
                etiqueta: 'Faltas',
                color: ColoresDoyang.selloHong,
              ),
              const SizedBox(width: 6),
              _CajaConteo(
                valor: conteoJ,
                etiqueta: 'Justificadas',
                color: ColoresDoyang.ambarTatami,
              ),
              const SizedBox(width: 6),
              _CajaConteo(
                valor: conteoSin,
                etiqueta: 'Sin marcar',
                color: ColoresDoyang.tintaGrafito,
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('btn-pase-qr'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: todosAlumnosClase.isEmpty
                ? null
                : () => _pasarConQr(todosAlumnosClase, grupoPorAlumno),
            icon: const Icon(Icons.qr_code_scanner, size: 18),
            label: const Text('Pasar lista con QR'),
          ),
          const SizedBox(height: 6),
          // Leyenda + Todos P
          Row(
            children: <Widget>[
              Expanded(
                child: Wrap(
                  spacing: 10,
                  children: const <Widget>[
                    _LeyendaLetra(letra: 'P', texto: 'Asistió', color: ColoresDoyang.jadeAprobado),
                    _LeyendaLetra(letra: 'F', texto: 'Falta', color: ColoresDoyang.selloHong),
                    _LeyendaLetra(letra: 'J', texto: 'Justificada', color: ColoresDoyang.ambarTatami),
                  ],
                ),
              ),
              TextButton.icon(
                key: const Key('btn-pase-todos-p'),
                onPressed: () {
                  setState(() {
                    for (final a in todosAlumnosClase) {
                      _borrador[a.id] = EstadoAsistencia.presente;
                    }
                  });
                },
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: ColoresDoyang.tintaCinturonNegro,
                ),
                icon: const Icon(Icons.done_all, size: 18),
                label: const Text('Todos P'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Secciones por grupo
          for (final g in claseActual.grupos) ...<Widget>[
            _SeccionGrupoPaseLista(
              grupo: g,
              alumnos: alumnosPorGrupo[g.id] ?? const <Alumno>[],
              motor: motor,
              borrador: _borrador,
              colapsado: _gruposColapsados.contains(g.id),
              expandidoTodos: _gruposExpandidosTodos.contains(g.id),
              onToggleColapsar: () => setState(() {
                if (_gruposColapsados.contains(g.id)) {
                  _gruposColapsados.remove(g.id);
                } else {
                  _gruposColapsados.add(g.id);
                }
              }),
              onVerTodos: () => setState(() => _gruposExpandidosTodos.add(g.id)),
              onMarcar: (alumnoId, est) =>
                  setState(() => _borrador[alumnoId] = est),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('btn-guardar-pase-lista'),
              onPressed: _borrador.isEmpty
                  ? null
                  : () => _guardar(grupoPorAlumno),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 56),
                backgroundColor: ColoresDoyang.tintaCinturonNegro,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.check),
              label: const Text('Guardar pase de lista'),
            ),
          ),
        ],
      ],
    );
  }
}

class _BotonFlechaDia extends StatelessWidget {
  final IconData icono;
  final VoidCallback onTap;

  const _BotonFlechaDia({super.key, required this.icono, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ColoresDoyang.papelDobok,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: Icon(icono, color: ColoresDoyang.tintaCinturonNegro),
      ),
    );
  }
}

class _CajaConteo extends StatelessWidget {
  final int valor;
  final String etiqueta;
  final Color color;

  const _CajaConteo({
    required this.valor,
    required this.etiqueta,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: Column(
          children: <Widget>[
            Text(
              '$valor',
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontWeight: FontWeight.w800),
            ),
            Text(
              etiqueta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.tintaGrafito,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeyendaLetra extends StatelessWidget {
  final String letra;
  final String texto;
  final Color color;

  const _LeyendaLetra({
    required this.letra,
    required this.texto,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          letra,
          style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 13),
        ),
        const SizedBox(width: 4),
        Text(
          texto,
          style: TipografiaDoyang.metadato(color: ColoresDoyang.tintaGrafito),
        ),
      ],
    );
  }
}

class _SeccionGrupoPaseLista extends StatelessWidget {
  final GrupoAcademia grupo;
  final List<Alumno> alumnos;
  final MotorDoyang motor;
  final Map<String, EstadoAsistencia> borrador;
  final bool colapsado;
  final bool expandidoTodos;
  final VoidCallback onToggleColapsar;
  final VoidCallback onVerTodos;
  final void Function(String alumnoId, EstadoAsistencia estado) onMarcar;

  const _SeccionGrupoPaseLista({
    required this.grupo,
    required this.alumnos,
    required this.motor,
    required this.borrador,
    required this.colapsado,
    required this.expandidoTodos,
    required this.onToggleColapsar,
    required this.onVerTodos,
    required this.onMarcar,
  });

  @override
  Widget build(BuildContext context) {
    final marcados = alumnos.where((a) => borrador.containsKey(a.id)).length;
    final limite = expandidoTodos ? alumnos.length : 6;
    final visibles = alumnos.take(limite).toList();
    final restantes = alumnos.length - visibles.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InkWell(
          onTap: onToggleColapsar,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Row(
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: ColoresDoyang.azulChung,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${grupo.nombre} · ${alumnos.length} alumnos',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: ColoresDoyang.tintaCinturonNegro,
                    ),
                  ),
                ),
                Text(
                  '$marcados marcados',
                  style: TipografiaDoyang.metadato(
                    color: ColoresDoyang.tintaGrafito,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  colapsado ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up,
                  color: ColoresDoyang.tintaGrafito,
                ),
              ],
            ),
          ),
        ),
        if (!colapsado) ...<Widget>[
          if (alumnos.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ColoresDoyang.bordePiedra),
              ),
              child: const Text('Este grupo aún no tiene alumnos asignados.'),
            )
          else ...<Widget>[
            for (final a in visibles) ...<Widget>[
              _FilaAlumnoPaseLista(
                alumno: a,
                grado: motor.obtenerGradoPorId(a.gradoActualId),
                estado: borrador[a.id],
                onMarcar: (est) => onMarcar(a.id, est),
              ),
              const SizedBox(height: 6),
            ],
            if (restantes > 0)
              OutlinedButton.icon(
                onPressed: onVerTodos,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  backgroundColor: Colors.white,
                  foregroundColor: ColoresDoyang.tintaCinturonNegro,
                  side: const BorderSide(color: ColoresDoyang.bordePiedra),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.keyboard_arrow_down),
                label: Text('Ver los $restantes restantes'),
              ),
          ],
        ],
      ],
    );
  }
}

class _FilaAlumnoPaseLista extends StatelessWidget {
  final Alumno alumno;
  final GradoCinta grado;
  final EstadoAsistencia? estado;
  final ValueChanged<EstadoAsistencia> onMarcar;

  const _FilaAlumnoPaseLista({
    required this.alumno,
    required this.grado,
    required this.estado,
    required this.onMarcar,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  alumno.nombreCompleto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: <Widget>[
                    BeltWidget(
                      grado: grado,
                      compacto: true,
                      mostrarEtiqueta: false,
                      minimalista: true,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        grado.nombre.replaceFirst('Cinta ', ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.metadato(
                          color: ColoresDoyang.tintaGrafito,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _BotonEstadoAsistencia(
            letra: 'P',
            activo: estado == EstadoAsistencia.presente,
            colorActivo: ColoresDoyang.jadeAprobado,
            onTap: () => onMarcar(EstadoAsistencia.presente),
          ),
          const SizedBox(width: 6),
          _BotonEstadoAsistencia(
            letra: 'F',
            activo: estado == EstadoAsistencia.falta,
            colorActivo: ColoresDoyang.selloHong,
            onTap: () => onMarcar(EstadoAsistencia.falta),
          ),
          const SizedBox(width: 6),
          _BotonEstadoAsistencia(
            letra: 'J',
            activo: estado == EstadoAsistencia.justificada,
            colorActivo: ColoresDoyang.ambarTatami,
            onTap: () => onMarcar(EstadoAsistencia.justificada),
          ),
        ],
      ),
    );
  }
}

class _BotonEstadoAsistencia extends StatelessWidget {
  final String letra;
  final bool activo;
  final Color colorActivo;
  final VoidCallback onTap;

  const _BotonEstadoAsistencia({
    required this.letra,
    required this.activo,
    required this.colorActivo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: activo ? colorActivo : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: activo ? colorActivo : ColoresDoyang.bordeFuerte,
          ),
        ),
        child: Text(
          letra,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: activo ? Colors.white : ColoresDoyang.tintaCinturonNegro,
          ),
        ),
      ),
    );
  }
}

