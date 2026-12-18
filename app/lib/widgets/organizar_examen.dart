import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/belt_widget.dart';
import '../theme/tema_doyang.dart';
import 'campo_fecha_calendario.dart';
import 'dialogo_rubros_examen.dart';

/// Recepción prepara el día del examen: horarios de los bloques, quién va en
/// cada uno, su número y la asistencia. La tablet del sinodal lee de aquí.
class OrganizarExamen extends StatelessWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;
  final ConvocatoriaExamen convocatoria;

  const OrganizarExamen({
    super.key,
    required this.estado,
    required this.ctrl,
    required this.convocatoria,
  });

  MotorDoyang get _motor => estado.motor;

  String _nombre(InscripcionExamen i) =>
      _motor.obtenerAlumnoPorId(i.alumnoId).nombreCompleto;

  @override
  Widget build(BuildContext context) {
    final inscritos = _motor.inscritosOrdenadosParaExamen(convocatoria.id);
    final sinBloque = inscritos.where((i) => i.bloqueOpcional == null).toList();
    final abiertos = convocatoria.bloques.where((b) => !b.firmado).toList();
    final debiendo = _motor.pendientesDePagoExamen(convocatoria.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: DimensionesDoyang.espacioSm,
          runSpacing: DimensionesDoyang.espacioSm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            OutlinedButton.icon(
              key: const Key('examen-datos'),
              onPressed: convocatoria.cerrada ||
                      convocatoria.bloques.any((b) => b.firmado)
                  ? null
                  : () => showDialog<void>(
                        context: context,
                        builder: (context) => _DialogoDatosExamen(
                          ctrl: ctrl,
                          convocatoria: convocatoria,
                        ),
                      ),
              icon: const Icon(Icons.event_rounded),
              label: const Text('Cambiar fecha o sinodal'),
            ),
            OutlinedButton.icon(
              key: const Key('examen-agregar-bloque'),
              onPressed: convocatoria.cerrada || convocatoria.bloques.length >= 9
                  ? null
                  : () => _editarBloque(context, null),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Agregar bloque'),
            ),
            OutlinedButton.icon(
              key: const Key('examen-grupos-btn'),
              onPressed: convocatoria.cerrada
                  ? null
                  : () => _editarGrupoExamen(context, null),
              icon: const Icon(Icons.groups_2_outlined),
              label: const Text('Nuevo grupo de examen'),
            ),
            if (!convocatoria.cerrada && convocatoria.gruposExamen.isNotEmpty)
              FilledButton.icon(
                key: const Key('examen-grupos-a-bloques'),
                onPressed: () => _convertirGruposABloques(inscritos),
                icon: const Icon(Icons.auto_fix_high_rounded),
                label: const Text('Usar grupos como bloques'),
              ),
            OutlinedButton(
              key: const Key('examen-minima'),
              onPressed: convocatoria.cerrada ||
                      convocatoria.bloques.any((b) => b.firmado)
                  ? null
                  : () => _cambiarMinima(context),
              child: Text(
                'Mínima para aprobar: '
                '${convocatoria.calificacionMinima.toStringAsFixed(1)}',
              ),
            ),
            if (!convocatoria.cerrada &&
                !convocatoria.bloques.any((b) => b.firmado))
              OutlinedButton.icon(
                key: const Key('examen-rubros-btn'),
                onPressed: () async {
                  final conNotas = <SeccionExamen>{
                    for (final ins in inscritos)
                      if (ins.evaluacionOpcional case final ev?)
                        ...ev.calificaciones.keys,
                  };
                  final res = await mostrarDialogoRubrosExamen(
                    context,
                    tituloExamen: convocatoria.titulo,
                    rubrosIniciales: convocatoria.rubrosActivos,
                    minimaInicial: convocatoria.calificacionMinima,
                    rubrosConCalificaciones: conNotas,
                  );
                  if (res == null) return;
                  ctrl.actualizarRubrosExamen(
                    convocatoriaId: convocatoria.id,
                    rubrosActivos: res.rubrosActivos,
                    calificacionMinima: res.minima,
                  );
                },
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: Text(
                  'Rubros (${convocatoria.rubrosActivos.length}/5)',
                ),
              ),
            if (convocatoria.numerosFijos)
              Text(
                'Números fijos: ya no cambian.',
                style: TipografiaDoyang.celda(peso: FontWeight.w600),
              )
            else
              OutlinedButton.icon(
                key: const Key('examen-fijar-numeros'),
                onPressed: inscritos.isEmpty || sinBloque.isNotEmpty
                    ? null
                    : () => _fijarNumeros(context),
                icon: const Icon(Icons.lock_outline_rounded),
                label: const Text('Fijar números'),
              ),
          ],
        ),
        if (!convocatoria.cerrada &&
            convocatoria.bloques.any((b) => b.firmado)) ...<Widget>[
          const SizedBox(height: DimensionesDoyang.espacioSm),
          Text(
            'Ya hay un bloque firmado: la fecha, el sinodal y la mínima ya no cambian.',
            style: TipografiaDoyang.celda(peso: FontWeight.w600),
          ),
        ],
        if (debiendo.isNotEmpty) ...<Widget>[
          const SizedBox(height: DimensionesDoyang.espacioMd),
          _Recuadro(
            key: const Key('examen-esperan-pago'),
            fondo: ColoresDoyang.fondoAmbarSuave,
            child: Text(
              'Aprobaron y suben de grado al pagar su examen: '
              '${debiendo.map(_nombre).join(', ')}.',
              style: TipografiaDoyang.celda(
                color: ColoresDoyang.ambarTatami,
                peso: FontWeight.w700,
              ),
            ),
          ),
        ],
        const SizedBox(height: DimensionesDoyang.espacioMd),
        if (convocatoria.gruposExamen.isNotEmpty) ...<Widget>[
          _Recuadro(
            fondo: ColoresDoyang.papelDobok,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Grupos de examen (independientes del grupo de clase)',
                  style: TipografiaDoyang.subtituloSeccion(),
                ),
                const SizedBox(height: 8),
                for (final ge in convocatoria.gruposExamen)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: InkWell(
                                key: Key('btn-abrir-grupo-examen-${ge.id}'),
                                borderRadius: BorderRadius.circular(8),
                                onTap: convocatoria.cerrada
                                    ? null
                                    : () => _seleccionarAlumnosGrupoExamen(
                                          context,
                                          ge,
                                          inscritos,
                                        ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                    horizontal: 4,
                                  ),
                                  child: Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: Text(
                                          '${ge.nombre} (${inscritos.where((i) => i.grupoExamenIdOpcional == ge.id).length} alumno(s))',
                                          style: TipografiaDoyang.celda(
                                            peso: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      if (!convocatoria.cerrada) ...<Widget>[
                                        const SizedBox(width: 6),
                                        Icon(
                                          Icons.checklist_rounded,
                                          size: 18,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Elegir alumnos',
                                          style: TipografiaDoyang.metadato(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                            peso: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (!convocatoria.cerrada) ...<Widget>[
                              IconButton(
                                tooltip: 'Renombrar grupo de examen',
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                onPressed: () => _editarGrupoExamen(context, ge),
                              ),
                              IconButton(
                                tooltip: 'Eliminar grupo de examen',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: ColoresDoyang.selloHong,
                                ),
                                onPressed: () => ctrl.eliminarGrupoExamen(
                                  convocatoriaId: convocatoria.id,
                                  grupoExamenId: ge.id,
                                ),
                              ),
                            ],
                          ],
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final i
                                in inscritos.where((x) => x.grupoExamenIdOpcional == ge.id))
                              ActionChip(
                                label: Text('${_nombre(i)} · Mover a'),
                                onPressed: convocatoria.cerrada
                                    ? null
                                    : () => _moverDeGrupoExamen(context, i),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (inscritos.any((i) => i.grupoExamenIdOpcional == null)) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    'Sin grupo de examen:',
                    style: TipografiaDoyang.metadato(),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final i
                          in inscritos.where((x) => x.grupoExamenIdOpcional == null))
                        ActionChip(
                          label: Text('${_nombre(i)} · Asignar grupo'),
                          onPressed: convocatoria.cerrada
                              ? null
                              : () => _moverDeGrupoExamen(context, i),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: DimensionesDoyang.espacioMd),
        ],
        if (inscritos.isEmpty) ...<Widget>[
          Text(
            'Inscribe alumnos abajo y aparecerán aquí para acomodarlos.',
            style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
          ),
          const SizedBox(height: DimensionesDoyang.espacioMd),
        ] else if (convocatoria.bloques.isEmpty)
          Text(
            'Agrega el primer bloque con su horario para acomodar a '
            '${inscritos.length} inscrito(s).',
            style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
          ),
        if (sinBloque.isNotEmpty && convocatoria.bloques.isNotEmpty) ...<Widget>[
          _Recuadro(
            fondo: ColoresDoyang.papelDobok,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  sinBloque.length == 1
                      ? '1 alumno sin bloque: todavía no se puede calificar'
                      : '${sinBloque.length} alumnos sin bloque: todavía no se pueden calificar',
                  style: TipografiaDoyang.celda(peso: FontWeight.w700),
                ),
                const SizedBox(height: DimensionesDoyang.espacioSm),
                Wrap(
                  spacing: DimensionesDoyang.espacioSm,
                  runSpacing: DimensionesDoyang.espacioSm,
                  children: <Widget>[
                    for (final b in abiertos)
                      FilledButton(
                        key: Key('examen-todos-al-${b.numero}'),
                        onPressed: () => _sumar(b.numero, sinBloque),
                        child: Text(
                          'Poner a todos en el bloque ${b.numero}, por cinta y edad',
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: DimensionesDoyang.espacioSm),
                for (final i in sinBloque)
                  _FilaAlumno(
                    insc: i,
                    nombre: _nombre(i),
                    grado: _motor.obtenerGradoPorId(i.gradoActualId),
                    rubrosActivos: convocatoria.rubrosActivos,
                    acciones: <Widget>[
                      for (final b in abiertos)
                        TextButton(
                          key: Key('examen-poner-${i.alumnoId}-${b.numero}'),
                          onPressed: () => _sumar(b.numero, <InscripcionExamen>[i]),
                          child: Text('Al bloque ${b.numero}'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: DimensionesDoyang.espacioMd),
        ],
        for (final b in convocatoria.bloques) ...<Widget>[
          _bloque(context, b, _delBloque(b.numero), abiertos),
          const SizedBox(height: DimensionesDoyang.espacioMd),
        ],
      ],
    );
  }

  List<InscripcionExamen> _delBloque(int bloque) => _motor.inscripcionesExamen
      .where((i) =>
          i.convocatoriaId == convocatoria.id && i.bloqueOpcional == bloque)
      .toList()
    ..sort((a, b) => (a.numeroOpcional ?? 0).compareTo(b.numeroOpcional ?? 0));

  void _asignar(int bloque, List<InscripcionExamen> orden) =>
      ctrl.asignarBloqueExamen(
        convocatoriaId: convocatoria.id,
        bloque: bloque,
        inscripcionIdsEnOrden: orden.map((i) => i.id).toList(),
      );

  /// Los nuevos van al final, para no deshacer el orden que ya se puso.
  void _sumar(int bloque, List<InscripcionExamen> nuevos) =>
      _asignar(bloque, <InscripcionExamen>[..._delBloque(bloque), ...nuevos]);

  Widget _bloque(
    BuildContext context,
    BloqueExamen bloque,
    List<InscripcionExamen> alumnos,
    List<BloqueExamen> abiertos,
  ) {
    final editable = !bloque.firmado && !convocatoria.cerrada;
    final reordenable = editable && !convocatoria.numerosFijos;
    return _Recuadro(
      key: Key('examen-bloque-${bloque.numero}'),
      fondo: ColoresDoyang.papelDobok,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: DimensionesDoyang.espacioSm,
            children: <Widget>[
              Text(
                'Bloque ${bloque.numero} · ${bloque.horaInicio} a ${bloque.horaFin} · '
                '${alumnos.length == 1 ? '1 alumno' : '${alumnos.length} alumnos'}',
                style: TipografiaDoyang.subtituloSeccion(),
              ),
              if (bloque.firmado)
                Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      'Firmado por ${bloque.firmadoPorOpcional}',
                      style: TipografiaDoyang.celda(
                        color: ColoresDoyang.jadeAprobado,
                        peso: FontWeight.w700,
                      ),
                    ),
                    if (bloque.firmaPngBase64Opcional case final firmaB64?
                        when firmaB64.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: ColoresDoyang.bordePiedra),
                        ),
                        child: Image.memory(
                          base64Decode(firmaB64),
                          width: 72,
                          height: 24,
                          fit: BoxFit.contain,
                        ),
                      ),
                    if (!convocatoria.cerrada)
                      OutlinedButton.icon(
                        key: Key('examen-reabrir-bloque-${bloque.numero}'),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text('¿Reabrir el bloque ${bloque.numero}?'),
                              content: const Text(
                                'Podrás cambiar las calificaciones de este bloque. '
                                'Los resultados no cuentan hasta que lo firmes otra vez.',
                              ),
                              actions: <Widget>[
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(false),
                                  child: const Text('Cancelar'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: const Text('Reabrir bloque'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            ctrl.reabrirBloqueExamen(
                              convocatoriaId: convocatoria.id,
                              bloque: bloque.numero,
                            );
                          }
                        },
                        icon: const Icon(Icons.lock_open_rounded, size: 16),
                        label: const Text('Reabrir bloque'),
                      ),
                  ],
                )
              else if (editable)
                Wrap(
                  children: <Widget>[
                    TextButton(
                      onPressed: () => _editarBloque(context, bloque),
                      child: const Text('Cambiar horario'),
                    ),
                    if (alumnos.isEmpty)
                      TextButton(
                        key: Key('examen-quitar-bloque-${bloque.numero}'),
                        onPressed: () => ctrl.organizarBloquesExamen(
                          convocatoriaId: convocatoria.id,
                          bloques: convocatoria.bloques
                              .where((b) => b.numero != bloque.numero)
                              .toList(),
                        ),
                        child: const Text('Quitar bloque'),
                      ),
                  ],
                ),
            ],
          ),
          if (alumnos.isEmpty)
            Text(
              'Sin alumnos todavía.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            ),
          for (var n = 0; n < alumnos.length; n++)
            _FilaAlumno(
              insc: alumnos[n],
              nombre: _nombre(alumnos[n]),
              grado: _motor.obtenerGradoPorId(alumnos[n].gradoActualId),
              rubrosActivos: convocatoria.rubrosActivos,
              revisionNecesaria: _motor
                  .obtenerAlumnoPorId(alumnos[n].alumnoId)
                  .revisionNecesaria,
              acciones: <Widget>[
                if (editable)
                  OutlinedButton(
                    key: Key('examen-asistencia-${alumnos[n].alumnoId}'),
                    onPressed: () => ctrl.marcarPresenciaExamen(
                      alumnos[n].id,
                      alumnos[n].falto,
                    ),
                    child: Text(alumnos[n].falto ? 'Sí llegó' : 'Marcar falta'),
                  ),
                if (reordenable) ...<Widget>[
                  IconButton(
                    tooltip: 'Subir a ${_nombre(alumnos[n])}',
                    onPressed: n == 0
                        ? null
                        : () => _asignar(bloque.numero, _mover(alumnos, n, n - 1)),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                  IconButton(
                    tooltip: 'Bajar a ${_nombre(alumnos[n])}',
                    onPressed: n == alumnos.length - 1
                        ? null
                        : () => _asignar(bloque.numero, _mover(alumnos, n, n + 1)),
                    icon: const Icon(Icons.arrow_downward_rounded),
                  ),
                  PopupMenuButton<int>(
                    key: Key('examen-mover-${alumnos[n].alumnoId}'),
                    tooltip: 'Mover a ${_nombre(alumnos[n])} de bloque',
                    icon: const Icon(Icons.swap_horiz_rounded),
                    onSelected: (destino) => destino == 0
                        ? _asignar(
                            bloque.numero,
                            List<InscripcionExamen>.of(alumnos)..removeAt(n),
                          )
                        : _pasar(alumnos[n], bloque.numero, destino),
                    itemBuilder: (context) => <PopupMenuEntry<int>>[
                      for (final b in abiertos)
                        if (b.numero != bloque.numero)
                          PopupMenuItem<int>(
                            value: b.numero,
                            child: Text('Pasar al bloque ${b.numero}'),
                          ),
                      const PopupMenuItem<int>(
                        value: 0,
                        child: Text('Sacar del bloque'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  static List<InscripcionExamen> _mover(
    List<InscripcionExamen> lista,
    int de,
    int a,
  ) {
    final copia = List<InscripcionExamen>.of(lista);
    copia.insert(a, copia.removeAt(de));
    return copia;
  }

  /// Sale de un bloque (los demás se recorren) y entra al final del otro.
  void _pasar(InscripcionExamen insc, int de, int a) {
    _asignar(de, _delBloque(de).where((i) => i.id != insc.id).toList());
    _sumar(a, <InscripcionExamen>[insc]);
  }

  void _convertirGruposABloques(List<InscripcionExamen> inscritos) {
    final grupos = convocatoria.gruposExamen.take(9).toList();
    if (grupos.isEmpty) return;
    final bloques = <BloqueExamen>[
      for (var i = 0; i < grupos.length; i++)
        if (convocatoria.bloque(i + 1) case final existente?
            when existente.firmado)
          existente
        else
          BloqueExamen(
            numero: i + 1,
            horaInicio: '${(9 + i).toString().padLeft(2, '0')}:00',
            horaFin: '${(10 + i).toString().padLeft(2, '0')}:00',
          ),
    ];
    final ok = ctrl.organizarBloquesExamen(
      convocatoriaId: convocatoria.id,
      bloques: bloques,
    );
    if (!ok) return;
    for (var i = 0; i < grupos.length; i++) {
      if (convocatoria.bloque(i + 1)?.firmado ?? false) continue;
      final ge = grupos[i];
      final ids = inscritos
          .where((ins) => ins.grupoExamenIdOpcional == ge.id)
          .map((ins) => ins.id)
          .toList();
      if (ids.isNotEmpty) {
        ctrl.asignarBloqueExamen(
          convocatoriaId: convocatoria.id,
          bloque: i + 1,
          inscripcionIdsEnOrden: ids,
        );
      }
    }
  }

  Future<void> _editarBloque(BuildContext context, BloqueExamen? bloque) async {
    final horario = await showDialog<({String inicio, String fin})>(
      context: context,
      builder: (context) => _DialogoHorario(
        bloque: bloque,
        sugerido: convocatoria.bloques.lastOrNull?.horaFin,
      ),
    );
    if (horario == null) return;
    final usados = convocatoria.bloques.map((b) => b.numero).toSet();
    final nuevo = bloque?.copyWith(
          horaInicio: horario.inicio,
          horaFin: horario.fin,
        ) ??
        BloqueExamen(
          numero: <int>[for (var i = 1; i <= 9; i++) i]
              .firstWhere((n) => !usados.contains(n)),
          horaInicio: horario.inicio,
          horaFin: horario.fin,
        );
    ctrl.organizarBloquesExamen(
      convocatoriaId: convocatoria.id,
      bloques: <BloqueExamen>[
        ...convocatoria.bloques.where((b) => b.numero != nuevo.numero),
        nuevo,
      ],
    );
  }

  Future<void> _cambiarMinima(BuildContext context) async {
    final minima = await showDialog<double>(
      context: context,
      builder: (context) =>
          _DialogoMinima(actual: convocatoria.calificacionMinima),
    );
    if (minima == null) return;
    ctrl.organizarBloquesExamen(
      convocatoriaId: convocatoria.id,
      bloques: convocatoria.bloques,
      calificacionMinima: minima,
    );
  }

  Future<void> _fijarNumeros(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Fijar los números'),
        content: const Text(
          'Hazlo justo antes de imprimir las pegatinas. Después nadie cambia de '
          'número ni de bloque; solo podrás sumar alumnos nuevos al final.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Todavía no'),
          ),
          FilledButton(
            key: const Key('examen-confirmar-fijar'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Fijar números'),
          ),
        ],
      ),
    );
    if (ok == true) ctrl.fijarNumerosExamen(convocatoria.id);
  }
}

class _Recuadro extends StatelessWidget {
  final Color fondo;
  final Widget child;

  const _Recuadro({super.key, required this.fondo, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(DimensionesDoyang.espacioMd),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: const BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioBoton),
          ),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: child,
      );
}

class _FilaAlumno extends StatelessWidget {
  final InscripcionExamen insc;
  final String nombre;
  final GradoCinta grado;
  final List<SeccionExamen> rubrosActivos;
  final bool revisionNecesaria;
  final List<Widget> acciones;

  const _FilaAlumno({
    required this.insc,
    required this.nombre,
    required this.grado,
    this.rubrosActivos = SeccionExamen.values,
    this.revisionNecesaria = false,
    required this.acciones,
  });

  String? get _estado {
    if (insc.falto) return 'Faltó';
    final ev = insc.evaluacionOpcional;
    if (ev == null) return null;
    if (!ev.tieneResultadoPara(rubrosActivos)) {
      return 'Faltan ${ev.seccionesFaltantesPara(rubrosActivos).length} de ${rubrosActivos.length}';
    }
    final promedio = ev.promedioPara(rubrosActivos);
    final nota = promedio == null ? '' : ' · ${promedio.toStringAsFixed(1)}';
    return ev.aprobadoPara(rubrosActivos) ? 'Aprobado$nota' : 'No aprobado$nota';
  }

  @override
  Widget build(BuildContext context) {
    final estado = _estado;
    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: ColoresDoyang.bordePiedra)),
      ),
      padding: const EdgeInsets.symmetric(vertical: DimensionesDoyang.espacioXs),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: DimensionesDoyang.espacioMd,
        runSpacing: DimensionesDoyang.espacioXs,
        children: <Widget>[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: DimensionesDoyang.espacioSm,
            runSpacing: DimensionesDoyang.espacioXs,
            children: <Widget>[
              if (insc.numeroOpcional != null)
                Text(
                  '${insc.numeroOpcional}',
                  style: TipografiaDoyang.tituloSeccion(),
                ),
              Text(nombre, style: TipografiaDoyang.cuerpo(peso: FontWeight.w600)),
              BeltWidget(grado: grado, minimalista: true),
              if (revisionNecesaria)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: ColoresDoyang.fondoAmbarSuave,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Revisión necesaria',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.ambarTatami,
                      peso: FontWeight.w700,
                    ),
                  ),
                ),
              if (estado != null)
                Text(
                  estado,
                  style: TipografiaDoyang.celda(
                    color: ColoresDoyang.tintaGrafito,
                    peso: FontWeight.w600,
                  ),
                ),
            ],
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: DimensionesDoyang.espacioXs,
            children: acciones,
          ),
        ],
      ),
    );
  }
}

