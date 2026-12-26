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

  /// "+ Agregar alumnos": lleva a la lista de inscripción.
  final VoidCallback? alAgregarAlumnos;

  const OrganizarExamen({
    super.key,
    required this.estado,
    required this.ctrl,
    required this.convocatoria,
    this.alAgregarAlumnos,
  });

  MotorDoyang get _motor => estado.motor;

  String _nombre(InscripcionExamen i) =>
      _motor.obtenerAlumnoPorId(i.alumnoId).nombreCompleto;

  /// Grupos que se muestran como columnas. Un grupo vacío con el mismo nombre
  /// que otro (el "Grupo 1 (0 alumnos)" repetido) no se muestra.
  List<GrupoExamen> _gruposVisibles(List<InscripcionExamen> inscritos) {
    final vistos = <String>{};
    final conAlumnos = <String>{
      for (final i in inscritos) ?i.grupoExamenIdOpcional,
    };
    final visibles = <GrupoExamen>[];
    // Primero los que tienen alumnos, para que el vacío sea el que se esconde.
    final nombresConAlumnos = <String>{
      for (final g in convocatoria.gruposExamen)
        if (conAlumnos.contains(g.id)) g.nombre.trim().toLowerCase(),
    };
    for (final g in convocatoria.gruposExamen) {
      final nombre = g.nombre.trim().toLowerCase();
      final vacio = !conAlumnos.contains(g.id);
      if (vacio && (nombresConAlumnos.contains(nombre) || vistos.contains(nombre))) {
        continue;
      }
      vistos.add(nombre);
      visibles.add(g);
    }
    return visibles;
  }

  static String _cuantos(int n) => n == 1 ? '1 alumno' : '$n alumnos';

  /// Bloque que le toca a la columna del grupo (grupo 1 → bloque 1), solo con
  /// "Usar grupos como bloques" encendido.
  BloqueExamen? _bloqueDeGrupo(int indice) =>
      convocatoria.gruposComoBloques && indice < 9
          ? convocatoria.bloque(indice + 1)
          : null;

  bool _puedeMover(InscripcionExamen ins) {
    if (convocatoria.cerrada) return false;
    if (!convocatoria.gruposComoBloques) return true;
    if (convocatoria.numerosFijos && ins.bloqueOpcional != null) return false;
    final origen = ins.bloqueOpcional;
    return origen == null || !(convocatoria.bloque(origen)?.firmado ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final inscritos = _motor.inscritosOrdenadosParaExamen(convocatoria.id);
    final sinBloque = inscritos.where((i) => i.bloqueOpcional == null).toList();
    final abiertos = convocatoria.bloques.where((b) => !b.firmado).toList();
    final debiendo = _motor.pendientesDePagoExamen(convocatoria.id);
    final grupos = _gruposVisibles(inscritos);
    final idsGrupos = grupos.map((g) => g.id).toSet();
    final sinGrupo = inscritos
        .where((i) => !idsGrupos.contains(i.grupoExamenIdOpcional))
        .toList();
    final cerrado = convocatoria.cerrada;
    final angosto = MediaQuery.sizeOf(context).width < 600;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Arriba solo 3 botones; lo demás vive en "Ajustes del examen".
        Wrap(
          spacing: DimensionesDoyang.espacioSm,
          runSpacing: DimensionesDoyang.espacioSm,
          alignment: WrapAlignment.end,
          children: <Widget>[
            OutlinedButton.icon(
              key: const Key('examen-ajustes'),
              onPressed: cerrado
                  ? null
                  : () => _abrirAjustes(context, inscritos, sinBloque),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Ajustes del examen'),
            ),
            OutlinedButton.icon(
              key: const Key('examen-grupos-btn'),
              onPressed:
                  cerrado ? null : () => _editarGrupoExamen(context, null),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Nuevo grupo'),
            ),
            FilledButton.icon(
              key: const Key('examen-agregar-alumnos'),
              style: FilledButton.styleFrom(
                backgroundColor: ColoresDoyang.tintaCinturonNegro,
                foregroundColor: Colors.white,
              ),
              onPressed: cerrado
                  ? null
                  : alAgregarAlumnos ??
                      (grupos.isEmpty
                          ? null
                          : () => _seleccionarAlumnosGrupoExamen(
                                context,
                                grupos.first,
                                inscritos,
                              )),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Agregar alumnos'),
            ),
          ],
        ),
        const SizedBox(height: DimensionesDoyang.espacioSm),
        // Resumen en píldoras.
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            _Pildora(
              llave: const Key('resumen-examen-alumnos'),
              texto: _cuantos(inscritos.length),
            ),
            _Pildora(
              texto: convocatoria.gruposComoBloques
                  ? '${grupos.length} ${grupos.length == 1 ? 'grupo' : 'grupos'}'
                      ' = ${convocatoria.bloques.length} '
                      '${convocatoria.bloques.length == 1 ? 'bloque' : 'bloques'}'
                  : '${grupos.length} ${grupos.length == 1 ? 'grupo' : 'grupos'}'
                      ' · ${convocatoria.bloques.length} '
                      '${convocatoria.bloques.length == 1 ? 'bloque' : 'bloques'}',
            ),
            _Pildora(texto: '${sinGrupo.length} sin grupo'),
            _Pildora(
              texto:
                  'Mínima ${convocatoria.calificacionMinima.toStringAsFixed(1)}',
            ),
            _Pildora(
              texto: 'Rubros ${convocatoria.rubrosActivos.length} de '
                  '${SeccionExamen.values.length}',
            ),
            if (convocatoria.numerosFijos)
              const _Pildora(texto: 'Números fijos'),
          ],
        ),
        if (!cerrado && convocatoria.bloques.any((b) => b.firmado)) ...<Widget>[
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
        if (inscritos.isEmpty)
          Text(
            'Inscribe alumnos abajo y aparecerán aquí para acomodarlos.',
            style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
          )
        else ...<Widget>[
          Text(
            angosto
                ? 'Cada grupo es una columna. Toca a un alumno para moverlo de grupo.'
                : 'Cada grupo es una columna. Arrastra a un alumno a otra columna para moverlo.',
            style: TipografiaDoyang.metadato(),
          ),
          const SizedBox(height: DimensionesDoyang.espacioSm),
          _TableroGruposExamen(
            key: const Key('tablero-grupos-examen'),
            angosto: angosto,
            columnas: <_DatosColumnaGrupo>[
              if (sinGrupo.isNotEmpty || grupos.isEmpty)
                _DatosColumnaGrupo(
                  grupo: null,
                  titulo: 'Sin grupo',
                  subtitulo: _cuantos(sinGrupo.length),
                  alumnos: sinGrupo,
                ),
              for (var g = 0; g < grupos.length; g++)
                () {
                  final bloque = _bloqueDeGrupo(g);
                  final delGrupo = inscritos
                      .where((i) => i.grupoExamenIdOpcional == grupos[g].id)
                      .toList()
                    ..sort(
                      (a, b) => (a.numeroOpcional ?? 1 << 30)
                          .compareTo(b.numeroOpcional ?? 1 << 30),
                    );
                  return _DatosColumnaGrupo(
                    grupo: grupos[g],
                    titulo: bloque == null
                        ? grupos[g].nombre
                        : '${grupos[g].nombre} · Bloque ${bloque.numero}',
                    subtitulo: bloque == null
                        ? _cuantos(delGrupo.length)
                        : '${bloque.horaInicio} a ${bloque.horaFin} · '
                            '${_cuantos(delGrupo.length)}',
                    alumnos: delGrupo,
                  );
                }(),
            ],
            nombreDe: _nombre,
            gradoDe: (i) => _motor.obtenerGradoPorId(i.gradoActualId),
            puedeMover: _puedeMover,
            alSoltar: (ins, destino) => _moverAGrupo(ins, destino?.id, grupos),
            alTocarAlumno: (ins) async {
              if (!_puedeMover(ins)) return;
              final destino = await _elegirGrupoDestino(context, ins, grupos);
              if (destino != null) _moverAGrupo(ins, destino.id, grupos);
            },
            menuDe: cerrado
                ? null
                : (grupo) => _MenuGrupo(
                      alRenombrar: () => _editarGrupoExamen(context, grupo),
                      alCambiarHorario: convocatoria.gruposComoBloques &&
                              grupos.indexOf(grupo) < 9
                          ? () => _horarioDeGrupo(context, grupos.indexOf(grupo))
                          : null,
                      alElegirAlumnos: () => _seleccionarAlumnosGrupoExamen(
                        context,
                        grupo,
                        inscritos,
                        grupos: grupos,
                      ),
                      alBorrar: () => _borrarGrupo(context, grupo, inscritos),
                    ),
          ),
        ],
        const SizedBox(height: DimensionesDoyang.espacioLg),
        if (inscritos.isNotEmpty) ...<Widget>[
          Text(
            'Bloques del día: números y asistencia',
            style: TipografiaDoyang.subtituloSeccion(),
          ),
          const SizedBox(height: DimensionesDoyang.espacioSm),
        ],
        if (inscritos.isNotEmpty && convocatoria.bloques.isEmpty)
          Text(
            convocatoria.gruposExamen.isEmpty
                ? 'Agrega el primer bloque con su horario en "Ajustes del examen" '
                    'para acomodar a ${_cuantos(inscritos.length)}.'
                : 'Enciende "Usar grupos como bloques" en "Ajustes del examen" '
                    'o agrega un bloque con su horario.',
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

  /// Mueve a un alumno de grupo. Con "Usar grupos como bloques" también lo
  /// pasa al bloque del grupo, al final de la lista.
  void _moverAGrupo(
    InscripcionExamen ins,
    String? destinoId,
    List<GrupoExamen> grupos,
  ) {
    if (ins.grupoExamenIdOpcional == destinoId) return;
    final ok = ctrl.moverInscripcionesAGrupoExamen(
      convocatoriaId: convocatoria.id,
      inscripcionIds: <String>[ins.id],
      grupoExamenId: destinoId,
    );
    if (!ok || !convocatoria.gruposComoBloques) return;
    final indice =
        destinoId == null ? -1 : grupos.indexWhere((g) => g.id == destinoId);
    final destino = indice >= 0 ? _bloqueDeGrupo(indice) : null;
    final origen = ins.bloqueOpcional;
    if (destino == null || destino.firmado) {
      if (origen != null && !convocatoria.numerosFijos) {
        _asignar(origen, _delBloque(origen).where((i) => i.id != ins.id).toList());
      }
      return;
    }
    if (origen == destino.numero) return;
    if (origen == null) {
      _sumar(destino.numero, <InscripcionExamen>[ins]);
    } else {
      _pasar(ins, origen, destino.numero);
    }
  }

  Future<void> _horarioDeGrupo(BuildContext context, int indice) async {
    final existente = convocatoria.bloque(indice + 1);
    final horario = await showDialog<({String inicio, String fin})>(
      context: context,
      builder: (context) => _DialogoHorario(
        bloque: existente,
        sugerido: convocatoria.bloques.lastOrNull?.horaFin,
      ),
    );
    if (horario == null) return;
    final nuevo = existente?.copyWith(
          horaInicio: horario.inicio,
          horaFin: horario.fin,
        ) ??
        BloqueExamen(
          numero: indice + 1,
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

  Future<void> _borrarGrupo(
    BuildContext context,
    GrupoExamen grupo,
    List<InscripcionExamen> inscritos,
  ) async {
    final cuantos =
        inscritos.where((i) => i.grupoExamenIdOpcional == grupo.id).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Borrar ${grupo.nombre}?'),
        content: Text(
          cuantos == 0
              ? 'El grupo está vacío.'
              : '${_cuantos(cuantos)} ${cuantos == 1 ? 'queda' : 'quedan'} sin grupo. '
                  'Sus calificaciones no se pierden.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('examen-confirmar-borrar-grupo'),
            style: FilledButton.styleFrom(
              backgroundColor: ColoresDoyang.selloHong,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Borrar grupo'),
          ),
        ],
      ),
    );
    if (ok == true) {
      ctrl.eliminarGrupoExamen(
        convocatoriaId: convocatoria.id,
        grupoExamenId: grupo.id,
      );
    }
  }

  /// "Mover a": hoja abajo en celular, ventana en PC.
  Future<GrupoExamen?> _elegirGrupoDestino(
    BuildContext context,
    InscripcionExamen ins,
    List<GrupoExamen> grupos,
  ) {
    final inscritos = _motor.inscritosOrdenadosParaExamen(convocatoria.id);
    final opciones = <({GrupoExamen grupo, String detalle})>[
      for (var g = 0; g < grupos.length; g++)
        (
          grupo: grupos[g],
          detalle: <String>[
            if (_bloqueDeGrupo(g) case final b?)
              'Bloque ${b.numero} · ${b.horaInicio} a ${b.horaFin}',
            _cuantos(
              inscritos
                  .where((i) => i.grupoExamenIdOpcional == grupos[g].id)
                  .length,
            ),
          ].join(' · '),
        ),
    ];
    final hoja = _HojaMoverA(
      nombre: _nombre(ins),
      actualId: ins.grupoExamenIdOpcional,
      opciones: opciones,
    );
    if (MediaQuery.sizeOf(context).width < 600) {
      return showModalBottomSheet<GrupoExamen>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => hoja,
      );
    }
    return showDialog<GrupoExamen>(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: hoja,
        ),
      ),
    );
  }

  Future<void> _abrirAjustes(
    BuildContext context,
    List<InscripcionExamen> inscritos,
    List<InscripcionExamen> sinBloque,
  ) {
    final contenido = _AjustesExamen(
      ctrl: ctrl,
      motor: _motor,
      convocatoria: convocatoria,
      inscritos: inscritos,
      sinBloque: sinBloque,
      alActivarGruposComoBloques: () =>
          _convertirGruposABloques(inscritos),
      alAgregarBloque: (ctx) => _editarBloque(ctx, null),
    );
    if (MediaQuery.sizeOf(context).width < 600) {
      return showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: contenido,
        ),
      );
    }
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: contenido,
        ),
      ),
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
    final grupos = _gruposVisibles(inscritos).take(9).toList();
    if (grupos.isEmpty) return;
    final bloques = <BloqueExamen>[
      for (var i = 0; i < grupos.length; i++)
        convocatoria.bloque(i + 1) ??
            BloqueExamen(
              numero: i + 1,
              horaInicio: '${(9 + i).toString().padLeft(2, '0')}:00',
              horaFin: '${(10 + i).toString().padLeft(2, '0')}:00',
            ),
      // Un bloque de más que ya existía se queda (puede tener alumnos).
      ...convocatoria.bloques.where((b) => b.numero > grupos.length),
    ];
    final ok = ctrl.organizarBloquesExamen(
      convocatoriaId: convocatoria.id,
      bloques: bloques,
    );
    if (!ok || convocatoria.numerosFijos) return;
    for (var i = 0; i < grupos.length; i++) {
      if (convocatoria.bloque(i + 1)?.firmado ?? false) continue;
      final ge = grupos[i];
      final ids = inscritos
          .where((ins) => ins.grupoExamenIdOpcional == ge.id)
          .map((ins) => ins.id)
          .toList();
      ctrl.asignarBloqueExamen(
        convocatoriaId: convocatoria.id,
        bloque: i + 1,
        inscripcionIdsEnOrden: ids,
      );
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

extension on OrganizarExamen {
  Future<void> _editarGrupoExamen(
    BuildContext context,
    GrupoExamen? actual,
  ) async {
    final nombreCtrl = TextEditingController(text: actual?.nombre ?? '');
    final instructores = _motor.personalAcademia.where((p) => p.activo).toList();
    final elegidos = Set<String>.from(actual?.instructoresIds ?? const <String>[]);
    var falta = false;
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
                key: const Key('input-nombre-grupo-examen'),
                controller: nombreCtrl,
                onChanged: (_) => setDlg(() => falta = false),
                decoration: InputDecoration(
                  labelText: 'Nombre del grupo de examen',
                  errorText: falta ? 'Escribe el nombre del grupo.' : null,
                ),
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
              key: const Key('btn-guardar-grupo-examen'),
              onPressed: () => nombreCtrl.text.trim().isEmpty
                  ? setDlg(() => falta = true)
                  : Navigator.of(ctx).pop(true),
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

  Future<void> _seleccionarAlumnosGrupoExamen(
    BuildContext context,
    GrupoExamen ge,
    List<InscripcionExamen> inscritos, {
    List<GrupoExamen>? grupos,
  }) async {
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
    if ((agregados.isNotEmpty || quitados.isNotEmpty) &&
        convocatoria.gruposComoBloques &&
        !convocatoria.numerosFijos) {
      _convertirGruposABloques(
        _motor.inscritosOrdenadosParaExamen(convocatoria.id),
      );
    }
  }
}

/// Píldora del resumen del examen ("40 alumnos", "Mínima 6.0"…).
class _Pildora extends StatelessWidget {
  final String texto;
  final Key? llave;

  const _Pildora({required this.texto, this.llave});

  @override
  Widget build(BuildContext context) => Container(
        key: llave,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: Text(
          texto,
          style: TipografiaDoyang.metadato(
            color: ColoresDoyang.tintaCinturonNegro,
            peso: FontWeight.w600,
          ),
        ),
      );
}

class _DatosColumnaGrupo {
  final GrupoExamen? grupo;
  final String titulo;
  final String subtitulo;
  final List<InscripcionExamen> alumnos;

  const _DatosColumnaGrupo({
    required this.grupo,
    required this.titulo,
    required this.subtitulo,
    required this.alumnos,
  });
}

class _MenuGrupo {
  final VoidCallback alRenombrar;
  final VoidCallback? alCambiarHorario;
  final VoidCallback alElegirAlumnos;
  final VoidCallback alBorrar;

  const _MenuGrupo({
    required this.alRenombrar,
    required this.alCambiarHorario,
    required this.alElegirAlumnos,
    required this.alBorrar,
  });
}

/// 18 · Tablero: cada grupo del examen es una columna. En PC se arrastra a un
/// alumno a otra columna; en celular las columnas se deslizan de lado y se toca
/// al alumno para elegir a dónde moverlo.
class _TableroGruposExamen extends StatelessWidget {
  final bool angosto;
  final List<_DatosColumnaGrupo> columnas;
  final String Function(InscripcionExamen) nombreDe;
  final GradoCinta Function(InscripcionExamen) gradoDe;
  final bool Function(InscripcionExamen) puedeMover;
  final void Function(InscripcionExamen ins, GrupoExamen? destino) alSoltar;
  final void Function(InscripcionExamen ins) alTocarAlumno;
  final _MenuGrupo Function(GrupoExamen grupo)? menuDe;

  const _TableroGruposExamen({
    super.key,
    required this.angosto,
    required this.columnas,
    required this.nombreDe,
    required this.gradoDe,
    required this.puedeMover,
    required this.alSoltar,
    required this.alTocarAlumno,
    required this.menuDe,
  });

  static const double _anchoMinimo = 230;
  static const double _anchoCelular = 270;

  Widget _columna(_DatosColumnaGrupo c) => _ColumnaGrupoExamen(
        key: Key('columna-grupo-${c.grupo?.id ?? 'sin-grupo'}'),
        datos: c,
        arrastrable: !angosto,
        nombreDe: nombreDe,
        gradoDe: gradoDe,
        puedeMover: puedeMover,
        alSoltar: (ins) => alSoltar(ins, c.grupo),
        alTocarAlumno: alTocarAlumno,
        menu: c.grupo == null ? null : menuDe?.call(c.grupo!),
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, medidas) {
          final caben = !angosto &&
              medidas.maxWidth >=
                  columnas.length * (_anchoMinimo + DimensionesDoyang.espacioMd);
          if (caben) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (var i = 0; i < columnas.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: DimensionesDoyang.espacioMd),
                  Expanded(child: _columna(columnas[i])),
                ],
              ],
            );
          }
          final ancho = angosto ? _anchoCelular : _anchoMinimo + 30;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (var i = 0; i < columnas.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: DimensionesDoyang.espacioMd),
                  SizedBox(width: ancho, child: _columna(columnas[i])),
                ],
              ],
            ),
          );
        },
      );
}

