import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../estado/controlador_sinodal.dart';
import '../theme/tema_doyang.dart';
import '../widgets/calificar_por_fila.dart';
import '../widgets/dialogos_examen.dart';
import '../widgets/grupos_y_horarios_doyang.dart';
import '../widgets/pase_lista_tatami.dart';
import '../widgets/reconocimientos_examen_doyang.dart';
import 'vista_recepcion_windows.dart';

/// Vista 3 · App Móvil Android — Instructor / Sabonim en Tatami (`docs/diseno.md` §6.4).
///
/// Rediseñada para operación con una sola mano de pie en el tatami (`360 dp`):
/// - **Modo 1 · Pase de lista rápido:** progreso de grupo en tiempo real,
///   filtro por horario, filas minimalistas con `BeltWidget(minimalista: true)`,
///   alertas médicas autorizadas y objetivos táctiles `>= 48 dp`.
/// - **Modo 2 · Día del examen:** calificación por fila (5 alumnos a la vez)
///   de las 5 secciones de la hoja, deslizando con el dedo para cambiar de
///   fila, sin exponer información financiera de la academia (`D-10`).
class VistaInstructorAndroid extends ConsumerStatefulWidget {
  /// Solo la evaluación del examen, sin menú ni pase de lista: la usa Sinodal
  /// para "Evaluar en este aparato".
  final bool soloEvaluacion;

  const VistaInstructorAndroid({super.key, this.soloEvaluacion = false});

  @override
  ConsumerState<VistaInstructorAndroid> createState() =>
      _VistaInstructorAndroidState();
}