class _DialogoDatosExamen extends StatefulWidget {
  final ControladorDoyang ctrl;
  final ConvocatoriaExamen convocatoria;

  const _DialogoDatosExamen({required this.ctrl, required this.convocatoria});

  @override
  State<_DialogoDatosExamen> createState() => _DialogoDatosExamenState();
}

class _DialogoDatosExamenState extends State<_DialogoDatosExamen> {
  late final _titulo = TextEditingController(text: widget.convocatoria.titulo);
  late final _fecha = TextEditingController(
    text: diaParaEscribir(widget.convocatoria.fechaIso),
  );
  late final _sinodal = TextEditingController(text: widget.convocatoria.sinodal);
  String? _error;

  @override
  void dispose() {
    _titulo.dispose();
    _fecha.dispose();
    _sinodal.dispose();
    super.dispose();
  }

  void _guardar() {
    final error = widget.ctrl.cambiarDatosExamen(
      convocatoriaId: widget.convocatoria.id,
      titulo: _titulo.text,
      fechaIso: _fecha.text,
      sinodal: _sinodal.text,
    );
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Datos del examen'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                key: const Key('examen-datos-titulo'),
                controller: _titulo,
                decoration: const InputDecoration(labelText: 'Nombre del examen'),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              CampoFechaCalendario(
                campoKey: const Key('examen-datos-fecha'),
                controller: _fecha,
                labelText: 'Fecha (día/mes/año)',
                hintText: '20/03/2027',
                helperText: 'El QR del sinodal solo funciona ese día.',
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('examen-datos-sinodal'),
                controller: _sinodal,
                decoration: const InputDecoration(labelText: 'Sinodal'),
                onSubmitted: (_) => _guardar(),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: DimensionesDoyang.espacioMd),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: TipografiaDoyang.celda(color: ColoresDoyang.selloHong),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('examen-datos-guardar'),
            onPressed: _guardar,
            child: const Text('Guardar datos'),
          ),
        ],
      );
}

