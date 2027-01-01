import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/tema_doyang.dart';
import 'avisos_doyang.dart';
import 'credenciales_qr.dart';

/// 4.1 y 4.2 · Pantalla de Grupos con vista "Tu semana", horario por día,
/// detección de clases juntas y modal de edición/creación.
class SeccionGruposDoyang extends StatelessWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;
  final bool soloLectura;

  const SeccionGruposDoyang({
    super.key,
    required this.estado,
    required this.ctrl,
    this.soloLectura = false,
  });

  @override
  Widget build(BuildContext context) {
    final motor = estado.motor;
    final rolParaGrupos =
        estado.rolDeSesion == RolUsuario.dueno ||
                estado.rolDeSesion == RolUsuario.recepcion ||
                estado.rolDeSesion == null
            ? RolUsuario.dueno
            : estado.rolActivo;
    var grupos = motor.gruposVisiblesPara(
      rolActor: rolParaGrupos,
      instructorId: estado.usuarioIdActual,
    );
    if (grupos.isEmpty && rolParaGrupos == RolUsuario.instructor) {
      grupos = motor.gruposAcademia.where((g) => g.activo).toList();
    }

    // Detectar notas de días donde coinciden 2 o más grupos.
    final notasJuntas = <String>[];
    for (var d = DateTime.monday; d <= DateTime.sunday; d++) {
      final clases = <String, List<GrupoAcademia>>{};
      for (final g in grupos) {
        final h = g.horarioDelDia(d);
        if (h == null) continue;
        final clave = h.rangoLegible;
        clases.putIfAbsent(clave, () => <GrupoAcademia>[]).add(g);
      }
      for (final entry in clases.entries) {
        if (entry.value.length > 1) {
          final nombres = entry.value.map((g) => g.nombre).join(' y ');
          notasJuntas.add(
            'El ${nombreDiaSemana(d).toLowerCase()} $nombres entrenan juntos de ${entry.key}.',
          );
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Tarjeta "TU SEMANA"
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ColoresDoyang.bordePiedra),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  Text(
                    'TU SEMANA',
                    style: TipografiaDoyang.metadato(
                      peso: FontWeight.w700,
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  ),
                  if (!soloLectura)
                    OutlinedButton.icon(
                      key: const Key('btn-avisos'),
                      onPressed: () => mostrarAvisos(context),
                      icon: const Icon(Icons.campaign_outlined, size: 18),
                      label: const Text('Avisos a familias'),
                    ),
                  if (!soloLectura && grupos.isNotEmpty)
                    FilledButton.icon(
                      key: const Key('btn-nuevo-grupo-arriba'),
                      onPressed: () => _abrirModalGrupo(
                        context,
                        estado: estado,
                        ctrl: ctrl,
                      ),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Nuevo grupo'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (var d = DateTime.monday; d <= DateTime.sunday; d++)
                    Expanded(
                      child: Column(
                        children: <Widget>[
                          Text(
                            inicialDiaSemana(d),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: ColoresDoyang.tintaGrafito,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ..._celdasDiaSemana(grupos, d),
                        ],
                      ),
                    ),
                ],
              ),
              if (notasJuntas.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  notasJuntas.first,
                  style: TipografiaDoyang.metadato(
                    color: ColoresDoyang.tintaGrafito,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (grupos.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ColoresDoyang.bordePiedra),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Aún no hay grupos',
                  style: TipografiaDoyang.etiqueta(
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Crea tu primer grupo con sus días, horario e instructor.',
                ),
                if (!soloLectura) ...<Widget>[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const Key('btn-nuevo-grupo-vacio'),
                    onPressed: () => _abrirModalGrupo(
                      context,
                      estado: estado,
                      ctrl: ctrl,
                    ),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Nuevo grupo'),
                  ),
                ],
              ],
            ),
          )
        else
          for (final g in grupos) ...<Widget>[
            _TarjetaGrupoDoyang(
              grupo: g,
              todosGrupos: grupos,
              motor: motor,
              soloLectura: soloLectura,
              onEditar: () => _abrirModalGrupo(
                context,
                estado: estado,
                ctrl: ctrl,
                existente: g,
              ),
            ),
            const SizedBox(height: 10),
          ],
        if (!soloLectura && grupos.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('btn-nuevo-grupo'),
              onPressed: () => _abrirModalGrupo(
                context,
                estado: estado,
                ctrl: ctrl,
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 56),
                backgroundColor: ColoresDoyang.tintaCinturonNegro,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo grupo'),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _celdasDiaSemana(List<GrupoAcademia> grupos, int dia) {
    final entrenan = <({int idx, GrupoAcademia grupo})>[];
    for (var i = 0; i < grupos.length; i++) {
      if (grupos[i].entrenaElDia(dia)) {
        entrenan.add((idx: i, grupo: grupos[i]));
      }
    }
    if (entrenan.isEmpty) {
      return const <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Text('—', style: TextStyle(color: ColoresDoyang.tintaGrafito)),
        ),
      ];
    }
    return entrenan.map((e) {
      final inicial = e.grupo.nombre.replaceFirst('Grupo ', '').trim();
      final corto = inicial.length > 2 ? inicial.substring(0, 2) : inicial;
      final esPrimero = e.idx % 2 == 0;
      return Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: esPrimero ? const Color(0xFFE8EEF8) : const Color(0xFFFEF3DC),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          corto,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: esPrimero ? ColoresDoyang.azulChung : ColoresDoyang.ambarTatami,
          ),
        ),
      );
    }).toList();
  }
}

