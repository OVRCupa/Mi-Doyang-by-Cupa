import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../estado/controlador_sinodal.dart';
import '../theme/belt_widget.dart';
import '../theme/tema_doyang.dart';
import '../widgets/calificar_por_fila.dart';
import '../widgets/dialogos_examen.dart';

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
  const VistaInstructorAndroid({super.key});

  @override
  ConsumerState<VistaInstructorAndroid> createState() =>
      _VistaInstructorAndroidState();
}

class _VistaInstructorAndroidState
    extends ConsumerState<VistaInstructorAndroid> {
  int _submodoIndex = 0; // 0 = Pase de lista, 1 = Evaluar examen
  String _grupoSeleccionado = 'todos';
  int _bloqueExamen = 1;
  String? _examenElegidoId;

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    final primario = Theme.of(context).colorScheme.primary;
    final todosActivos = estado.motor.alumnosActivos;
    final gruposDisponibles = <String>{
      for (final a in todosActivos) a.horarioGrupo,
    }.toList();

    final terminoBusqueda = estado.filtroBusqueda.trim().toLowerCase();
    final alumnosFiltrados = todosActivos.where((a) {
      final coincideGrupo =
          _grupoSeleccionado == 'todos' || a.horarioGrupo == _grupoSeleccionado;
      final coincideTexto = terminoBusqueda.isEmpty ||
          a.nombreCompleto.toLowerCase().contains(terminoBusqueda) ||
          a.codigoQr.toLowerCase().contains(terminoBusqueda);
      return coincideGrupo && coincideTexto;
    }).toList();

    final fechaHoyIso = hoyIso();
    final presentesHoyIds = estado.motor.asistencias
        .where((a) => a.fechaDiaIso == fechaHoyIso)
        .map((a) => a.alumnoId)
        .toSet();
    final progresoGrupo = todosActivos.isEmpty
        ? 0.0
        : (presentesHoyIds.length / todosActivos.length).clamp(0.0, 1.0);

    return SingleChildScrollView(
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
            _construirModoAsistencia(
              alumnosFiltrados: alumnosFiltrados,
              gruposDisponibles: gruposDisponibles,
              presentesHoyIds: presentesHoyIds,
              ctrl: ctrl,
              primario: primario,
            )
          else
            _construirModoEvaluacionExamen(estado, ctrl),
        ],
      ),
    );
  }

  Widget _construirModoAsistencia({
    required List<Alumno> alumnosFiltrados,
    required List<String> gruposDisponibles,
    required Set<String> presentesHoyIds,
    required ControladorDoyang ctrl,
    required Color primario,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (gruposDisponibles.length > 1) ...<Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('Todos los grupos'),
                    selected: _grupoSeleccionado == 'todos',
                    onSelected: (_) =>
                        setState(() => _grupoSeleccionado = 'todos'),
                  ),
                ),
                for (final g in gruposDisponibles)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(g),
                      selected: _grupoSeleccionado == g,
                      onSelected: (_) =>
                          setState(() => _grupoSeleccionado = g),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (alumnosFiltrados.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: ColoresDoyang.superficieTatami,
              borderRadius: const BorderRadius.all(
                Radius.circular(DimensionesDoyang.radioContenedor),
              ),
              border: Border.all(color: ColoresDoyang.bordePiedra),
            ),
            child: Text(
              'No hay alumnos activos en este filtro o grupo.',
              textAlign: TextAlign.center,
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            ),
          )
        else
          for (final al in alumnosFiltrados) ...<Widget>[
            _TarjetaAsistenciaAlumno(
              alumno: al,
              grado: ref
                  .read(controladorDoyangProvider)
                  .motor
                  .obtenerGradoPorId(al.gradoActualId),
              presenteHoy: presentesHoyIds.contains(al.id),
              alMarcarPresente: () => ctrl.registrarAsistenciaAlumno(
                alumnoId: al.id,
                metodo: MetodoAsistencia.qr,
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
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
            SizedBox(
              height: 560,
              child: CalificarPorFila(
                key: ValueKey<String>('${convocatoria.id}-$bloqueElegido'),
                convocatoria: convocatoria,
                bloque: bloqueElegido,
                inscripciones: inscripciones,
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
              ),
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (context) {
                final bloque = convocatoria.bloque(bloqueElegido);
                if (bloque == null || bloque.firmado) {
                  return const SizedBox.shrink();
                }
                final faltantes =
                    faltantesParaFirmar(inscripciones, bloqueElegido);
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

  Future<void> _confirmarFirma(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    ConvocatoriaExamen convocatoria,
    int bloque,
    List<FaltanteDeFirma> faltantes,
  ) async {
    final firmadoPor = await confirmarFirmaBloque(
      context,
      bloque: bloque,
      firmante: convocatoria.sinodal,
      puedeCambiarFirmante: true,
      faltantes: faltantes,
      nombreDe: (id) => estado.motor.obtenerAlumnoPorId(id).nombreCompleto,
    );
    if (firmadoPor == null) return;
    ctrl.firmarBloqueExamen(
      convocatoriaId: convocatoria.id,
      bloque: bloque,
      firmadoPor: firmadoPor,
    );
  }
}

class _TarjetaAsistenciaAlumno extends StatelessWidget {
  final Alumno alumno;
  final GradoCinta grado;
  final bool presenteHoy;
  final VoidCallback alMarcarPresente;

  const _TarjetaAsistenciaAlumno({
    required this.alumno,
    required this.grado,
    required this.presenteHoy,
    required this.alMarcarPresente,
  });

  String _iniciales(Alumno a) {
    final n = a.nombre.trim();
    final ap = a.apellidos.trim();
    final i1 = n.isNotEmpty ? n[0].toUpperCase() : '';
    final i2 = ap.isNotEmpty ? ap[0].toUpperCase() : '';
    return '$i1$i2';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(
        minHeight: DimensionesDoyang.altoFilaTactil,
      ),
      decoration: BoxDecoration(
        color: presenteHoy
            ? ColoresDoyang.fondoJadeSuave
            : ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
        ),
        border: Border.all(
          color: presenteHoy
              ? ColoresDoyang.jadeAprobado
              : ColoresDoyang.bordePiedra,
          width: presenteHoy ? 1.5 : 1.0,
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: ColoresDoyang.superficieAlterna,
                      borderRadius: const BorderRadius.all(Radius.circular(10)),
                    ),
                    child: Text(
                      _iniciales(alumno),
                      style: TipografiaDoyang.celda(peso: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          alumno.nombreCompleto,
                          style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            BeltWidget(grado: grado, minimalista: true),
                            Text(
                              '${alumno.horarioGrupo} · ${alumno.asistenciasEnGradoActual} clases',
                              style: TipografiaDoyang.metadato(),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              presenteHoy
                  ? FilledButton(
                      key: Key('btn-asistencia-${alumno.id}'),
                      onPressed: alMarcarPresente,
                      style: EstilosBotonDoyang.confirmacionJade(),
                      child: const Text('PRESENTE ✓'),
                    )
                  : OutlinedButton.icon(
                      key: Key('btn-asistencia-${alumno.id}'),
                      onPressed: alMarcarPresente,
                      icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                      label: const Text('Marcar presente'),
                    ),
            ],
          ),
          if (alumno.tieneDatosSaludSensibles) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: ColoresDoyang.fondoHongSuave,
                borderRadius: const BorderRadius.all(
                  Radius.circular(DimensionesDoyang.radioInterno),
                ),
                border: Border.all(
                  color: ColoresDoyang.selloHong.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.medical_services_outlined,
                    size: 16,
                    color: ColoresDoyang.selloHong,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Alerta médica: ${alumno.alergiasCuidadosOpcional ?? "Cuidado especial"} · Sangre: ${alumno.tipoSangreOpcional ?? "-"}',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.selloHong,
                        peso: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