class _DialogoHorario extends StatefulWidget {
  final BloqueExamen? bloque;
  final String? sugerido;

  const _DialogoHorario({this.bloque, this.sugerido});

  @override
  State<_DialogoHorario> createState() => _DialogoHorarioState();
}

class _DialogoHorarioState extends State<_DialogoHorario> {
  late final _inicio = TextEditingController(
    text: widget.bloque?.horaInicio ?? widget.sugerido ?? '09:00',
  );
  late final _fin = TextEditingController(
    text: widget.bloque?.horaFin ?? _unaHoraDespues(_inicio.text),
  );
  String? _error;

  @override
  void dispose() {
    _inicio.dispose();
    _fin.dispose();
    super.dispose();
  }

  static int? _minutos(String texto) {
    final m = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$').firstMatch(texto.trim());
    return m == null ? null : int.parse(m[1]!) * 60 + int.parse(m[2]!);
  }

  static String _hora(int minutos) =>
      '${(minutos ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutos % 60).toString().padLeft(2, '0')}';

  static String _unaHoraDespues(String inicio) {
    final m = _minutos(inicio) ?? 540;
    return _hora(m + 60 > 23 * 60 + 59 ? 23 * 60 + 59 : m + 60);
  }

  void _guardar() {
    final inicio = _minutos(_inicio.text);
    final fin = _minutos(_fin.text);
    if (inicio == null || fin == null) {
      setState(() => _error = 'Escribe las horas así: 09:00 o 17:30.');
      return;
    }
    if (fin <= inicio) {
      setState(() => _error = 'El bloque tiene que terminar después de empezar.');
      return;
    }
    Navigator.of(context).pop((inicio: _hora(inicio), fin: _hora(fin)));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(
          widget.bloque == null
              ? 'Nuevo bloque'
              : 'Horario del bloque ${widget.bloque!.numero}',
        ),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                key: const Key('bloque-inicio'),
                controller: _inicio,
                keyboardType: TextInputType.datetime,
                decoration:
                    const InputDecoration(labelText: 'Empieza (24 horas)'),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('bloque-fin'),
                controller: _fin,
                keyboardType: TextInputType.datetime,
                decoration: InputDecoration(
                  labelText: 'Termina (24 horas)',
                  errorText: _error,
                  errorMaxLines: 2,
                ),
                onSubmitted: (_) => _guardar(),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('bloque-guardar'),
            onPressed: _guardar,
            child: const Text('Guardar bloque'),
          ),
        ],
      );
}

