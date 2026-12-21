import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../estado/controlador_sinodal.dart';
import '../theme/tema_doyang.dart';
import '../widgets/calificar_por_fila.dart';
import '../widgets/dialogos_examen.dart';
import '../widgets/grupos_y_horarios_doyang.dart';
import '../widgets/historial_examenes_doyang.dart';
import '../widgets/pase_lista_tatami.dart';
import '../widgets/reconocimientos_examen_doyang.dart';
import 'secciones_doyang.dart';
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

  /// Examen y bloque con los que abre la pantalla completa.
  final String? examenInicialId;
  final int bloqueInicial;

  const VistaInstructorAndroid({
    super.key,
    this.soloEvaluacion = false,
    this.examenInicialId,
    this.bloqueInicial = 1,
  });

  @override
  ConsumerState<VistaInstructorAndroid> createState() =>
      _VistaInstructorAndroidState();
}

class _VistaInstructorAndroidState
    extends ConsumerState<VistaInstructorAndroid> {
  /// Tatami › Exámenes: 0 = Evaluar, 1 = Historial, 2 = Crear y organizar.
  int _vistaExamen = 0;
  int _seccionTatami = 0; // 0=Asistencia, 2=Exámenes, 4=Torneos, 7=Grupos (solo consulta del instructor)
  late int _bloqueExamen = widget.bloqueInicial;
  late String? _examenElegidoId = widget.examenInicialId;
  final _llaveCalificar = GlobalKey<CalificarPorFilaState>();

  Widget _envolverConMenuTatami(Widget cuerpoTatami) {
    const destinos = <(int, String, IconData)>[
      (0, 'Asistencia', Icons.sports_martial_arts_outlined),
      (2, 'Exámenes', Icons.fact_check_outlined),
      (4, 'Torneos CUPA', Icons.emoji_events_outlined),
      (7, 'Grupos y Horarios', Icons.schedule_outlined),
    ];

    final contenido = _seccionTatami == 0
        ? cuerpoTatami
        : _seccionTatami == 2
            ? _construirSeccionExamenes()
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
                          key: Key('nav-tatami-${d.$1}'),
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
      return _construirModoEvaluacionExamen(estado, ctrl);
    }

    // Desde Inicio se pide abrir directo en "Crear y organizar".
    if (estado.abrirOrganizarExamen) {
      _seccionTatami = 2;
      _vistaExamen = 2;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ctrl.organizarExamenAbierto();
      });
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
              ],
            ),
          ),
          const SizedBox(height: 12),
          PaseDeListaTatami(
            estado: estado,
            ctrl: ctrl,
            instructorFiltroId: estado.rolActivo == RolUsuario.instructor
                ? estado.usuarioIdActual
                : null,
          ),
        ],
      ),
      ),
    );
  }

  /// Tatami › Exámenes: evaluar, crear y organizar (dueño y recepción), abrir
  /// Sinodal y ver el historial. Desde el 20 dic nada queda en Recepción.
  Widget _construirSeccionExamenes() {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    Widget chip(int i, String texto, IconData icono, Key llave) => ChoiceChip(
          key: llave,
          avatar: Icon(
            icono,
            size: 18,
            color: ColoresDoyang.tintaCinturonNegro,
          ),
          showCheckmark: false,
          label: Text(texto),
          selected: _vistaExamen == i,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          onSelected: (_) => setState(() => _vistaExamen = i),
        );
    final vista = _vistaExamen == 2 && !estado.puedeOrganizarExamenes
        ? 0
        : _vistaExamen;
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // En un solo renglón: la hoja necesita el alto, sobre todo en celular.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
            spacing: 8,
            children: <Widget>[
              chip(0, 'Evaluar examen', Icons.fact_check_outlined,
                  const Key('btn-modo-evaluar-tatami')),
              if (estado.puedeOrganizarExamenes)
                chip(2, 'Crear y organizar', Icons.edit_calendar_outlined,
                    const Key('btn-organizar-examen-tatami')),
              chip(1, 'Historial', Icons.history_rounded,
                  const Key('btn-historial-examenes-tatami')),
              OutlinedButton.icon(
                key: const Key('btn-abrir-sinodal-tatami'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () =>
                    ref.read(controladorSinodalProvider.notifier).abrir(),
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                label: const Text('Sinodal'),
              ),
            ],
          ),
          ),
          Expanded(
            child: switch (vista) {
              1 => SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: HistorialExamenesDoyang(motor: estado.motor),
                ),
              2 => const VistaRecepcionWindows(
                  seccionForzadaOpcional: seccionExamenes,
                  ocultarBarraLateral: true,
                ),
              _ => _construirModoEvaluacionExamen(estado, ctrl),
            },
          ),
        ],
    );
  }

  /// La hoja sola, sin menús, para la mesa del sinodal.
  void _abrirPantallaCompleta(ConvocatoriaExamen examen, int bloque) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: ColoresDoyang.papelDobok,
          appBar: AppBar(title: Text(examen.titulo), toolbarHeight: 48),
          body: SafeArea(
            child: VistaInstructorAndroid(
              soloEvaluacion: true,
              examenInicialId: examen.id,
              bloqueInicial: bloque,
            ),
          ),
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
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: ColoresDoyang.superficieTatami,
          borderRadius: const BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioContenedor),
          ),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: Text(
          estado.puedeOrganizarExamenes
              ? 'Todavía no hay exámenes. Créalo en "Crear y organizar".'
              : 'No hay exámenes en este momento.',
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

    final hayHoja = inscripciones.isNotEmpty && bloques.isNotEmpty;
    final encabezado = Column(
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
          // En pantalla completa el nombre ya va en la barra de arriba.
          if (widget.examenInicialId == null) ...<Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      convocatoria.titulo,
                      style: TipografiaDoyang.subtituloSeccion(),
                    ),
                    Text(
                      'Sinodal: ${convocatoria.sinodal} · Fecha: ${fechaLegible(convocatoria.fechaIso)}',
                      style: TipografiaDoyang.metadato(),
                    ),
                  ],
                ),
              ),
              if (hayHoja && !widget.soloEvaluacion)
                if (MediaQuery.sizeOf(context).width < 600)
                  IconButton(
                    key: const Key('examen-pantalla-completa'),
                    tooltip: 'Pantalla completa',
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () =>
                        _abrirPantallaCompleta(convocatoria, bloqueElegido),
                    icon: const Icon(Icons.fullscreen_rounded),
                  )
                else
                  OutlinedButton.icon(
                    key: const Key('examen-pantalla-completa'),
                    onPressed: () =>
                        _abrirPantallaCompleta(convocatoria, bloqueElegido),
                    icon: const Icon(Icons.fullscreen_rounded),
                    label: const Text('Pantalla completa'),
                  ),
            ],
          ),
          const SizedBox(height: 8),
          ],
          if (inscripciones.isEmpty)
            Text(
              'Aún no hay alumnos inscritos a este examen.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            )
          else if (bloques.isEmpty)
            Text(
              estado.puedeOrganizarExamenes
                  ? 'Este examen todavía no tiene bloques. Acomódalos en "Crear y organizar".'
                  : 'Este examen todavía no tiene bloques. Los acomoda recepción o el dueño.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            )
          else ...<Widget>[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
              spacing: 6,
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
          ],
        ],
    );
    if (!hayHoja) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: encabezado,
      );
    }
    final hoja = CalificarPorFila(
                key: _llaveCalificar,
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
    );
    final firmar = Builder(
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
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            // La hoja usa todo lo que queda de pantalla; si es poco, se desliza.
            child: CustomScrollView(
              slivers: <Widget>[
                SliverToBoxAdapter(child: encabezado),
                SliverLayoutBuilder(
                  builder: (context, medidas) => SliverToBoxAdapter(
                    child: SizedBox(
                      height: math.max(
                        540,
                        medidas.viewportMainAxisExtent -
                            medidas.precedingScrollExtent,
                      ),
                      child: hoja,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Fuera del desplazamiento: siempre a la vista.
          firmar,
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
    if (res == null) {
      // "Seguir calificando": lo lleva con quien falta.
      if (faltantes.isNotEmpty) {
        _llaveCalificar.currentState?.irAlSiguienteSinCalificar();
      }
      return;
    }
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