class _ColumnaGrupoExamen extends StatefulWidget {
  final _DatosColumnaGrupo datos;
  final bool arrastrable;
  final String Function(InscripcionExamen) nombreDe;
  final GradoCinta Function(InscripcionExamen) gradoDe;
  final bool Function(InscripcionExamen) puedeMover;
  final ValueChanged<InscripcionExamen> alSoltar;
  final ValueChanged<InscripcionExamen> alTocarAlumno;
  final _MenuGrupo? menu;

  const _ColumnaGrupoExamen({
    super.key,
    required this.datos,
    required this.arrastrable,
    required this.nombreDe,
    required this.gradoDe,
    required this.puedeMover,
    required this.alSoltar,
    required this.alTocarAlumno,
    required this.menu,
  });

  @override
  State<_ColumnaGrupoExamen> createState() => _ColumnaGrupoExamenState();
}

class _ColumnaGrupoExamenState extends State<_ColumnaGrupoExamen> {
  static const _visibles = 4;
  bool _verTodos = false;

  @override
  Widget build(BuildContext context) {
    final datos = widget.datos;
    final alumnos = datos.alumnos;
    final mostrados =
        _verTodos ? alumnos : alumnos.take(_visibles).toList();
    final ocultos = alumnos.length - mostrados.length;
    final menu = widget.menu;

    return DragTarget<InscripcionExamen>(
      onWillAcceptWithDetails: (d) =>
          d.data.grupoExamenIdOpcional != datos.grupo?.id,
      onAcceptWithDetails: (d) => widget.alSoltar(d.data),
      builder: (context, candidatos, _) {
        final encima = candidatos.isNotEmpty;
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: encima ? ColoresDoyang.fondoAzulSuave : const Color(0xFFE9E6DF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: encima ? ColoresDoyang.azulChung : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          datos.titulo,
                          style: TipografiaDoyang.subtituloSeccion(
                            color: ColoresDoyang.tintaCinturonNegro,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          datos.subtitulo,
                          style: TipografiaDoyang.metadato(),
                        ),
                      ],
                    ),
                  ),
                  if (menu != null)
                    PopupMenuButton<String>(
                      key: Key('menu-grupo-${datos.grupo?.id}'),
                      tooltip: 'Opciones de ${datos.titulo}',
                      icon: const Icon(Icons.more_horiz_rounded),
                      onSelected: (v) {
                        switch (v) {
                          case 'renombrar':
                            menu.alRenombrar();
                          case 'horario':
                            menu.alCambiarHorario?.call();
                          case 'elegir':
                            menu.alElegirAlumnos();
                          case 'borrar':
                            menu.alBorrar();
                        }
                      },
                      itemBuilder: (_) => <PopupMenuEntry<String>>[
                        const PopupMenuItem<String>(
                          value: 'renombrar',
                          child: Text('Renombrar'),
                        ),
                        if (menu.alCambiarHorario != null)
                          const PopupMenuItem<String>(
                            value: 'horario',
                            child: Text('Cambiar horario'),
                          ),
                        const PopupMenuItem<String>(
                          value: 'elegir',
                          child: Text('Elegir alumnos'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'borrar',
                          child: Text(
                            'Borrar grupo',
                            style: TextStyle(color: ColoresDoyang.selloHong),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 8),
              for (final ins in mostrados) ...<Widget>[
                _tarjeta(ins),
                const SizedBox(height: 6),
              ],
              if (ocultos > 0 || _verTodos && alumnos.length > _visibles)
                OutlinedButton(
                  key: Key('ver-mas-${datos.grupo?.id ?? 'sin-grupo'}'),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: () => setState(() => _verTodos = !_verTodos),
                  child: Text(_verTodos ? 'Ver menos' : 'Ver $ocultos más'),
                ),
              if (widget.arrastrable) ...<Widget>[
                const SizedBox(height: 6),
                _CajaSoltar(resaltada: encima),
              ] else if (alumnos.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Sin alumnos todavía.',
                    style: TipografiaDoyang.metadato(),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _tarjeta(InscripcionExamen ins) {
    final movible = widget.puedeMover(ins);
    final tarjeta = _TarjetaAlumnoGrupo(
      key: Key('tarjeta-grupo-${ins.id}'),
      numero: ins.numeroOpcional,
      nombre: widget.nombreDe(ins),
      grado: widget.gradoDe(ins),
      falto: ins.falto,
      alTocar: movible ? () => widget.alTocarAlumno(ins) : null,
    );
    if (!widget.arrastrable || !movible) return tarjeta;
    return LayoutBuilder(
      builder: (context, c) => Draggable<InscripcionExamen>(
        data: ins,
        feedback: Transform.rotate(
          angle: -0.035,
          child: Material(
            color: Colors.transparent,
            elevation: 8,
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: c.maxWidth,
              child: _TarjetaAlumnoGrupo(
                numero: ins.numeroOpcional,
                nombre: widget.nombreDe(ins),
                grado: widget.gradoDe(ins),
                falto: ins.falto,
                levantada: true,
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: tarjeta),
        child: tarjeta,
      ),
    );
  }
}

class _CajaSoltar extends StatelessWidget {
  final bool resaltada;

  const _CajaSoltar({required this.resaltada});

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _BordePunteado(
          color: resaltada ? ColoresDoyang.azulChung : const Color(0xFFB8C0CE),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Text(
            'Suelta aquí para mover',
            textAlign: TextAlign.center,
            style: TipografiaDoyang.metadato(),
          ),
        ),
      );
}

class _BordePunteado extends CustomPainter {
  final Color color;

  const _BordePunteado({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final pintura = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final ruta = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(10),
        ),
      );
    for (final metrica in ruta.computeMetrics()) {
      var d = 0.0;
      while (d < metrica.length) {
        canvas.drawPath(metrica.extractPath(d, d + 6), pintura);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BordePunteado old) => old.color != color;
}

class _TarjetaAlumnoGrupo extends StatelessWidget {
  final int? numero;
  final String nombre;
  final GradoCinta grado;
  final bool falto;
  final bool levantada;
  final VoidCallback? alTocar;

  const _TarjetaAlumnoGrupo({
    super.key,
    required this.numero,
    required this.nombre,
    required this.grado,
    required this.falto,
    this.levantada = false,
    this.alTocar,
  });

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: levantada ? ColoresDoyang.azulChung : const Color(0xFFD9DEE8),
            width: levantada ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: alTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: <Widget>[
                  if (numero != null) ...<Widget>[
                    Text(
                      '$numero',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.tintaGrafito,
                        peso: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      falto ? '$nombre · faltó' : nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.celda(
                        color: falto
                            ? ColoresDoyang.tintaGrafito
                            : ColoresDoyang.tintaPrincipal,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  MuestraCinta(grado: grado),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Hoja "Mover a" con la lista de grupos (bloque, hora y cuántos tiene).
class _HojaMoverA extends StatefulWidget {
  final String nombre;
  final String? actualId;
  final List<({GrupoExamen grupo, String detalle})> opciones;

  const _HojaMoverA({
    required this.nombre,
    required this.actualId,
    required this.opciones,
  });

  @override
  State<_HojaMoverA> createState() => _HojaMoverAState();
}

class _HojaMoverAState extends State<_HojaMoverA> {
  String? _elegido;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('Mover a', style: TipografiaDoyang.tituloSeccion()),
            Text(widget.nombre, style: TipografiaDoyang.metadato()),
            const SizedBox(height: 10),
            if (widget.opciones.isEmpty)
              Text(
                'Todavía no hay grupos. Crea uno con "Nuevo grupo".',
                style: TipografiaDoyang.celda(),
              ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: <Widget>[
                    for (final o in widget.opciones)
                      () {
                        final marcado =
                            (_elegido ?? widget.actualId) == o.grupo.id;
                        return ListTile(
                          key: Key('mover-a-${o.grupo.id}'),
                          contentPadding: EdgeInsets.zero,
                          selected: marcado,
                          leading: Icon(
                            marcado
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: marcado
                                ? ColoresDoyang.tintaCinturonNegro
                                : ColoresDoyang.tintaGrafito,
                          ),
                          title: Text(
                            o.grupo.id == widget.actualId
                                ? '${o.grupo.nombre} (aquí está)'
                                : o.grupo.nombre,
                          ),
                          subtitle: Text(o.detalle),
                          onTap: () => setState(() => _elegido = o.grupo.id),
                        );
                      }(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const Key('mover-a-confirmar'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: ColoresDoyang.tintaCinturonNegro,
                    ),
                    onPressed: _elegido == null || _elegido == widget.actualId
                        ? null
                        : () => Navigator.of(context).pop(
                              widget.opciones
                                  .firstWhere((o) => o.grupo.id == _elegido)
                                  .grupo,
                            ),
                    child: const Text('Mover'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 18 · "Ajustes del examen": fecha, sinodal, mínima, rubros, usar grupos como
/// bloques y fijar números. Ventana en PC, hoja abajo en celular.
class _AjustesExamen extends StatefulWidget {
  final ControladorDoyang ctrl;
  final MotorDoyang motor;
  final ConvocatoriaExamen convocatoria;
  final List<InscripcionExamen> inscritos;
  final List<InscripcionExamen> sinBloque;
  final VoidCallback alActivarGruposComoBloques;
  final Future<void> Function(BuildContext context) alAgregarBloque;

  const _AjustesExamen({
    required this.ctrl,
    required this.motor,
    required this.convocatoria,
    required this.inscritos,
    required this.sinBloque,
    required this.alActivarGruposComoBloques,
    required this.alAgregarBloque,
  });

  @override
  State<_AjustesExamen> createState() => _AjustesExamenState();
}

class _AjustesExamenState extends State<_AjustesExamen> {
  late ConvocatoriaExamen _conv = widget.convocatoria;
  late final _titulo = TextEditingController(text: _conv.titulo);
  late final _fecha = TextEditingController(text: diaParaEscribir(_conv.fechaIso));
  late final _sinodal = TextEditingController(text: _conv.sinodal);
  late final _minima =
      TextEditingController(text: _conv.calificacionMinima.toStringAsFixed(1));
  late bool _gruposComoBloques = _conv.gruposComoBloques;
  late bool _fijar = _conv.numerosFijos;
  String? _error;

  bool get _hayFirmado => _conv.bloques.any((b) => b.firmado);

  @override
  void dispose() {
    _titulo.dispose();
    _fecha.dispose();
    _sinodal.dispose();
    _minima.dispose();
    super.dispose();
  }

  ConvocatoriaExamen _actual() =>
      widget.motor.convocatoriasExamen
          .where((c) => c.id == _conv.id)
          .firstOrNull ??
      _conv;

  Future<void> _cambiarRubros() async {
    final conNotas = <SeccionExamen>{
      for (final ins in widget.inscritos)
        if (ins.evaluacionOpcional case final ev?) ...ev.calificaciones.keys,
    };
    final res = await mostrarDialogoRubrosExamen(
      context,
      tituloExamen: _conv.titulo,
      rubrosIniciales: _conv.rubrosActivos,
      minimaInicial: double.tryParse(_minima.text.replaceAll(',', '.')) ??
          _conv.calificacionMinima,
      rubrosConCalificaciones: conNotas,
    );
    if (res == null) return;
    widget.ctrl.actualizarRubrosExamen(
      convocatoriaId: _conv.id,
      rubrosActivos: res.rubrosActivos,
      calificacionMinima: res.minima,
    );
    setState(() {
      _conv = _actual();
      _minima.text = _conv.calificacionMinima.toStringAsFixed(1);
    });
  }

  Future<void> _alternarFijar(bool valor) async {
    if (!valor || _conv.numerosFijos) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Fijar los números'),
        content: const Text(
          'Hazlo justo antes de imprimir las pegatinas. Después nadie cambia de '
          'número ni de bloque; solo podrás sumar alumnos nuevos al final.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Todavía no'),
          ),
          FilledButton(
            key: const Key('examen-confirmar-fijar'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Fijar números'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) setState(() => _fijar = true);
  }

  void _guardar() {
    setState(() => _error = null);
    final ctrl = widget.ctrl;
    if (!_hayFirmado) {
      final minima = double.tryParse(_minima.text.trim().replaceAll(',', '.'));
      if (minima == null || !(minima >= 0 && minima <= 10)) {
        setState(() => _error = 'Escribe la mínima de 0 a 10, por ejemplo 7.5.');
        return;
      }
      final cambiaronDatos = _titulo.text.trim() != _conv.titulo ||
          _sinodal.text.trim() != _conv.sinodal ||
          _fecha.text.trim() != diaParaEscribir(_conv.fechaIso);
      if (cambiaronDatos) {
        final error = ctrl.cambiarDatosExamen(
          convocatoriaId: _conv.id,
          titulo: _titulo.text,
          fechaIso: _fecha.text,
          sinodal: _sinodal.text,
        );
        if (error != null) {
          setState(() => _error = error);
          return;
        }
      }
      if (minima != _conv.calificacionMinima) {
        ctrl.organizarBloquesExamen(
          convocatoriaId: _conv.id,
          bloques: _actual().bloques,
          calificacionMinima: minima,
        );
      }
    }
    if (_gruposComoBloques != _conv.gruposComoBloques) {
      ctrl.cambiarGruposComoBloques(
        convocatoriaId: _conv.id,
        activo: _gruposComoBloques,
      );
      if (_gruposComoBloques) widget.alActivarGruposComoBloques();
    }
    if (_fijar && !_conv.numerosFijos) {
      ctrl.fijarNumerosExamen(_conv.id);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final puedeFijar = widget.inscritos.isNotEmpty && widget.sinBloque.isEmpty;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('Ajustes del examen', style: TipografiaDoyang.tituloSeccion()),
            if (_hayFirmado) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                'Ya hay un bloque firmado: la fecha, el sinodal y la mínima ya no cambian.',
                style: TipografiaDoyang.metadato(color: ColoresDoyang.ambarTatami),
              ),
            ],
            const SizedBox(height: DimensionesDoyang.espacioMd),
            TextField(
              key: const Key('examen-datos-titulo'),
              controller: _titulo,
              enabled: !_hayFirmado,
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
              enabled: !_hayFirmado,
              decoration: const InputDecoration(labelText: 'Sinodal'),
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            TextField(
              key: const Key('examen-minima-campo'),
              controller: _minima,
              enabled: !_hayFirmado,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Mínima para aprobar (0 a 10)',
              ),
            ),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Rubros que se califican'),
              subtitle: Text(
                '${_conv.rubrosActivos.length} de ${SeccionExamen.values.length}: '
                '${_conv.rubrosActivos.map((r) => r.descripcion).join(', ')}',
              ),
              trailing: OutlinedButton(
                key: const Key('examen-rubros-btn'),
                onPressed: _hayFirmado ? null : _cambiarRubros,
                child: const Text('Cambiar'),
              ),
            ),
            SwitchListTile(
              key: const Key('examen-switch-grupos-bloques'),
              contentPadding: EdgeInsets.zero,
              value: _gruposComoBloques,
              onChanged: _conv.gruposExamen.isEmpty
                  ? null
                  : (v) => setState(() => _gruposComoBloques = v),
              title: const Text('Usar grupos como bloques'),
              subtitle: const Text(
                'El grupo 1 es el bloque 1, el 2 el bloque 2… Al mover a un '
                'alumno de grupo también cambia de bloque.',
              ),
            ),
            SwitchListTile(
              key: const Key('examen-fijar-numeros'),
              contentPadding: EdgeInsets.zero,
              value: _fijar,
              onChanged: _conv.numerosFijos || !puedeFijar ? null : _alternarFijar,
              title: const Text('Fijar números'),
              subtitle: Text(
                _conv.numerosFijos
                    ? 'Los números ya no cambian.'
                    : puedeFijar
                        ? 'Hazlo justo antes de imprimir las pegatinas.'
                        : 'Primero acomoda a todos en un bloque.',
              ),
            ),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('examen-agregar-bloque'),
                onPressed: _conv.bloques.length >= 9
                    ? null
                    : () async {
                        await widget.alAgregarBloque(context);
                        if (mounted) setState(() => _conv = _actual());
                      },
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  'Agregar bloque con horario (${_conv.bloques.length} de 9)',
                ),
              ),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: DimensionesDoyang.espacioSm),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TipografiaDoyang.celda(color: ColoresDoyang.selloHong),
                ),
              ),
            ],
            const SizedBox(height: DimensionesDoyang.espacioMd),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    key: const Key('examen-ajustes-cancelar'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const Key('examen-datos-guardar'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: ColoresDoyang.tintaCinturonNegro,
                    ),
                    onPressed: _guardar,
                    child: const Text('Guardar ajustes'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