class _DialogoMinima extends StatefulWidget {
  final double actual;

  const _DialogoMinima({required this.actual});

  @override
  State<_DialogoMinima> createState() => _DialogoMinimaState();
}

class _DialogoMinimaState extends State<_DialogoMinima> {
  late final _campo =
      TextEditingController(text: widget.actual.toStringAsFixed(1));
  String? _error;

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  void _guardar() {
    final v = double.tryParse(_campo.text.trim().replaceAll(',', '.'));
    if (v == null || !(v >= 0 && v <= 10)) {
      setState(() => _error = 'Escribe un número de 0 a 10, por ejemplo 7.5.');
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Mínima para aprobar'),
        content: SizedBox(
          width: 320,
          child: TextField(
            key: const Key('examen-minima-campo'),
            controller: _campo,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Promedio de 0 a 10',
              errorText: _error,
              errorMaxLines: 2,
            ),
            onSubmitted: (_) => _guardar(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('examen-minima-guardar'),
            onPressed: _guardar,
            child: const Text('Guardar mínima'),
          ),
        ],
      );
}

extension on OrganizarExamen {
  Future<void> _editarGrupoExamen(
    BuildContext context,
    GrupoExamen? actual,
  ) async {
    final nombreCtrl = TextEditingController(text: actual?.nombre ?? '');
    final instructores = _motor.personalAcademia.where((p) => p.activo).toList();
    final elegidos = Set<String>.from(actual?.instructoresIds ?? const <String>[]);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(actual == null ? 'Nuevo grupo de examen' : 'Editar grupo de examen'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: nombreCtrl,
                decoration: const InputDecoration(labelText: 'Nombre del grupo de examen'),
              ),
              if (instructores.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                const Text('Instructores del grupo de examen:'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: <Widget>[
                    for (final inst in instructores)
                      FilterChip(
                        label: Text(inst.nombre),
                        selected: elegidos.contains(inst.id),
                        onSelected: (sel) {
                          setDlg(() {
                            if (sel) {
                              elegidos.add(inst.id);
                            } else {
                              elegidos.remove(inst.id);
                            }
                          });
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && nombreCtrl.text.trim().isNotEmpty) {
      ctrl.guardarGrupoExamen(
        convocatoriaId: convocatoria.id,
        grupoExamenId: actual?.id,
        nombre: nombreCtrl.text.trim(),
        instructoresIds: elegidos.toList(),
      );
    }
    nombreCtrl.dispose();
  }

  Future<void> _moverDeGrupoExamen(
    BuildContext context,
    InscripcionExamen ins,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Mover a ${_nombre(ins)}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final ge in convocatoria.gruposExamen)
              ListTile(
                title: Text(ge.nombre),
                trailing: ins.grupoExamenIdOpcional == ge.id
                    ? const Icon(Icons.check, color: ColoresDoyang.jadeAprobado)
                    : null,
                onTap: () {
                  ctrl.moverInscripcionesAGrupoExamen(
                    convocatoriaId: convocatoria.id,
                    inscripcionIds: <String>[ins.id],
                    grupoExamenId: ge.id,
                  );
                  Navigator.of(ctx).pop();
                },
              ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _seleccionarAlumnosGrupoExamen(
    BuildContext context,
    GrupoExamen ge,
    List<InscripcionExamen> inscritos,
  ) async {
    final iniciales = inscritos
        .where((i) => i.grupoExamenIdOpcional == ge.id)
        .map((i) => i.id)
        .toSet();
    final elegidos = Set<String>.from(iniciales);
    final nombresGrupos = <String, String>{
      for (final g in convocatoria.gruposExamen) g.id: g.nombre,
    };
    var filtro = '';

    final guardar = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) {
          final visibles = inscritos.where((ins) {
            if (filtro.isEmpty) return true;
            return _nombre(ins).toLowerCase().contains(filtro);
          }).toList();
          return AlertDialog(
            title: Text('Alumnos en ${ge.nombre}'),
            content: SizedBox(
              width: 460,
              height: 420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Buscar alumno...',
                      isDense: true,
                    ),
                    onChanged: (v) => setStateDialog(
                      () => filtro = v.trim().toLowerCase(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${elegidos.length} seleccionado(s) de ${inscritos.length}',
                    style: TipografiaDoyang.metadato(
                      peso: FontWeight.w700,
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: visibles.isEmpty
                        ? Center(
                            child: Text(
                              'No hay alumnos que coincidan.',
                              style: TipografiaDoyang.metadato(),
                            ),
                          )
                        : ListView.builder(
                            itemCount: visibles.length,
                            itemBuilder: (_, idx) {
                              final ins = visibles[idx];
                              final marcado = elegidos.contains(ins.id);
                              final otroGrupoId = ins.grupoExamenIdOpcional;
                              final subtitulo = otroGrupoId == null
                                  ? 'Sin grupo de examen'
                                  : otroGrupoId == ge.id
                                      ? 'En este grupo'
                                      : 'Actualmente en: ${nombresGrupos[otroGrupoId] ?? 'Otro grupo'}';
                              return CheckboxListTile(
                                dense: true,
                                value: marcado,
                                title: Text(_nombre(ins)),
                                subtitle: Text(subtitulo),
                                controlAffinity: ListTileControlAffinity.leading,
                                onChanged: (v) => setStateDialog(() {
                                  if (v == true) {
                                    elegidos.add(ins.id);
                                  } else {
                                    elegidos.remove(ins.id);
                                  }
                                }),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );

    if (guardar != true) return;
    final agregados = elegidos.difference(iniciales).toList();
    final quitados = iniciales.difference(elegidos).toList();
    if (agregados.isNotEmpty) {
      ctrl.moverInscripcionesAGrupoExamen(
        convocatoriaId: convocatoria.id,
        inscripcionIds: agregados,
        grupoExamenId: ge.id,
      );
    }
    if (quitados.isNotEmpty) {
      ctrl.moverInscripcionesAGrupoExamen(
        convocatoriaId: convocatoria.id,
        inscripcionIds: quitados,
        grupoExamenId: null,
      );
    }
  }
}