class _TarjetaGrupoDoyang extends StatelessWidget {
  final GrupoAcademia grupo;
  final List<GrupoAcademia> todosGrupos;
  final MotorDoyang motor;
  final bool soloLectura;
  final VoidCallback onEditar;

  const _TarjetaGrupoDoyang({
    required this.grupo,
    required this.todosGrupos,
    required this.motor,
    required this.soloLectura,
    required this.onEditar,
  });

  @override
  Widget build(BuildContext context) {
    final instructores = grupo.instructoresIds.map((id) {
      final p = motor.personalAcademia.where((x) => x.id == id).firstOrNull;
      return p?.nombre ?? 'Sin instructor asignado';
    }).toSet().join(', ');
    final asistenciaPct = motor.asistenciaMesGrupo(grupo.id);
    final resumenes = grupo.resumenHorariosAgrupados();

    // Detectar qué días coincide con otro grupo.
    final coincidencias = <String>{};
    for (var d = DateTime.monday; d <= DateTime.sunday; d++) {
      for (final otro in todosGrupos) {
        if (otro.id != grupo.id && grupo.coincideCon(otro, d)) {
          coincidencias.add('Junto con ${otro.nombre}');
        }
      }
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      grupo.nombre.toUpperCase(),
                      style: TipografiaDoyang.tituloSeccion(
                        color: ColoresDoyang.tintaCinturonNegro,
                      ),
                    ),
                    Text(
                      'Instructor: $instructores · ${grupo.nivel.etiqueta}',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.tintaGrafito,
                      ),
                    ),
                  ],
                ),
              ),
              if (!soloLectura)
                IconButton(
                  key: Key('btn-editar-grupo-${grupo.id}'),
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: onEditar,
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final linea in resumenes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.access_time,
                    size: 16,
                    color: ColoresDoyang.tintaGrafito,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      linea,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: ColoresDoyang.tintaCinturonNegro,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (coincidencias.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              children: <Widget>[
                for (final c in coincidencias)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3DC),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      c,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: ColoresDoyang.ambarTatami,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                '${grupo.alumnosIds.length} alumnos',
                style: TipografiaDoyang.metadato(
                  color: ColoresDoyang.tintaGrafito,
                ),
              ),
              const SizedBox(width: 14),
              Text(
                'Asistencia del mes: ',
                style: TipografiaDoyang.metadato(
                  color: ColoresDoyang.tintaGrafito,
                ),
              ),
              Text(
                '$asistenciaPct%',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: ColoresDoyang.jadeAprobado,
                ),
              ),
            ],
          ),
          if (!soloLectura && grupo.alumnosIds.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: <Widget>[
                TextButton.icon(
                  key: Key('btn-avisar-grupo-${grupo.id}'),
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => mostrarNuevoAviso(context, grupoId: grupo.id),
                  icon: const Icon(Icons.campaign_outlined, size: 18),
                  label: const Text('Avisar al grupo'),
                ),
                TextButton.icon(
                  key: Key('btn-credenciales-${grupo.id}'),
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => descargarCredenciales(context, motor, grupo),
                  icon: const Icon(Icons.qr_code_2, size: 18),
                  label: const Text('Credenciales QR'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

void _abrirModalGrupo(
  BuildContext context, {
  required EstadoAppDoyang estado,
  required ControladorDoyang ctrl,
  GrupoAcademia? existente,
}) {
  final motor = estado.motor;
  final nombreCtrl = TextEditingController(text: existente?.nombre ?? '');
  var nivel = existente?.nivel ?? NivelGrupo.principiante;
  final horario = <int, HorarioDiaGrupo>{
    if (existente != null) ...existente.horarioPorDia,
  };
  final instructoresDisponibles =
      motor.personalAcademia.where((p) => p.activo).toList();
  final instructoresSeleccionados = <String>{
    if (existente != null)
      ...existente.instructoresIds
          .where((id) => instructoresDisponibles.any((p) => p.id == id))
    else if (instructoresDisponibles.length == 1)
      instructoresDisponibles.first.id,
  };
  // Lo que faltó al tocar "Guardar"; se vuelve a revisar con cada cambio.
  var revisado = false;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          // Detectar coincidencia en algún día con otro grupo
          String? avisoJunta;
          for (final entry in horario.entries) {
            for (final otro in motor.gruposAcademia) {
              if (otro.id == existente?.id || !otro.activo) continue;
              final hOtro = otro.horarioDelDia(entry.key);
              if (hOtro != null && hOtro.coincideHorario(entry.value)) {
                avisoJunta =
                    'Mismo día y hora que ${otro.nombre}: entrenan juntos y el pase de lista sale con los dos grupos.';
                break;
              }
            }
            if (avisoJunta != null) break;
          }

          final sinNombre = nombreCtrl.text.trim().isEmpty;
          final faltan = <String>[
            if (sinNombre) 'el nombre del grupo',
            if (horario.isEmpty) 'al menos un día de clase',
            if (instructoresDisponibles.isNotEmpty &&
                instructoresSeleccionados.isEmpty)
              'quién da la clase',
          ];

          return Container(
            margin: EdgeInsets.only(top: 20, bottom: bottomInset),
            decoration: const BoxDecoration(
              color: ColoresDoyang.papelDobok,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ColoresDoyang.bordeFuerte,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              existente == null ? 'NUEVO GRUPO' : 'EDITAR GRUPO',
                              style: TipografiaDoyang.tituloSeccion(
                                color: ColoresDoyang.tintaCinturonNegro,
                              ),
                            ),
                            if (existente != null)
                              Text(
                                '${existente.nombre} · ${existente.alumnosIds.length} alumnos',
                                style: TipografiaDoyang.metadato(
                                  color: ColoresDoyang.tintaGrafito,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: ColoresDoyang.bordePiedra),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        TextField(
                          key: const Key('input-nombre-grupo'),
                          controller: nombreCtrl,
                          onChanged: (_) => setModalState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Nombre del grupo',
                            errorText:
                                revisado && sinNombre ? 'Escribe el nombre.' : null,
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<NivelGrupo>(
                          initialValue: nivel,
                          decoration: const InputDecoration(labelText: 'Nivel'),
                          items: NivelGrupo.values
                              .map(
                                (n) => DropdownMenuItem<NivelGrupo>(
                                  value: n,
                                  child: Text(n.etiqueta),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModalState(() => nivel = v);
                          },
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Horario por día',
                          style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
                            color: ColoresDoyang.tintaCinturonNegro,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Prende los días de clase y toca la hora para cambiarla. Cada día puede tener su propia hora.',
                          style: TipografiaDoyang.metadato(
                            color: ColoresDoyang.tintaGrafito,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (var d = DateTime.monday; d <= DateTime.sunday; d++) ...<Widget>[
                          _FilaHorarioDia(
                            dia: d,
                            horario: horario[d],
                            onToggle: (activo) {
                              setModalState(() {
                                if (activo) {
                                  horario[d] = HorarioDiaGrupo(
                                    diaSemana: d,
                                    horaInicio: '4:30 PM',
                                    horaFin: '5:30 PM',
                                  );
                                } else {
                                  horario.remove(d);
                                }
                              });
                            },
                            onEditarHora: () async {
                              final actual = horario[d];
                              final iniMin = actual != null
                                  ? (parsearMinutosHora(actual.horaInicio) ?? 16 * 60 + 30)
                                  : 16 * 60 + 30;
                              final finMin = actual != null
                                  ? (parsearMinutosHora(actual.horaFin) ?? 17 * 60 + 30)
                                  : 17 * 60 + 30;
                              final pickedIni = await showTimePicker(
                                context: ctx,
                                helpText: 'Hora de inicio (${nombreDiaSemana(d)})',
                                initialTime: TimeOfDay(
                                  hour: iniMin ~/ 60,
                                  minute: iniMin % 60,
                                ),
                              );
                              if (pickedIni == null || !ctx.mounted) return;
                              final pickedFin = await showTimePicker(
                                context: ctx,
                                helpText: 'Hora de fin (${nombreDiaSemana(d)})',
                                initialTime: TimeOfDay(
                                  hour: finMin ~/ 60,
                                  minute: finMin % 60,
                                ),
                              );
                              if (pickedFin == null) return;
                              final strIni = formatearMinutos12h(
                                pickedIni.hour * 60 + pickedIni.minute,
                              );
                              final strFin = formatearMinutos12h(
                                pickedFin.hour * 60 + pickedFin.minute,
                              );
                              setModalState(() {
                                horario[d] = HorarioDiaGrupo(
                                  diaSemana: d,
                                  horaInicio: strIni,
                                  horaFin: strFin,
                                );
                              });
                            },
                          ),
                          const SizedBox(height: 6),
                        ],
                        if (avisoJunta != null) ...<Widget>[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3DC),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: <Widget>[
                                const Icon(
                                  Icons.groups_outlined,
                                  color: ColoresDoyang.ambarTatami,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    avisoJunta,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: ColoresDoyang.ambarTatami,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Text(
                          'Instructores',
                          style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
                            color: ColoresDoyang.tintaCinturonNegro,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            for (final p in instructoresDisponibles)
                              FilterChip(
                                label: Text(p.nombre),
                                selected: instructoresSeleccionados.contains(p.id),
                                onSelected: (sel) {
                                  setModalState(() {
                                    if (sel) {
                                      instructoresSeleccionados.add(p.id);
                                    } else {
                                      instructoresSeleccionados.remove(p.id);
                                    }
                                  });
                                },
                              ),
                          ],
                        ),
                        if (instructoresDisponibles.isEmpty)
                          Text(
                            'Todavía no hay personal. El grupo queda sin instructor; '
                            'agrégalo en Nómina y después edita el grupo.',
                            style: TipografiaDoyang.metadato(
                              color: ColoresDoyang.tintaGrafito,
                            ),
                          ),
                        if (existente != null) ...<Widget>[
                          const SizedBox(height: 12),
                          TextButton.icon(
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: ctx,
                                builder: (dCtx) => AlertDialog(
                                  title: const Text('Eliminar grupo'),
                                  content: Text(
                                    existente.alumnosIds.isEmpty
                                        ? '¿Seguro que deseas eliminar "${existente.nombre}"?'
                                        : 'Este grupo tiene ${existente.alumnosIds.length} alumno(s). Al eliminar el grupo, los alumnos seguirán en la app pero quedarán sin grupo. ¿Continuar?',
                                  ),
                                  actions: <Widget>[
                                    TextButton(
                                      onPressed: () => Navigator.of(dCtx).pop(false),
                                      child: const Text('Cancelar'),
                                    ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: ColoresDoyang.selloHong,
                                      ),
                                      onPressed: () => Navigator.of(dCtx).pop(true),
                                      child: const Text('Eliminar'),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true && ctx.mounted) {
                                ctrl.eliminarGrupoAcademia(existente.id);
                                Navigator.of(ctx).pop();
                              }
                            },
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              foregroundColor: ColoresDoyang.selloHong,
                            ),
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Eliminar grupo'),
                          ),
                        ],
                        const SizedBox(height: 16),
                        if (revisado && faltan.isNotEmpty) ...<Widget>[
                          Text(
                            'Falta: ${faltan.join(', ')}.',
                            key: const Key('grupo-faltan'),
                            style: TipografiaDoyang.cuerpo(
                              color: ColoresDoyang.selloHong,
                              peso: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Row(
                          children: <Widget>[
                            Expanded(
                              flex: 2,
                              child: OutlinedButton(
                                onPressed: () => Navigator.of(ctx).pop(),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 56),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: const Text('Cancelar'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 3,
                              child: FilledButton.icon(
                                key: const Key('btn-guardar-grupo'),
                                onPressed: () {
                                  if (faltan.isNotEmpty) {
                                    setModalState(() => revisado = true);
                                    return;
                                  }
                                  final nombre = nombreCtrl.text.trim();
                                  // 'inst-1' es la marca de "sin instructor": las
                                  // versiones anteriores no abren un grupo vacío.
                                  final listaInstr = instructoresSeleccionados.isNotEmpty
                                      ? instructoresSeleccionados.toList()
                                      : <String>['inst-1'];
                                  if (ctrl.guardarGrupoAcademia(
                                    id: existente?.id,
                                    nombre: nombre,
                                    nivel: nivel,
                                    horarioPorDia: horario,
                                    instructorId: listaInstr.first,
                                    instructoresIds: listaInstr,
                                  )) {
                                    Navigator.of(ctx).pop();
                                  }
                                },
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 56),
                                  backgroundColor: ColoresDoyang.tintaCinturonNegro,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(Icons.check, size: 18),
                                label: const Text('Guardar'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _FilaHorarioDia extends StatelessWidget {
  final int dia;
  final HorarioDiaGrupo? horario;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEditarHora;

  const _FilaHorarioDia({
    required this.dia,
    required this.horario,
    required this.onToggle,
    required this.onEditarHora,
  });

  @override
  Widget build(BuildContext context) {
    final activo = horario != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 82,
            child: Text(
              nombreDiaSemana(dia),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: ColoresDoyang.tintaCinturonNegro,
              ),
            ),
          ),
          Expanded(
            child: activo
                ? OutlinedButton.icon(
                    onPressed: onEditarHora,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      foregroundColor: ColoresDoyang.tintaCinturonNegro,
                      side: const BorderSide(color: ColoresDoyang.bordeFuerte),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.access_time, size: 16),
                    label: Text(
                      horario!.rangoLegible,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                : Text(
                    'No hay clase',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          Switch(
            value: activo,
            activeTrackColor: ColoresDoyang.tintaCinturonNegro,
            onChanged: onToggle,
          ),
        ],
      ),
    );
  }
}