class _VistaInstructorAndroidState
    extends ConsumerState<VistaInstructorAndroid> {
  int _submodoIndex = 0; // 0 = Pase de lista, 1 = Evaluar examen
  int _seccionTatami = 0; // 0=Tatami, 4=Torneos, 7=Grupos (solo consulta del instructor)
  int _bloqueExamen = 1;
  String? _examenElegidoId;

  Widget _envolverConMenuTatami(Widget cuerpoTatami) {
    const destinos = <(int, String, IconData)>[
      (0, 'Tatami · Lista y Eval.', Icons.sports_martial_arts_outlined),
      (4, 'Torneos CUPA', Icons.emoji_events_outlined),
      (7, 'Grupos y Horarios', Icons.schedule_outlined),
    ];

    final contenido = _seccionTatami == 0
        ? cuerpoTatami
        : _seccionTatami == 7
            ? Consumer(
                builder: (context, ref, _) {
                  final est = ref.watch(controladorDoyangProvider);
                  final ctrl = ref.read(controladorDoyangProvider.notifier);
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: SeccionGruposDoyang(
                      estado: est,
                      ctrl: ctrl,
                      soloLectura: est.rolDeSesion == RolUsuario.instructor,
                    ),
                  );
                },
              )
            : VistaRecepcionWindows(
                seccionForzadaOpcional: _seccionTatami,
                ocultarBarraLateral: true,
              );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: <Widget>[
                    for (final d in destinos)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(d.$2),
                          selected: _seccionTatami == d.$1,
                          onSelected: (_) => setState(() => _seccionTatami = d.$1),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(child: contenido),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              width: DimensionesDoyang.anchoSidebarExpandido,
              color: ColoresDoyang.tintaCinturonNegro,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: ListView(
                children: <Widget>[
                  for (final d in destinos)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Material(
                        color: ColoresDoyang.transparente,
                        child: InkWell(
                          key: Key('nav-tatami-${d.$1}'),
                          onTap: () => setState(() => _seccionTatami = d.$1),
                          borderRadius: const BorderRadius.all(Radius.circular(10)),
                          child: Container(
                            constraints: const BoxConstraints(
                              minHeight: DimensionesDoyang.objetivoTactilMinimo,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _seccionTatami == d.$1
                                  ? Theme.of(context).colorScheme.primary
                                  : ColoresDoyang.transparente,
                              borderRadius: const BorderRadius.all(Radius.circular(10)),
                            ),
                            child: Row(
                              children: <Widget>[
                                Icon(
                                  d.$3,
                                  color: ColoresDoyang.papelDobok,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    d.$2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TipografiaDoyang.celda(
                                      color: ColoresDoyang.papelDobok,
                                      peso: _seccionTatami == d.$1
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: contenido),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    final primario = Theme.of(context).colorScheme.primary;
    final todosActivos = estado.motor.alumnosActivos;
    final fechaHoyIso = hoyIso();
    final presentesHoyIds = estado.motor.asistencias
        .where((a) => a.fechaDiaIso == fechaHoyIso)
        .map((a) => a.alumnoId)
        .toSet();
    final progresoGrupo = todosActivos.isEmpty
        ? 0.0
        : (presentesHoyIds.length / todosActivos.length).clamp(0.0, 1.0);

    if (widget.soloEvaluacion) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: _construirModoEvaluacionExamen(estado, ctrl),
      );
    }

    return _envolverConMenuTatami(
      SingleChildScrollView(
        padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Cabecera táctica de tatami + conmutador de modo (>= 48 dp)
          Container(
            decoration: BoxDecoration(
              color: ColoresDoyang.superficieTatami,
              borderRadius: const BorderRadius.all(
                Radius.circular(DimensionesDoyang.radioContenedor),
              ),
              border: Border.all(color: ColoresDoyang.bordePiedra),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    Text(
                      'PASE DE LISTA EN TATAMI · ${fechaLegible(fechaHoyIso)}',
                      style: TipografiaDoyang.tituloSeccion(),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: const BoxDecoration(
                        color: ColoresDoyang.fondoJadeSuave,
                        borderRadius: BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioPastilla),
                        ),
                      ),
                      child: Text(
                        'Presentes hoy: ${presentesHoyIds.length}/${todosActivos.length}',
                        style: TipografiaDoyang.metadato(
                          color: ColoresDoyang.jadeAprobado,
                          peso: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: const BorderRadius.all(Radius.circular(6)),
                  child: LinearProgressIndicator(
                    value: progresoGrupo,
                    minHeight: 7,
                    backgroundColor: ColoresDoyang.esqueletoCarga,
                    color: ColoresDoyang.jadeAprobado,
                  ),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      _submodoIndex == 0
                          ? FilledButton.icon(
                              style: EstilosBotonDoyang.pastillaSeleccion(
                                activo: true,
                                primario: primario,
                              ),
                              onPressed: () =>
                                  setState(() => _submodoIndex = 0),
                              icon: const Icon(
                                Icons.qr_code_scanner_rounded,
                                size: 18,
                              ),
                              label: const Text('Asistencia'),
                            )
                          : OutlinedButton.icon(
                              style: EstilosBotonDoyang.pastillaSeleccion(
                                activo: false,
                                primario: primario,
                              ),
                              onPressed: () =>
                                  setState(() => _submodoIndex = 0),
                              icon: const Icon(
                                Icons.qr_code_scanner_rounded,
                                size: 18,
                              ),
                              label: const Text('Asistencia'),
                            ),
                      const SizedBox(width: 8),
                      _submodoIndex == 1
                          ? FilledButton.icon(
                              key: const Key('btn-modo-evaluar-tatami'),
                              style: EstilosBotonDoyang.pastillaSeleccion(
                                activo: true,
                                primario: primario,
                              ),
                              onPressed: () =>
                                  setState(() => _submodoIndex = 1),
                              icon: const Icon(
                                Icons.fact_check_rounded,
                                size: 18,
                              ),
                              label: const Text('Evaluar examen'),
                            )
                          : OutlinedButton.icon(
                              key: const Key('btn-modo-evaluar-tatami'),
                              style: EstilosBotonDoyang.pastillaSeleccion(
                                activo: false,
                                primario: primario,
                              ),
                              onPressed: () =>
                                  setState(() => _submodoIndex = 1),
                              icon: const Icon(
                                Icons.fact_check_outlined,
                                size: 18,
                              ),
                              label: const Text('Evaluar examen'),
                            ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        key: const Key('btn-abrir-sinodal-tatami'),
                        style: EstilosBotonDoyang.pastillaSeleccion(
                          activo: false,
                          primario: primario,
                        ),
                        onPressed: () => ref
                            .read(controladorSinodalProvider.notifier)
                            .abrir(),
                        icon: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 18,
                        ),
                        label: const Text('Sinodal'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_submodoIndex == 0)
            PaseDeListaTatami(
              estado: estado,
              ctrl: ctrl,
              instructorFiltroId: estado.rolActivo == RolUsuario.instructor
                  ? estado.usuarioIdActual
                  : null,
            )
          else
            _construirModoEvaluacionExamen(estado, ctrl),
        ],
      ),
      ),
    );
  }

  Widget _construirModoEvaluacionExamen(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    final convocatorias = estado.motor.convocatoriasExamen;
    if (convocatorias.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: ColoresDoyang.superficieTatami,
          borderRadius: const BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioContenedor),
          ),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: Text(
          'No hay convocatorias de examen abiertas en este momento.',
          style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
        ),
      );
    }

    final vigente = estado.motor.examenVigente(hoyIso())!;
    // Solo se ofrece elegir si hay más de un examen ese mismo día.
    final delMismoDia =
        convocatorias.where((c) => c.fechaIso == vigente.fechaIso).toList();
    final elegido =
        delMismoDia.where((c) => c.id == _examenElegidoId).firstOrNull;
    final convocatoria = elegido ?? vigente;
    final inscripciones = estado.motor.inscripcionesExamen
        .where(
          (i) =>
              i.convocatoriaId == convocatoria.id &&
              !estado.motor.obtenerAlumnoPorId(i.alumnoId).bloqueadoArco,
        )
        .toList();
    final bloques = convocatoria.bloques;
    final bloqueElegido = bloques.any((b) => b.numero == _bloqueExamen)
        ? _bloqueExamen
        : (bloques.isEmpty ? 1 : bloques.first.numero);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
        ),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (delMismoDia.length > 1) ...<Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final c in delMismoDia)
                  ChoiceChip(
                    key: Key('chip-examen-instructor-${c.id}'),
                    label: Text(c.titulo),
                    selected: c.id == convocatoria.id,
                    onSelected: (_) => setState(() {
                      _examenElegidoId = c.id;
                      _bloqueExamen = 1;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Text(
            convocatoria.titulo,
            style: TipografiaDoyang.subtituloSeccion(),
          ),
          Text(
            'Sinodal: ${convocatoria.sinodal} · Fecha: ${fechaLegible(convocatoria.fechaIso)}',
            style: TipografiaDoyang.metadato(),
          ),
          const SizedBox(height: 12),
          if (inscripciones.isEmpty)
            Text(
              'Aún no hay aspirantes inscritos en esta convocatoria desde Recepción.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            )
          else if (bloques.isEmpty)
            Text(
              'Este examen todavía no tiene bloques. Organízalos en la computadora de recepción.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            )
          else ...<Widget>[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final b in bloques)
                  ChoiceChip(
                    label: Text(
                      'Bloque ${b.numero} · ${b.horaInicio} a ${b.horaFin}'
                      '${b.firmado ? ' · firmado' : ''}',
                    ),
                    selected: b.numero == bloqueElegido,
                    onSelected: (_) => setState(() => _bloqueExamen = b.numero),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (context) {
                final bloqueDatos = convocatoria.bloque(bloqueElegido);
                final puedeReabrir =
                    estado.rolDeSesion == RolUsuario.dueno ||
                    estado.rolDeSesion == RolUsuario.recepcion ||
                    estado.rolDeSesion == null;
                if (bloqueDatos != null && bloqueDatos.firmado) {
                  final firmaB64 = bloqueDatos.firmaPngBase64Opcional;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      key: Key('aviso-bloque-firmado-$bloqueElegido'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: ColoresDoyang.fondoJadeSuave,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: ColoresDoyang.jadeAprobado),
                      ),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                'Firmado por ${bloqueDatos.firmadoPorOpcional ?? convocatoria.sinodal}',
                                style: TipografiaDoyang.celda(
                                  color: ColoresDoyang.jadeAprobado,
                                  peso: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Las calificaciones están cerradas.',
                                style: TipografiaDoyang.metadato(
                                  color: ColoresDoyang.jadeAprobado,
                                ),
                              ),
                            ],
                          ),
                          if (firmaB64 != null && firmaB64.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: ColoresDoyang.bordePiedra,
                                ),
                              ),
                              child: Image.memory(
                                base64Decode(firmaB64),
                                width: 76,
                                height: 28,
                                fit: BoxFit.contain,
                              ),
                            ),
                          if (puedeReabrir)
                            OutlinedButton.icon(
                              key: Key('tatami-reabrir-bloque-$bloqueElegido'),
                              onPressed: () => _confirmarReabrirBloque(
                                ctrl,
                                convocatoria,
                                bloqueElegido,
                              ),
                              icon: const Icon(
                                Icons.lock_open_rounded,
                                size: 16,
                              ),
                              label: const Text('Reabrir bloque'),
                            ),
                        ],
                      ),
                    ),
                  );
                }
                if (bloqueDatos != null && bloqueDatos.reabierto) {
                  final cambios = _contarCambiosSinFirmar(
                    bloqueDatos,
                    inscripciones,
                    convocatoria.rubrosActivos,
                  );
                  final faltantes = faltantesParaFirmar(
                    inscripciones,
                    bloqueElegido,
                    rubrosActivos: convocatoria.rubrosActivos,
                  );
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      key: Key('aviso-bloque-reabierto-$bloqueElegido'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: ColoresDoyang.fondoAmbarSuave,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: ColoresDoyang.ambarTatami),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                'Bloque reabierto · $cambios ${cambios == 1 ? 'cambio' : 'cambios'} sin firmar',
                                style: TipografiaDoyang.celda(
                                  color: ColoresDoyang.ambarTatami,
                                  peso: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Firma otra vez para cerrar el bloque con los cambios.',
                                style: TipografiaDoyang.metadato(
                                  color: ColoresDoyang.ambarTatami,
                                ),
                              ),
                            ],
                          ),
                          if (puedeReabrir)
                            OutlinedButton(
                              key: Key('tatami-descartar-bloque-$bloqueElegido'),
                              onPressed: () => ctrl.descartarCambiosBloque(
                                convocatoriaId: convocatoria.id,
                                bloque: bloqueElegido,
                              ),
                              child: const Text('Descartar cambios'),
                            ),
                          FilledButton(
                            key: Key('tatami-refirmar-bloque-$bloqueElegido'),
                            onPressed: () => _confirmarFirma(
                              estado,
                              ctrl,
                              convocatoria,
                              bloqueElegido,
                              faltantes,
                            ),
                            child: const Text('Firmar de nuevo'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
            SizedBox(
              height: 560,
              child: CalificarPorFila(
                key: ValueKey<String>('${convocatoria.id}-$bloqueElegido'),
                convocatoria: convocatoria,
                bloque: bloqueElegido,
                inscripciones: inscripciones,
                academiaNombre: estado.motor.academia.nombre,
                academiaLogoBase64: estado.motor.academia.logoBase64Opcional,
                datosDe: (insc) => (
                  nombre: estado.motor.obtenerAlumnoPorId(insc.alumnoId).nombreCompleto,
                  grado: estado.motor.obtenerGradoPorId(insc.gradoActualId),
                ),
                alCalificar: (insc, seccion, valor) => ctrl.calificarSeccionExamen(
                  inscripcionExamenId: insc.id,
                  seccion: seccion,
                  calificacion: valor,
                ),
                alComentar: (insc, seccion) =>
                    _pedirComentario(estado, ctrl, insc, seccion),
                alGuardarComentario: (insc, seccion, comentario) =>
                    ctrl.comentarExamen(
                      inscripcionExamenId: insc.id,
                      observaciones: comentario,
                      seccion: seccion,
                    ),
                alReordenar: (idsEnOrden) => ctrl.asignarBloqueExamen(
                  convocatoriaId: convocatoria.id,
                  bloque: bloqueElegido,
                  inscripcionIdsEnOrden: idsEnOrden,
                ),
                alMarcarDestacado: (inscId) => ctrl.marcarDestacadoBloque(
                  convocatoriaId: convocatoria.id,
                  bloque: bloqueElegido,
                  inscripcionId: inscId,
                ),
                alGuardarComentarioGeneral: (texto) =>
                    ctrl.guardarComentarioGeneralBloque(
                  convocatoriaId: convocatoria.id,
                  bloque: bloqueElegido,
                  comentario: texto,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (context) {
                final bloque = convocatoria.bloque(bloqueElegido);
                if (bloque == null || bloque.firmado) {
                  return const SizedBox.shrink();
                }
                final faltantes = faltantesParaFirmar(
                  inscripciones,
                  bloqueElegido,
                  rubrosActivos: convocatoria.rubrosActivos,
                );
                return BotonFirmarBloque(
                  bloque: bloqueElegido,
                  faltantes: faltantes.length,
                  presentes: inscripciones
                      .where((i) => i.bloqueOpcional == bloqueElegido && !i.falto)
                      .length,
                  alFirmar: () => _confirmarFirma(
                    estado,
                    ctrl,
                    convocatoria,
                    bloqueElegido,
                    faltantes,
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pedirComentario(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    InscripcionExamen insc,
    SeccionExamen seccion,
  ) async {
    final texto = await pedirComentarioExamen(
      context,
      insc: insc,
      nombreAlumno: estado.motor.obtenerAlumnoPorId(insc.alumnoId).nombreCompleto,
      seccion: seccion,
    );
    if (texto == null) return;
    ctrl.comentarExamen(
      inscripcionExamenId: insc.id,
      observaciones: texto,
      seccion: seccion,
    );
  }

  int _contarCambiosSinFirmar(
    BloqueExamen bloque,
    List<InscripcionExamen> inscripciones,
    List<SeccionExamen> rubrosActivos,
  ) {
    final respaldo = bloque.respaldoAntesReabrirOpcional;
    if (respaldo == null) return 0;
    final rawEvals = respaldo['evaluaciones'];
    final evals = rawEvals is Map
        ? Map<String, dynamic>.from(rawEvals)
        : const <String, dynamic>{};
    var cambios = 0;
    for (final ins in inscripciones) {
      if (ins.bloqueOpcional != bloque.numero) continue;
      final actual = ins.evaluacionOpcional?.calificaciones;
      final prevRaw = evals[ins.id];
      final prev = prevRaw is Map
          ? EvaluacionExamen.fromJson(Map<String, dynamic>.from(prevRaw))
              .calificaciones
          : const <SeccionExamen, double>{};
      for (final s in rubrosActivos) {
        if ((actual?[s]) != prev[s]) cambios++;
      }
    }
    if (bloque.destacadoInscripcionIdOpcional !=
        respaldo['destacadoInscripcionIdOpcional']) {
      cambios++;
    }
    if ((bloque.comentarioGeneralOpcional ?? '') !=
        (respaldo['comentarioGeneralOpcional'] as String? ?? '')) {
      cambios++;
    }
    return cambios;
  }

  Future<void> _confirmarReabrirBloque(
    ControladorDoyang ctrl,
    ConvocatoriaExamen convocatoria,
    int bloque,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Reabrir el bloque $bloque?'),
        content: const Text(
          'Podrás cambiar las calificaciones de los alumnos de este bloque. '
          'Los resultados no cuentan hasta que lo firmes otra vez.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: Key('confirmar-reabrir-bloque-$bloque'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reabrir bloque'),
          ),
        ],
      ),
    );
    if (ok == true) {
      ctrl.reabrirBloqueExamen(
        convocatoriaId: convocatoria.id,
        bloque: bloque,
      );
    }
  }

  Future<void> _confirmarFirma(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    ConvocatoriaExamen convocatoria,
    int bloque,
    List<FaltanteDeFirma> faltantes,
  ) async {
    final delBloque = estado.motor.inscripcionesExamen
        .where((i) => i.convocatoriaId == convocatoria.id && i.bloqueOpcional == bloque)
        .toList();
    final calificados = delBloque
        .where(
          (i) =>
              i.evaluacionOpcional?.tieneResultadoPara(
                convocatoria.rubrosActivos,
              ) ??
              false,
        )
        .length;
    final aprueban = delBloque
        .where(
          (i) =>
              i.evaluacionOpcional?.aprobadoPara(
                convocatoria.rubrosActivos,
              ) ??
              false,
        )
        .length;
    final destId = convocatoria.bloque(bloque)?.destacadoInscripcionIdOpcional;
    final destInsc = destId == null
        ? null
        : delBloque.where((i) => i.id == destId).firstOrNull;
    final destNombre = destInsc == null
        ? null
        : estado.motor.obtenerAlumnoPorId(destInsc.alumnoId).nombreCompleto;
    final instructores = estado.motor.personalAcademia
        .where((p) => p.activo)
        .map((p) => p.nombre)
        .toList();

    final res = await confirmarFirmaBloqueConTrazo(
      context,
      bloque: bloque,
      firmante: convocatoria.sinodal,
      puedeCambiarFirmante: true,
      faltantes: faltantes,
      nombreDe: (id) => estado.motor.obtenerAlumnoPorId(id).nombreCompleto,
      calificados: calificados,
      aprueban: aprueban,
      destacadoNombre: destNombre,
      sinodalesOpciones: <String>[convocatoria.sinodal, ...instructores],
    );
    if (res == null) return;
    final resultado = ctrl.firmarBloqueExamen(
      convocatoriaId: convocatoria.id,
      bloque: bloque,
      firmadoPor: res.firmante,
      firmaPngBase64Opcional: res.firmaPngBase64,
    );
    if (resultado == null || !mounted) return;
    final convActualizada = ref
        .read(controladorDoyangProvider)
        .motor
        .convocatoriasExamen
        .where((c) => c.id == convocatoria.id)
        .firstOrNull;
    if (convActualizada != null &&
        convActualizada.bloques.isNotEmpty &&
        convActualizada.bloques.every((b) => b.firmado)) {
      final motorActual = ref.read(controladorDoyangProvider).motor;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => PantallaReconocimientosExamen(
            academia: motorActual.academia,
            convocatoria: convActualizada,
            inscripciones: motorActual.inscripcionesExamen
                .where((i) => i.convocatoriaId == convActualizada.id)
                .toList(),
            alumnoDe: motorActual.obtenerAlumnoPorId,
            gradoDe: motorActual.obtenerGradoPorId,
            resumen: motorActual.resumenDeExamen(convActualizada.id),
          ),
        ),
      );
    }
  }
}

